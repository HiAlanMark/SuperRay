package openvpn

import (
	"bytes"
	"context"
	"crypto/rand"
	"crypto/tls"
	"crypto/x509"
	"encoding/binary"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"os"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"syscall"
	"time"
)

const (
	opControlSoftResetV1       = 3
	opControlV1                = 4
	opAckV1                    = 5
	opDataV1                   = 6
	opControlHardResetClientV2 = 7
	opControlHardResetServerV2 = 8
	opDataV2                   = 9
	opControlHardResetClientV3 = 10
)

// Standard 16-byte OpenVPN data-channel ping signature.
var openvpnPingMagic = []byte{
	0x2a, 0x18, 0x7b, 0xf3, 0x64, 0x1e, 0xb4, 0xcb,
	0x07, 0xed, 0x2d, 0x0a, 0x98, 0x1f, 0xc7, 0x48,
}

type PushedRoute struct {
	Network string `json:"network"`
	Netmask string `json:"netmask"`
	Gateway string `json:"gateway,omitempty"`
}

type DynamicTunnelSettings struct {
	RemoteHost       string        `json:"remoteHost"`
	ResolvedRemoteIP string        `json:"resolvedRemoteIP"`
	IPv4Address      string        `json:"ipv4Address"`
	IPv4Mask         string        `json:"ipv4Mask"`
	Gateway          string        `json:"gateway"`
	RedirectGateway  bool          `json:"redirectGateway"`
	Routes           []PushedRoute `json:"routes,omitempty"`
	IPv6Address      string        `json:"ipv6Address,omitempty"`
	IPv6PrefixLength int           `json:"ipv6PrefixLength,omitempty"`
	DNSServers       []string      `json:"dnsServers"`
	MTU              int           `json:"mtu"`
}

type TunnelCallbacks struct {
	OnNetworkSettings func(DynamicTunnelSettings)
	OnDisconnect      func(reason string)
}

type keySlotControl struct {
	keyID        uint8
	nextSendMID  uint32
	unacked      map[uint32]unackedFrame
	nextExpect   uint32
	earlyCtrl    map[uint32][]byte
	pendingACKs  []uint32
	tlsReadPipeR *io.PipeReader
	tlsReadPipeW *io.PipeWriter
	renegRunning bool
}

func newKeySlotControl(keyID uint8) *keySlotControl {
	pr, pw := io.Pipe()
	return &keySlotControl{
		keyID:        keyID & 0x07,
		unacked:      make(map[uint32]unackedFrame),
		earlyCtrl:    make(map[uint32][]byte),
		tlsReadPipeR: pr,
		tlsReadPipeW: pw,
	}
}

type ActiveTunnel struct {
	profile   *CompiledProfile
	tunFD     int
	callbacks TunnelCallbacks

	ctx            context.Context
	cancel         context.CancelFunc
	rxBytes        atomic.Int64
	txBytes        atomic.Int64
	lastRxUnixNano atomic.Int64

	netConn          net.Conn
	activeEndpoint   RemoteEndpoint
	resolvedRemoteIP string
	isTCP            bool
	netWriteMu       sync.Mutex

	ctrlWrap   *ControlWrapper
	clientSID  [8]byte
	serverSID  [8]byte
	hasPeerSID atomic.Bool

	ctrlMu    sync.Mutex
	keySlots  [8]*keySlotControl
	pushState pushConfig

	txKeyID   atomic.Uint32
	dataKeys  [8]atomic.Pointer[DataChannelCrypto]
	closeOnce sync.Once
}

type unackedFrame struct {
	keyID   uint8
	mid     uint32
	op      byte
	payload []byte
	sentAt  time.Time
}

func StartTunnel(profileJSON string, tunFD int, cb TunnelCallbacks) (*ActiveTunnel, error) {
	var prof CompiledProfile
	if err := json.Unmarshal([]byte(profileJSON), &prof); err != nil {
		return nil, fmt.Errorf("invalid OpenVPN compiled profile JSON: %w", err)
	}
	if len(prof.Remotes) == 0 {
		return nil, errors.New("OpenVPN profile contains no remote servers")
	}

	var staticKey []byte
	if prof.StaticKeyHex != "" {
		var err error
		staticKey, err = hex.DecodeString(prof.StaticKeyHex)
		if err != nil {
			return nil, err
		}
	}
	var wkc []byte
	if prof.TLSCryptV2WKcHex != "" {
		wkc, _ = hex.DecodeString(prof.TLSCryptV2WKcHex)
	}

	cw, err := NewControlWrapper(prof.TLSWrapMode, prof.KeyDirection, staticKey, prof.AuthDigest, wkc)
	if err != nil {
		return nil, err
	}

	ctx, cancel := context.WithCancel(context.Background())
	t := &ActiveTunnel{
		profile:   &prof,
		tunFD:     tunFD,
		callbacks: cb,
		ctx:       ctx,
		cancel:    cancel,
		ctrlWrap:  cw,
	}
	t.lastRxUnixNano.Store(time.Now().UnixNano())
	t.keySlots[0] = newKeySlotControl(0)
	if _, err := rand.Read(t.clientSID[:]); err != nil {
		cancel()
		return nil, err
	}

	if err := t.connectAndNegotiate(); err != nil {
		t.Stop()
		return nil, err
	}
	return t, nil
}

func (t *ActiveTunnel) Stats() (rx int64, tx int64) {
	return t.rxBytes.Load(), t.txBytes.Load()
}

func (t *ActiveTunnel) Stop() {
	t.closeOnce.Do(func() {
		t.cancel()
		t.ctrlMu.Lock()
		for i := range t.keySlots {
			if ks := t.keySlots[i]; ks != nil {
				_ = ks.tlsReadPipeW.Close()
				_ = ks.tlsReadPipeR.Close()
			}
		}
		t.ctrlMu.Unlock()
		if t.netConn != nil {
			_ = t.netConn.Close()
		}
	})
}

func (t *ActiveTunnel) resetAttemptState() error {
	t.ctrlMu.Lock()
	for i := range t.keySlots {
		if ks := t.keySlots[i]; ks != nil {
			_ = ks.tlsReadPipeW.Close()
			_ = ks.tlsReadPipeR.Close()
		}
		t.keySlots[i] = nil
	}
	t.keySlots[0] = newKeySlotControl(0)
	t.hasPeerSID.Store(false)
	t.serverSID = [8]byte{}
	t.ctrlWrap.txReplayID.Store(0)
	t.ctrlMu.Unlock()
	if _, err := rand.Read(t.clientSID[:]); err != nil {
		return err
	}
	return nil
}

func (t *ActiveTunnel) buildTLSConfig() *tls.Config {
	caPool := x509.NewCertPool()
	caPool.AppendCertsFromPEM([]byte(t.profile.CACertPEM))
	tlsCfg := &tls.Config{
		RootCAs:    caPool,
		MinVersion: tls.VersionTLS12,
	}
	// Many self-hosted OpenVPN server certs lack DNS/IP SANs (using only Subject CN); verify chain strictly against user's <ca>!
	tlsCfg.InsecureSkipVerify = true
	tlsCfg.VerifyPeerCertificate = func(rawCerts [][]byte, _ [][]*x509.Certificate) error {
		if len(rawCerts) == 0 {
			return errors.New("server presented no X.509 certificate")
		}
		certs := make([]*x509.Certificate, len(rawCerts))
		for i, asn1Data := range rawCerts {
			c, err := x509.ParseCertificate(asn1Data)
			if err != nil {
				return err
			}
			certs[i] = c
		}
		inter := x509.NewCertPool()
		for _, ic := range certs[1:] {
			inter.AddCert(ic)
		}
		_, err := certs[0].Verify(x509.VerifyOptions{
			Roots:         caPool,
			Intermediates: inter,
			KeyUsages:     []x509.ExtKeyUsage{x509.ExtKeyUsageServerAuth, x509.ExtKeyUsageAny},
		})
		return err
	}
	if strings.TrimSpace(t.profile.ClientCertPEM) != "" && strings.TrimSpace(t.profile.ClientKeyPEM) != "" {
		if kp, err := tls.X509KeyPair([]byte(t.profile.ClientCertPEM), []byte(t.profile.ClientKeyPEM)); err == nil {
			tlsCfg.Certificates = []tls.Certificate{kp}
		}
	}
	return tlsCfg
}

func (t *ActiveTunnel) performTLSAndKeyMethod2(keyID uint8) (*tls.Conn, [48]byte, [32]byte, [32]byte, [32]byte, [32]byte, error) {
	var preMaster [48]byte
	var cRand1, cRand2, sRand1, sRand2 [32]byte

	ctrlStream := &controlTLSStream{tunnel: t, keyID: keyID}
	tlsConn := tls.Client(ctrlStream, t.buildTLSConfig())
	hsCtx, hsCancel := context.WithTimeout(t.ctx, 12*time.Second)
	defer hsCancel()
	if err := tlsConn.HandshakeContext(hsCtx); err != nil {
		return nil, preMaster, cRand1, cRand2, sRand1, sRand2, fmt.Errorf("OpenVPN TLS control handshake (key_id=%d) failed: %w", keyID, err)
	}

	_, _ = rand.Read(preMaster[:])
	_, _ = rand.Read(cRand1[:])
	_, _ = rand.Read(cRand2[:])

	optStr := fmt.Sprintf("V4,dev-type tun,link-mtu 1542,tun-mtu %d,proto %sv4,cipher %s,auth %s,keysize 256,key-method 2,tls-client",
		t.profile.MTU, strings.ToUpper(t.activeEndpoint.Proto), t.profile.Cipher, t.profile.AuthDigest)
	peerInfo := "IV_VER=2.6.12\nIV_PLAT=mac\nIV_PROTO=30\nIV_NCP=2\nIV_CIPHERS=AES-256-GCM:AES-192-GCM:AES-128-GCM:CHACHA20-POLY1305:AES-256-CBC:AES-128-CBC\nIV_COMP_STUB=1\nIV_COMP_STUBv2=1\nIV_LZ4=1\nIV_LZ4v2=1\n"

	var km2 bytes.Buffer
	km2.Write([]byte{0x00, 0x00, 0x00, 0x00, 0x02})
	km2.Write(preMaster[:])
	km2.Write(cRand1[:])
	km2.Write(cRand2[:])
	writeOpenVPNString(&km2, optStr)
	writeOpenVPNString(&km2, t.profile.Username)
	writeOpenVPNString(&km2, t.profile.Password)
	writeOpenVPNString(&km2, peerInfo)

	if _, err := tlsConn.Write(km2.Bytes()); err != nil {
		return nil, preMaster, cRand1, cRand2, sRand1, sRand2, fmt.Errorf("failed writing Key-Method-2 request: %w", err)
	}

	var srvHdr [5]byte
	if _, err := io.ReadFull(tlsConn, srvHdr[:]); err != nil {
		return nil, preMaster, cRand1, cRand2, sRand1, sRand2, fmt.Errorf("failed reading server Key-Method-2 response: %w", err)
	}
	if srvHdr[4] != 0x02 {
		return nil, preMaster, cRand1, cRand2, sRand1, sRand2, fmt.Errorf("unexpected OpenVPN server key method %d", srvHdr[4])
	}
	if _, err := io.ReadFull(tlsConn, sRand1[:]); err != nil {
		return nil, preMaster, cRand1, cRand2, sRand1, sRand2, err
	}
	if _, err := io.ReadFull(tlsConn, sRand2[:]); err != nil {
		return nil, preMaster, cRand1, cRand2, sRand1, sRand2, err
	}
	if _, err := readOpenVPNString(tlsConn); err != nil {
		return nil, preMaster, cRand1, cRand2, sRand1, sRand2, err
	}
	return tlsConn, preMaster, cRand1, cRand2, sRand1, sRand2, nil
}

func (t *ActiveTunnel) connectAndNegotiate() error {
	var lastErr error
	for idx, ep := range t.profile.Remotes {
		if idx > 0 {
			if t.netConn != nil {
				_ = t.netConn.Close()
				t.netConn = nil
			}
			if err := t.resetAttemptState(); err != nil {
				return err
			}
		}
		if err := t.tryConnectEndpoint(ep); err != nil {
			lastErr = err
			continue
		}
		return nil
	}
	return lastErr
}

func (t *ActiveTunnel) tryConnectEndpoint(ep RemoteEndpoint) error {
	t.activeEndpoint = ep
	t.isTCP = strings.EqualFold(ep.Proto, "TCP")
	network := "udp"
	if t.isTCP {
		network = "tcp"
	}

	// Pre-resolve remote host IP before routes are installed so PacketTunnelProvider excludes the physical VPN server IP cleanly!
	dialHost := ep.Host
	t.resolvedRemoteIP = ""
	if parsedIP := net.ParseIP(ep.Host); parsedIP != nil {
		t.resolvedRemoteIP = parsedIP.String()
	} else {
		resCtx, resCancel := context.WithTimeout(t.ctx, 5*time.Second)
		ips, rErr := net.DefaultResolver.LookupIPAddr(resCtx, ep.Host)
		resCancel()
		if rErr == nil && len(ips) > 0 {
			// Prefer IPv4 when available for broadest UDP/TCP carrier compatibility
			picked := ips[0].IP
			for _, cand := range ips {
				if cand.IP.To4() != nil {
					picked = cand.IP
					break
				}
			}
			t.resolvedRemoteIP = picked.String()
			dialHost = t.resolvedRemoteIP
		}
	}

	dialCtx, dialCancel := context.WithTimeout(t.ctx, 10*time.Second)
	defer dialCancel()
	var d net.Dialer
	conn, err := d.DialContext(dialCtx, network, net.JoinHostPort(dialHost, strconv.Itoa(ep.Port)))
	if err != nil {
		return fmt.Errorf("connect %s %s:%d failed: %w", strings.ToUpper(network), ep.Host, ep.Port, err)
	}
	t.netConn = conn
	if t.resolvedRemoteIP == "" {
		if ra, ok := conn.RemoteAddr().(*net.UDPAddr); ok && ra.IP != nil {
			t.resolvedRemoteIP = ra.IP.String()
		} else if ta, ok := conn.RemoteAddr().(*net.TCPAddr); ok && ta.IP != nil {
			t.resolvedRemoteIP = ta.IP.String()
		}
	}

	// Start packet demux & reliable control retransmit goroutines for this connection attempt
	peerReadyCh := make(chan struct{})
	var peerReadyOnce sync.Once
	go t.socketReadLoop(conn, func() {
		peerReadyOnce.Do(func() { close(peerReadyCh) })
	})

	// Step 1: Send P_CONTROL_HARD_RESET_CLIENT_V2 (or V3 for tls-crypt-v2) as message_id = 0 on key_id = 0
	resetOp := byte(opControlHardResetClientV2)
	if t.profile.TLSWrapMode == "tls-crypt-v2" {
		resetOp = opControlHardResetClientV3
	}
	if err := t.queueReliableControl(0, resetOp, nil); err != nil {
		return err
	}

	// Retransmit initial reset every 900ms while waiting for server reset response
	waitDone := make(chan struct{})
	go func() {
		tk := time.NewTicker(600 * time.Millisecond)
		defer tk.Stop()
		for {
			select {
			case <-waitDone:
				return
			case <-t.ctx.Done():
				return
			case <-tk.C:
				t.retransmitPendingFrames()
			}
		}
	}()

	select {
	case <-peerReadyCh:
		close(waitDone)
	case <-time.After(8 * time.Second):
		close(waitDone)
		return fmt.Errorf("OpenVPN handshake timed out waiting for server %s:%d (%s)", ep.Host, ep.Port, ep.Proto)
	case <-t.ctx.Done():
		close(waitDone)
		return t.ctx.Err()
	}

	go t.retransmitLoop()

	// Step 2 & 3: TLS Handshake + Key-Method-2 over key_id = 0
	tlsConn, preMaster, cRand1, cRand2, sRand1, sRand2, err := t.performTLSAndKeyMethod2(0)
	if err != nil {
		return err
	}

	// Step 4: Send PUSH_REQUEST and parse PUSH_REPLY
	if err := writeControlCommand(tlsConn, "PUSH_REQUEST"); err != nil {
		return err
	}

	pushReply, err := waitPushReply(tlsConn, 12*time.Second)
	if err != nil {
		return err
	}

	parsedPush := parsePushReply(pushReply, t.profile)
	t.ctrlMu.Lock()
	t.pushState = parsedPush
	sSID := t.serverSID
	t.ctrlMu.Unlock()

	var key256 []byte
	if parsedPush.useTLSEKM {
		st := tlsConn.ConnectionState()
		key256, err = st.ExportKeyingMaterial("EXPORTER-OpenVPN-datakeys", nil, 256)
		if err != nil {
			return fmt.Errorf("OpenVPN EKM key derivation failed: %w", err)
		}
	} else {
		key256 = DeriveKeyMethod2DataKeys(preMaster[:], cRand1[:], sRand1[:], cRand2[:], sRand2[:], t.clientSID[:], sSID[:])
	}

	dc, err := NewDataChannelCrypto(
		parsedPush.cipher,
		t.profile.AuthDigest,
		key256,
		parsedPush.hasPeerID,
		parsedPush.peerID,
		0,
		parsedPush.compMode != "",
		parsedPush.compMode,
	)
	if err != nil {
		return err
	}
	t.dataKeys[0].Store(dc)
	t.txKeyID.Store(0)
	t.lastRxUnixNano.Store(time.Now().UnixNano())

	if t.callbacks.OnNetworkSettings != nil {
		t.callbacks.OnNetworkSettings(DynamicTunnelSettings{
			RemoteHost:       ep.Host,
			ResolvedRemoteIP: t.resolvedRemoteIP,
			IPv4Address:      parsedPush.ifconfigLocal,
			IPv4Mask:         parsedPush.ifconfigMask,
			Gateway:          parsedPush.gateway,
			RedirectGateway:  parsedPush.redirectGateway,
			Routes:           parsedPush.routes,
			IPv6Address:      parsedPush.ipv6Address,
			IPv6PrefixLength: parsedPush.ipv6PrefixLength,
			DNSServers:       parsedPush.dnsServers,
			MTU:              parsedPush.mtu,
		})
	}

	// Start utun <-> encrypted data channel pump, keepalive ping, and ping-restart watchdog
	if t.tunFD >= 0 {
		go t.tunReadPump()
	}
	go t.dataPingLoop(parsedPush.pingSeconds, parsedPush.pingRestartSeconds)
	go t.controlMonitorLoop(tlsConn, true)

	return nil
}

// handleServerSoftReset performs zero-downtime OpenVPN `P_CONTROL_SOFT_RESET_V1` key renegotiation on `newKeyID` (1..7).
func (t *ActiveTunnel) handleServerSoftReset(newKeyID uint8) {
	newKeyID &= 0x07
	defer func() {
		t.ctrlMu.Lock()
		if ks := t.keySlots[newKeyID]; ks != nil {
			ks.renegRunning = false
		}
		t.ctrlMu.Unlock()
	}()
	// Send client P_CONTROL_SOFT_RESET_V1 response as mid=0 on newKeyID
	if err := t.queueReliableControl(newKeyID, opControlSoftResetV1, nil); err != nil {
		return
	}

	tlsConn, preMaster, cRand1, cRand2, sRand1, sRand2, err := t.performTLSAndKeyMethod2(newKeyID)
	if err != nil {
		return
	}

	t.ctrlMu.Lock()
	ps := t.pushState
	sSID := t.serverSID
	t.ctrlMu.Unlock()

	var key256 []byte
	if ps.useTLSEKM {
		st := tlsConn.ConnectionState()
		key256, err = st.ExportKeyingMaterial("EXPORTER-OpenVPN-datakeys", nil, 256)
		if err != nil {
			return
		}
	} else {
		key256 = DeriveKeyMethod2DataKeys(preMaster[:], cRand1[:], sRand1[:], cRand2[:], sRand2[:], t.clientSID[:], sSID[:])
	}

	dc, err := NewDataChannelCrypto(
		ps.cipher,
		t.profile.AuthDigest,
		key256,
		ps.hasPeerID,
		ps.peerID,
		newKeyID,
		ps.compMode != "",
		ps.compMode,
	)
	if err != nil {
		return
	}
	t.dataKeys[newKeyID].Store(dc)
	t.txKeyID.Store(uint32(newKeyID))
	go t.controlMonitorLoop(tlsConn, false)
}

type pushConfig struct {
	cipher             string
	hasPeerID          bool
	peerID             uint32
	useTLSEKM          bool
	compMode           string
	ifconfigLocal      string
	ifconfigMask       string
	gateway            string
	redirectGateway    bool
	explicitSplitRoute bool
	routes             []PushedRoute
	ipv6Address        string
	ipv6PrefixLength   int
	dnsServers         []string
	mtu                int
	pingSeconds        int
	pingRestartSeconds int
}

func parsePushReply(reply string, prof *CompiledProfile) pushConfig {
	initPing := 10
	if prof.PingSeconds > 0 {
		initPing = prof.PingSeconds
	}
	pc := pushConfig{
		cipher:             prof.Cipher,
		compMode:           prof.CompMode,
		ifconfigLocal:      "10.8.0.2",
		ifconfigMask:       "255.255.255.0",
		redirectGateway:    true,
		dnsServers:         []string{"1.1.1.1", "8.8.8.8"},
		mtu:                prof.MTU,
		pingSeconds:        initPing,
		pingRestartSeconds: prof.PingRestartSeconds,
	}
	if pc.compMode == "" && prof.CompFraming {
		pc.compMode = "v1"
	}
	var gotDNS []string
	var sawRedirectGateway bool
	topology := "net30"

	parts := strings.Split(reply, ",")
	for _, rawOpt := range parts {
		opt := strings.TrimSpace(rawOpt)
		if opt == "" || strings.EqualFold(opt, "PUSH_REPLY") {
			continue
		}
		toks := splitOVPNTokens(opt)
		if len(toks) == 0 {
			continue
		}
		switch strings.ToLower(toks[0]) {
		case "topology":
			if len(toks) >= 2 {
				topology = strings.ToLower(toks[1])
			}
		case "ifconfig":
			if len(toks) >= 3 {
				pc.ifconfigLocal = toks[1]
				if topology == "subnet" || strings.HasPrefix(toks[2], "255.") {
					pc.ifconfigMask = toks[2]
				} else {
					pc.gateway = toks[2]
					pc.ifconfigMask = "255.255.255.252"
				}
			}
		case "ifconfig-ipv6":
			if len(toks) >= 2 {
				ipPart := toks[1]
				prefix := 64
				if slash := strings.IndexByte(ipPart, '/'); slash > 0 {
					if p, err := strconv.Atoi(ipPart[slash+1:]); err == nil && p >= 1 && p <= 128 {
						prefix = p
					}
					ipPart = ipPart[:slash]
				}
				if parsed6 := net.ParseIP(ipPart); parsed6 != nil && parsed6.To4() == nil {
					pc.ipv6Address = parsed6.String()
					pc.ipv6PrefixLength = prefix
				}
			}
		case "route-gateway":
			if len(toks) >= 2 && toks[1] != "dhcp" {
				pc.gateway = toks[1]
			}
		case "redirect-gateway", "redirect-private":
			sawRedirectGateway = true
			pc.redirectGateway = true
		case "route":
			if len(toks) >= 2 {
				netAddr := toks[1]
				maskAddr := "255.255.255.255"
				gwAddr := ""
				if len(toks) >= 3 && net.ParseIP(toks[2]) != nil {
					maskAddr = toks[2]
				}
				if len(toks) >= 4 && !strings.HasPrefix(toks[3], "vpn_") && !strings.HasPrefix(toks[3], "net_") {
					gwAddr = toks[3]
				}
				if net.ParseIP(netAddr) != nil {
					pc.routes = append(pc.routes, PushedRoute{
						Network: netAddr,
						Netmask: maskAddr,
						Gateway: gwAddr,
					})
					pc.explicitSplitRoute = true
				}
			}
		case "dhcp-option":
			if len(toks) >= 3 && strings.EqualFold(toks[1], "DNS") {
				gotDNS = append(gotDNS, toks[2])
			}
		case "peer-id":
			if len(toks) >= 2 {
				if id, err := strconv.ParseUint(toks[1], 10, 24); err == nil {
					pc.hasPeerID = true
					pc.peerID = uint32(id)
				}
			}
		case "cipher":
			if len(toks) >= 2 {
				pc.cipher = strings.ToUpper(toks[1])
			}
		case "key-derivation":
			if len(toks) >= 2 && strings.EqualFold(toks[1], "tls-ekm") {
				pc.useTLSEKM = true
			}
		case "comp-lzo":
			pc.compMode = "v1"
		case "compress":
			pc.compMode = ResolveCompressionMode(toks[1:])
		case "tun-mtu":
			if len(toks) >= 2 {
				if m, err := strconv.Atoi(toks[1]); err == nil && m >= 576 && m <= 9000 {
					pc.mtu = m
				}
			}
		case "ping":
			if len(toks) >= 2 {
				if n, err := strconv.Atoi(toks[1]); err == nil && n > 0 {
					pc.pingSeconds = n
				}
			}
		case "ping-restart", "ping-exit":
			if len(toks) >= 2 {
				if n, err := strconv.Atoi(toks[1]); err == nil && n > 0 {
					pc.pingRestartSeconds = n
				}
			}
		}
	}
	if pc.explicitSplitRoute && !sawRedirectGateway {
		pc.redirectGateway = false
	}
	if len(gotDNS) > 0 {
		pc.dnsServers = gotDNS
	}
	return pc
}

func writeOpenVPNString(w io.Writer, s string) {
	if s == "" {
		_ = binary.Write(w, binary.BigEndian, uint16(0))
		return
	}
	b := append([]byte(s), 0x00)
	_ = binary.Write(w, binary.BigEndian, uint16(len(b)))
	_, _ = w.Write(b)
}

func readOpenVPNString(r io.Reader) (string, error) {
	var l uint16
	if err := binary.Read(r, binary.BigEndian, &l); err != nil {
		return "", err
	}
	if l == 0 {
		return "", nil
	}
	buf := make([]byte, int(l))
	if _, err := io.ReadFull(r, buf); err != nil {
		return "", err
	}
	return strings.TrimRight(string(buf), "\x00"), nil
}

func writeControlCommand(tlsConn net.Conn, cmd string) error {
	payload := append([]byte{0, 0, 0, 0}, []byte(cmd)...)
	payload = append(payload, 0x00)
	_, err := tlsConn.Write(payload)
	return err
}

func waitPushReply(tlsConn net.Conn, timeout time.Duration) (string, error) {
	deadline := time.Now().Add(timeout)
	_ = tlsConn.SetReadDeadline(deadline)
	defer func() { _ = tlsConn.SetReadDeadline(time.Time{}) }()

	var accum bytes.Buffer
	buf := make([]byte, 4096)
	for {
		n, err := tlsConn.Read(buf)
		if n > 0 {
			accum.Write(buf[:n])
			// OpenVPN control commands start after 4 zero bytes [0,0,0,0] and end with NUL 0x00
			for {
				data := accum.Bytes()
				if len(data) < 5 {
					break
				}
				// Strip leading 4-byte [0,0,0,0] control message prefix if present
				start := 0
				if data[0] == 0 && data[1] == 0 && data[2] == 0 && data[3] == 0 {
					start = 4
				}
				nulIdx := bytes.IndexByte(data[start:], 0x00)
				if nulIdx < 0 {
					break
				}
				msg := string(data[start : start+nulIdx])
				accum.Next(start + nulIdx + 1)

				if strings.HasPrefix(msg, "AUTH_FAILED") {
					return "", fmt.Errorf("OpenVPN authentication failed (%s)", msg)
				}
				if strings.HasPrefix(msg, "PUSH_REPLY") {
					return msg, nil
				}
			}
		}
		if err != nil {
			return "", fmt.Errorf("failed waiting for OpenVPN PUSH_REPLY: %w", err)
		}
	}
}

func (t *ActiveTunnel) controlMonitorLoop(tlsConn net.Conn, isPrimary bool) {
	buf := make([]byte, 2048)
	for {
		_, err := tlsConn.Read(buf)
		if err != nil {
			if !isPrimary {
				return
			}
			select {
			case <-t.ctx.Done():
				return
			default:
				if t.callbacks.OnDisconnect != nil {
					t.callbacks.OnDisconnect(err.Error())
				}
				t.Stop()
				return
			}
		}
	}
}

func (t *ActiveTunnel) dataPingLoop(intervalSec int, restartSec int) {
	if intervalSec <= 0 {
		intervalSec = 10
	}
	ticker := time.NewTicker(time.Duration(intervalSec) * time.Second)
	defer ticker.Stop()
	for {
		select {
		case <-t.ctx.Done():
			return
		case <-ticker.C:
			if restartSec > 0 {
				idle := time.Duration(time.Now().UnixNano() - t.lastRxUnixNano.Load())
				if idle >= time.Duration(restartSec)*time.Second {
					if t.callbacks.OnDisconnect != nil {
						t.callbacks.OnDisconnect(fmt.Sprintf("OpenVPN ping-restart timeout (%ds inactivity)", restartSec))
					}
					t.Stop()
					return
				}
			}
			dc := t.dataKeys[t.txKeyID.Load()&0x07].Load()
			if dc != nil {
				if wire, err := dc.EncryptDataPacket(openvpnPingMagic); err == nil {
					_ = t.writeRawSocketPacket(wire)
				}
			}
		}
	}
}

func (t *ActiveTunnel) tunReadPump() {
	buf := make([]byte, 65536)
	for {
		select {
		case <-t.ctx.Done():
			return
		default:
		}
		n, err := syscall.Read(t.tunFD, buf)
		if err != nil {
			if errors.Is(err, syscall.EINTR) || errors.Is(err, syscall.EAGAIN) {
				time.Sleep(5 * time.Millisecond)
				continue
			}
			return
		}
		if n <= 4 {
			continue
		}
		// Darwin utun prepends 4-byte protocol family header ([0,0,0,2] AF_INET or [0,0,0,30] AF_INET6)
		ipPkt := buf[4:n]
		dc := t.dataKeys[t.txKeyID.Load()&0x07].Load()
		if dc == nil {
			continue
		}
		wire, err := dc.EncryptDataPacket(ipPkt)
		if err != nil {
			continue
		}
		if err := t.writeRawSocketPacket(wire); err == nil {
			t.txBytes.Add(int64(len(ipPkt)))
		}
	}
}

func (t *ActiveTunnel) deliverToTunFD(ipPkt []byte) {
	if len(ipPkt) < 20 || bytes.Equal(ipPkt, openvpnPingMagic) {
		return
	}
	t.rxBytes.Add(int64(len(ipPkt)))
	if t.tunFD < 0 {
		return
	}
	ver := ipPkt[0] >> 4
	var af uint32
	if ver == 4 {
		af = syscall.AF_INET
	} else if ver == 6 {
		af = syscall.AF_INET6
	} else {
		return
	}
	frame := make([]byte, 4+len(ipPkt))
	binary.BigEndian.PutUint32(frame[0:4], af)
	copy(frame[4:], ipPkt)
	_, _ = syscall.Write(t.tunFD, frame)
}

func (t *ActiveTunnel) writeRawSocketPacket(wire []byte) error {
	t.netWriteMu.Lock()
	defer t.netWriteMu.Unlock()
	if t.netConn == nil {
		return os.ErrClosed
	}
	if t.isTCP {
		framed := make([]byte, 2+len(wire))
		binary.BigEndian.PutUint16(framed[0:2], uint16(len(wire)))
		copy(framed[2:], wire)
		_, err := t.netConn.Write(framed)
		return err
	}
	_, err := t.netConn.Write(wire)
	return err
}

func (t *ActiveTunnel) queueReliableControl(keyID uint8, opcode byte, payload []byte) error {
	keyID &= 0x07
	const maxCtrlChunk = 1000
	if len(payload) == 0 {
		t.ctrlMu.Lock()
		ks := t.keySlots[keyID]
		if ks == nil {
			ks = newKeySlotControl(keyID)
			t.keySlots[keyID] = ks
		}
		mid := ks.nextSendMID
		ks.nextSendMID++
		fr := unackedFrame{keyID: keyID, mid: mid, op: opcode, payload: nil, sentAt: time.Now()}
		ks.unacked[mid] = fr
		pkt, err := t.encodeControlPacketLocked(ks, fr)
		t.ctrlMu.Unlock()
		if err != nil {
			return err
		}
		return t.writeRawSocketPacket(pkt)
	}

	for len(payload) > 0 {
		chunk := payload
		if len(chunk) > maxCtrlChunk {
			chunk = payload[:maxCtrlChunk]
		}
		payload = payload[len(chunk):]
		cp := append([]byte(nil), chunk...)

		t.ctrlMu.Lock()
		ks := t.keySlots[keyID]
		if ks == nil {
			ks = newKeySlotControl(keyID)
			t.keySlots[keyID] = ks
		}
		mid := ks.nextSendMID
		ks.nextSendMID++
		fr := unackedFrame{keyID: keyID, mid: mid, op: opcode, payload: cp, sentAt: time.Now()}
		ks.unacked[mid] = fr
		pkt, err := t.encodeControlPacketLocked(ks, fr)
		t.ctrlMu.Unlock()
		if err != nil {
			return err
		}
		if err := t.writeRawSocketPacket(pkt); err != nil {
			return err
		}
	}
	return nil
}

func (t *ActiveTunnel) encodeControlPacketLocked(ks *keySlotControl, fr unackedFrame) ([]byte, error) {
	// Inner layout: [ack_len(1B)] + ([ack_id(4B)]... + [peer_sid(8B)]) + [msg_pkt_id(4B)] + [payload...]
	acks := ks.pendingACKs
	if len(acks) > 4 {
		acks = acks[:4]
		ks.pendingACKs = ks.pendingACKs[4:]
	} else {
		ks.pendingACKs = nil
	}

	var inner bytes.Buffer
	if len(acks) > 0 && t.hasPeerSID.Load() {
		inner.WriteByte(byte(len(acks)))
		for _, a := range acks {
			_ = binary.Write(&inner, binary.BigEndian, a)
		}
		inner.Write(t.serverSID[:])
	} else {
		inner.WriteByte(0)
	}
	_ = binary.Write(&inner, binary.BigEndian, fr.mid)
	if len(fr.payload) > 0 {
		inner.Write(fr.payload)
	}

	opKey := (fr.op << 3) | (fr.keyID & 0x07)
	isResetV3 := fr.op == opControlHardResetClientV3
	return t.ctrlWrap.WrapControlPacket(opKey, t.clientSID, inner.Bytes(), uint32(time.Now().Unix()), isResetV3)
}

func (t *ActiveTunnel) sendStandaloneACK(keyID uint8) {
	keyID &= 0x07
	t.ctrlMu.Lock()
	ks := t.keySlots[keyID]
	if ks == nil || len(ks.pendingACKs) == 0 || !t.hasPeerSID.Load() {
		t.ctrlMu.Unlock()
		return
	}
	acks := ks.pendingACKs
	if len(acks) > 8 {
		acks = acks[:8]
		ks.pendingACKs = ks.pendingACKs[8:]
	} else {
		ks.pendingACKs = nil
	}
	var inner bytes.Buffer
	inner.WriteByte(byte(len(acks)))
	for _, a := range acks {
		_ = binary.Write(&inner, binary.BigEndian, a)
	}
	inner.Write(t.serverSID[:])
	opKey := byte(opAckV1<<3) | keyID
	pkt, err := t.ctrlWrap.WrapControlPacket(opKey, t.clientSID, inner.Bytes(), uint32(time.Now().Unix()), false)
	t.ctrlMu.Unlock()
	if err == nil {
		_ = t.writeRawSocketPacket(pkt)
	}
}

func (t *ActiveTunnel) retransmitPendingFrames() {
	var resend [][]byte
	now := time.Now()
	t.ctrlMu.Lock()
	for _, ks := range t.keySlots {
		if ks == nil {
			continue
		}
		for mid, fr := range ks.unacked {
			if now.Sub(fr.sentAt) >= 900*time.Millisecond {
				fr.sentAt = now
				ks.unacked[mid] = fr
				if pkt, err := t.encodeControlPacketLocked(ks, fr); err == nil {
					resend = append(resend, pkt)
				}
			}
		}
	}
	t.ctrlMu.Unlock()
	for _, p := range resend {
		_ = t.writeRawSocketPacket(p)
	}
}

func (t *ActiveTunnel) retransmitLoop() {
	ticker := time.NewTicker(600 * time.Millisecond)
	defer ticker.Stop()
	for {
		select {
		case <-t.ctx.Done():
			return
		case <-ticker.C:
			t.retransmitPendingFrames()
		}
	}
}

func (t *ActiveTunnel) socketReadLoop(conn net.Conn, onPeerReady func()) {
	buf := make([]byte, 65536)
	for {
		var pkt []byte
		if t.isTCP {
			var lenBuf [2]byte
			if _, err := io.ReadFull(conn, lenBuf[:]); err != nil {
				return
			}
			l := int(binary.BigEndian.Uint16(lenBuf[:]))
			pkt = make([]byte, l)
			if _, err := io.ReadFull(conn, pkt); err != nil {
				return
			}
		} else {
			n, err := conn.Read(buf)
			if err != nil {
				return
			}
			pkt = append([]byte(nil), buf[:n]...)
		}

		if len(pkt) == 0 {
			continue
		}
		opcode := pkt[0] >> 3
		pktKeyID := pkt[0] & 0x07
		if opcode == opDataV1 || opcode == opDataV2 {
			dc := t.dataKeys[pktKeyID].Load()
			if dc != nil {
				if ipPkt, err := dc.DecryptDataPacket(pkt); err == nil {
					t.lastRxUnixNano.Store(time.Now().UnixNano())
					t.deliverToTunFD(ipPkt)
				}
			}
			continue
		}

		// Control or ACK packet
		opKey, peerSID, inner, err := t.ctrlWrap.UnwrapControlPacket(pkt)
		if err != nil || len(inner) < 1 {
			continue
		}
		t.lastRxUnixNano.Store(time.Now().UnixNano())
		ctrlOp := opKey >> 3
		keyID := opKey & 0x07
		r := bytes.NewReader(inner)
		ackCount, _ := r.ReadByte()

		t.ctrlMu.Lock()
		if !t.hasPeerSID.Load() {
			t.serverSID = peerSID
			t.hasPeerSID.Store(true)
		}

		ks := t.keySlots[keyID]
		spawnSoftReset := false
		if ctrlOp == opControlSoftResetV1 && (ks == nil || (!ks.renegRunning && keyID != uint8(t.txKeyID.Load()&0x07))) {
			if ks != nil {
				_ = ks.tlsReadPipeW.Close()
				_ = ks.tlsReadPipeR.Close()
			}
			ks = newKeySlotControl(keyID)
			ks.renegRunning = true
			t.keySlots[keyID] = ks
			spawnSoftReset = true
		} else if ks == nil {
			ks = newKeySlotControl(keyID)
			t.keySlots[keyID] = ks
		}

		if ackCount > 0 {
			for i := 0; i < int(ackCount); i++ {
				var ackedID uint32
				if err := binary.Read(r, binary.BigEndian, &ackedID); err == nil {
					delete(ks.unacked, ackedID)
				}
			}
			var echoedSID [8]byte
			_, _ = io.ReadFull(r, echoedSID[:])
		}

		var deliverChunks [][]byte
		needStandaloneACK := false

		if ctrlOp != opAckV1 && r.Len() >= 4 {
			var msgID uint32
			_ = binary.Read(r, binary.BigEndian, &msgID)
			payload := make([]byte, r.Len())
			_, _ = io.ReadFull(r, payload)

			ks.pendingACKs = append(ks.pendingACKs, msgID)
			needStandaloneACK = true

			if msgID == ks.nextExpect {
				if len(payload) > 0 {
					deliverChunks = append(deliverChunks, payload)
				}
				ks.nextExpect++
				for {
					nextP, exists := ks.earlyCtrl[ks.nextExpect]
					if !exists {
						break
					}
					delete(ks.earlyCtrl, ks.nextExpect)
					if len(nextP) > 0 {
						deliverChunks = append(deliverChunks, nextP)
					}
					ks.nextExpect++
				}
			} else if msgID > ks.nextExpect && msgID-ks.nextExpect < 64 {
				ks.earlyCtrl[msgID] = payload
			}
		}
		pipeW := ks.tlsReadPipeW
		ready := keyID == 0 && t.hasPeerSID.Load() && (ctrlOp == opControlHardResetServerV2 || ks.nextExpect > 0)
		t.ctrlMu.Unlock()

		if needStandaloneACK {
			t.sendStandaloneACK(keyID)
		}
		if spawnSoftReset {
			go t.handleServerSoftReset(keyID)
		}
		if ready {
			onPeerReady()
		}
		for _, ch := range deliverChunks {
			_, _ = pipeW.Write(ch)
		}
	}
}

type controlTLSStream struct {
	tunnel *ActiveTunnel
	keyID  uint8
}

func (c *controlTLSStream) Read(p []byte) (int, error) {
	c.tunnel.ctrlMu.Lock()
	ks := c.tunnel.keySlots[c.keyID&0x07]
	c.tunnel.ctrlMu.Unlock()
	if ks == nil {
		return 0, io.EOF
	}
	return ks.tlsReadPipeR.Read(p)
}

func (c *controlTLSStream) Write(p []byte) (int, error) {
	if err := c.tunnel.queueReliableControl(c.keyID, opControlV1, p); err != nil {
		return 0, err
	}
	return len(p), nil
}

func (c *controlTLSStream) Close() error                       { return nil }
func (c *controlTLSStream) LocalAddr() net.Addr                { return &net.IPAddr{} }
func (c *controlTLSStream) RemoteAddr() net.Addr               { return &net.IPAddr{} }
func (c *controlTLSStream) SetDeadline(_ time.Time) error      { return nil }
func (c *controlTLSStream) SetReadDeadline(_ time.Time) error  { return nil }
func (c *controlTLSStream) SetWriteDeadline(_ time.Time) error { return nil }
