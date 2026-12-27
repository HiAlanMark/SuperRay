package main

import (
	"context"
	"crypto/tls"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/url"
	"strings"
	"sync"
	"time"

	"superray/nativecore/internal/anytls"
	"superray/nativecore/internal/common"
	"superray/nativecore/internal/inbound"
	"superray/nativecore/internal/shadowsocks"
	"superray/nativecore/internal/shadowtls"
	"superray/nativecore/internal/sshout"
	"superray/nativecore/internal/tuic"
)

const EngineVersion = "SuperRay-NativeCore 1.0.0"

type InboundSpec struct {
	Type       string `json:"type"`
	Tag        string `json:"tag"`
	Listen     string `json:"listen"`
	ListenPort int    `json:"listen_port"`
}

type RootConfig struct {
	Inbounds  []InboundSpec     `json:"inbounds"`
	Outbounds []json.RawMessage `json:"outbounds"`
}

type typeProbe struct {
	Type   string `json:"type"`
	Tag    string `json:"tag"`
	Detour string `json:"detour"`
}

type EngineInstance struct {
	servers   []*inbound.MixedServer
	outbounds []common.OutboundDialer
	closeOnce sync.Once
}

// ParseAndBuildConfig validates and constructs all outbounds (including ShadowTLS detour chains) and optional mixed inbounds.
func ParseAndBuildConfig(rawJSON string) ([]*inbound.MixedServer, []common.OutboundDialer, common.OutboundDialer, error) {
	var cfg RootConfig
	if err := json.Unmarshal([]byte(rawJSON), &cfg); err != nil {
		return nil, nil, nil, fmt.Errorf("invalid config JSON: %w", err)
	}
	if len(cfg.Outbounds) == 0 {
		return nil, nil, nil, errors.New("config must declare at least one outbound")
	}

	rawByTag := make(map[string]json.RawMessage)
	probes := make([]typeProbe, len(cfg.Outbounds))
	for i, raw := range cfg.Outbounds {
		var p typeProbe
		if err := json.Unmarshal(raw, &p); err != nil {
			return nil, nil, nil, fmt.Errorf("invalid outbound[%d]: %w", i, err)
		}
		p.Type = strings.ToLower(strings.TrimSpace(p.Type))
		if p.Tag == "" {
			p.Tag = fmt.Sprintf("out-%d", i)
		}
		probes[i] = p
		rawByTag[p.Tag] = raw
	}

	builtByTag := make(map[string]common.OutboundDialer)
	visiting := make(map[string]bool)

	var buildByTag func(tag string, raw json.RawMessage) (common.OutboundDialer, error)
	buildByTag = func(tag string, raw json.RawMessage) (common.OutboundDialer, error) {
		if existing, ok := builtByTag[tag]; ok {
			return existing, nil
		}
		if visiting[tag] {
			return nil, fmt.Errorf("cyclic outbound detour reference on %q", tag)
		}
		visiting[tag] = true
		defer delete(visiting, tag)

		var p typeProbe
		if err := json.Unmarshal(raw, &p); err != nil {
			return nil, err
		}
		var detourDialer common.OutboundDialer
		if strings.TrimSpace(p.Detour) != "" {
			dRaw, ok := rawByTag[p.Detour]
			if !ok {
				return nil, fmt.Errorf("outbound %q references unknown detour %q", tag, p.Detour)
			}
			var err error
			detourDialer, err = buildByTag(p.Detour, dRaw)
			if err != nil {
				return nil, err
			}
		}

		var dialer common.OutboundDialer
		switch strings.ToLower(strings.TrimSpace(p.Type)) {
		case "tuic":
			var c tuic.Config
			if err := json.Unmarshal(raw, &c); err != nil {
				return nil, err
			}
			d, err := tuic.New(c)
			if err != nil {
				return nil, err
			}
			dialer = d

		case "anytls":
			var c anytls.Config
			if err := json.Unmarshal(raw, &c); err != nil {
				return nil, err
			}
			d, err := anytls.New(c)
			if err != nil {
				return nil, err
			}
			dialer = d

		case "ssh":
			var c sshout.Config
			if err := json.Unmarshal(raw, &c); err != nil {
				return nil, err
			}
			d, err := sshout.New(c)
			if err != nil {
				return nil, err
			}
			dialer = d

		case "shadowtls":
			var c shadowtls.Config
			if err := json.Unmarshal(raw, &c); err != nil {
				return nil, err
			}
			d, err := shadowtls.New(c)
			if err != nil {
				return nil, err
			}
			dialer = d

		case "shadowsocks":
			var c shadowsocks.Config
			if err := json.Unmarshal(raw, &c); err != nil {
				return nil, err
			}
			d, err := shadowsocks.New(c, detourDialer)
			if err != nil {
				return nil, err
			}
			dialer = d

		default:
			return nil, fmt.Errorf("unsupported outbound protocol %q", p.Type)
		}

		builtByTag[tag] = dialer
		return dialer, nil
	}

	allOutbounds := make([]common.OutboundDialer, 0, len(cfg.Outbounds))
	var primary common.OutboundDialer
	for i, raw := range cfg.Outbounds {
		d, err := buildByTag(probes[i].Tag, raw)
		if err != nil {
			for _, built := range allOutbounds {
				_ = built.Close()
			}
			return nil, nil, nil, err
		}
		allOutbounds = append(allOutbounds, d)
		if i == 0 || probes[i].Tag == "proxy" {
			if primary == nil || probes[i].Tag == "proxy" {
				primary = d
			}
		}
	}

	servers := make([]*inbound.MixedServer, 0, len(cfg.Inbounds))
	for _, inSpec := range cfg.Inbounds {
		inType := strings.ToLower(strings.TrimSpace(inSpec.Type))
		if inType != "" && inType != "mixed" && inType != "socks" && inType != "http" {
			for _, built := range allOutbounds {
				_ = built.Close()
			}
			return nil, nil, nil, fmt.Errorf("unsupported inbound type %q", inSpec.Type)
		}
		addr, err := inbound.ParseListenAddr(inSpec.Listen, inSpec.ListenPort)
		if err != nil {
			for _, built := range allOutbounds {
				_ = built.Close()
			}
			return nil, nil, nil, err
		}
		servers = append(servers, inbound.NewMixedServer(addr, primary))
	}

	return servers, allOutbounds, primary, nil
}

func StartEngineInstance(rawJSON string) (*EngineInstance, error) {
	servers, outbounds, _, err := ParseAndBuildConfig(rawJSON)
	if err != nil {
		return nil, err
	}
	inst := &EngineInstance{
		servers:   servers,
		outbounds: outbounds,
	}
	for _, srv := range servers {
		if err := srv.Start(); err != nil {
			inst.Close()
			return nil, err
		}
	}
	return inst, nil
}

func (inst *EngineInstance) Close() {
	inst.closeOnce.Do(func() {
		for _, srv := range inst.servers {
			_ = srv.Close()
		}
		for _, ob := range inst.outbounds {
			_ = ob.Close()
		}
	})
}

func ProbeOutboundHTTP204(outboundsFragmentJSON, targetURL string, timeoutMs int) (int, error) {
	if strings.TrimSpace(targetURL) == "" {
		targetURL = "https://www.gstatic.com/generate_204"
	}
	if timeoutMs <= 0 {
		timeoutMs = 5000
	}

	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		return 0, err
	}
	port := ln.Addr().(*net.TCPAddr).Port
	_ = ln.Close()

	fullJSON := fmt.Sprintf(`{"inbounds":[{"type":"mixed","tag":"probe","listen":"127.0.0.1","listen_port":%d}],"outbounds":[%s]}`, port, outboundsFragmentJSON)
	inst, err := StartEngineInstance(fullJSON)
	if err != nil {
		return 0, err
	}
	defer inst.Close()

	ctx, cancel := context.WithTimeout(context.Background(), time.Duration(timeoutMs)*time.Millisecond)
	defer cancel()

	proxyURL, _ := url.Parse(fmt.Sprintf("http://127.0.0.1:%d", port))
	tr := &http.Transport{
		Proxy:           http.ProxyURL(proxyURL),
		TLSClientConfig: &tls.Config{MinVersion: tls.VersionTLS12},
	}
	defer tr.CloseIdleConnections()

	cl := &http.Client{
		Transport: tr,
		Timeout:   time.Duration(timeoutMs) * time.Millisecond,
	}

	// Pass 1 (warms session / QUIC / SSH / AnyTLS multiplex connection)
	t1 := time.Now()
	req1, err := http.NewRequestWithContext(ctx, http.MethodGet, targetURL, nil)
	if err != nil {
		return 0, err
	}
	resp1, err := cl.Do(req1)
	if err != nil {
		return 0, err
	}
	errBody, _ := io.ReadAll(io.LimitReader(resp1.Body, 512))
	_ = resp1.Body.Close()
	if resp1.StatusCode == http.StatusBadGateway || resp1.StatusCode == http.StatusGatewayTimeout {
		return 0, fmt.Errorf("proxy dial failed (HTTP %d): %s", resp1.StatusCode, strings.TrimSpace(string(errBody)))
	}
	bestMs := int(time.Since(t1).Milliseconds())

	// Pass 2 (1-RTT warm measurement over established multiplexed session)
	t2 := time.Now()
	if req2, err2 := http.NewRequestWithContext(ctx, http.MethodGet, targetURL, nil); err2 == nil {
		if resp2, err3 := cl.Do(req2); err3 == nil {
			_ = resp2.Body.Close()
			ms2 := int(time.Since(t2).Milliseconds())
			if ms2 > 0 && ms2 < bestMs {
				bestMs = ms2
			}
		}
	}
	if bestMs < 1 {
		bestMs = 1
	}
	return bestMs, nil
}
