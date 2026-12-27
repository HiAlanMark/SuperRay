package common

import (
	"context"
	"crypto/tls"
	"crypto/x509"
	"errors"
	"net"
	"strings"

	utls "github.com/refraction-networking/utls"
)

type TLSOptions struct {
	Enabled    bool     `json:"enabled"`
	ServerName string   `json:"server_name"`
	DisableSNI bool     `json:"disable_sni"`
	Insecure   bool     `json:"insecure"`
	ALPN       []string `json:"alpn"`
	UTLS       *UTLSOpt `json:"utls"`
}

type UTLSOpt struct {
	Enabled     bool   `json:"enabled"`
	Fingerprint string `json:"fingerprint"`
}

func ResolveClientHelloID(fp string) utls.ClientHelloID {
	switch strings.ToLower(strings.TrimSpace(fp)) {
	case "firefox":
		return utls.HelloFirefox_Auto
	case "safari":
		return utls.HelloSafari_Auto
	case "ios":
		return utls.HelloIOS_Auto
	case "edge":
		return utls.HelloEdge_Auto
	case "random", "randomized":
		return utls.HelloRandomizedALPN
	case "chrome", "":
		return utls.HelloChrome_Auto
	default:
		return utls.HelloChrome_Auto
	}
}

// BuildPeerCertVerifier verifies the peer's X.509 chain & SAN (DNSName or IP SAN) when SNI is omitted on wire (RFC 6066 §3 IP literal or disable_sni).
func BuildPeerCertVerifier(verifyHost string) func(rawCerts [][]byte, verifiedChains [][]*x509.Certificate) error {
	return func(rawCerts [][]byte, _ [][]*x509.Certificate) error {
		if len(rawCerts) == 0 {
			return errors.New("tls: server presented no certificate")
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
		opts := x509.VerifyOptions{
			DNSName:       verifyHost,
			Intermediates: inter,
		}
		_, err := certs[0].Verify(opts)
		return err
	}
}

// RemoveUTLSSNIExtension strips SNIExtension from a built uTLS HandshakeState (required by RFC 6066 §3 & AnyTLS spec when target is an IP literal or disable_sni=true).
func RemoveUTLSSNIExtension(uConn *utls.UConn) {
	filtered := uConn.Extensions[:0]
	for _, ext := range uConn.Extensions {
		if _, isSNI := ext.(*utls.SNIExtension); isSNI {
			continue
		}
		filtered = append(filtered, ext)
	}
	uConn.Extensions = filtered
	if uConn.HandshakeState.Hello != nil {
		uConn.HandshakeState.Hello.ServerName = ""
	}
}

// WrapTLSClient performs either a uTLS fingerprinted handshake or standard Go crypto/tls handshake over rawConn.
// Strictly obeys RFC 6066 §3 & official AnyTLS spec: never transmits a literal IPv4/IPv6 address inside the TLS SNI extension.
func WrapTLSClient(ctx context.Context, rawConn net.Conn, fallbackHost string, opt TLSOptions) (net.Conn, error) {
	sni := strings.TrimSpace(opt.ServerName)
	if sni == "" {
		sni = strings.TrimSpace(fallbackHost)
	}
	isIP := net.ParseIP(sni) != nil
	omitWireSNI := opt.DisableSNI || isIP || sni == ""

	if opt.UTLS != nil && opt.UTLS.Enabled && strings.TrimSpace(opt.UTLS.Fingerprint) != "" {
		uCfg := &utls.Config{
			InsecureSkipVerify: opt.Insecure || omitWireSNI,
		}
		if !omitWireSNI {
			uCfg.ServerName = sni
		} else if !opt.Insecure && sni != "" {
			uCfg.VerifyPeerCertificate = BuildPeerCertVerifier(sni)
		}
		if len(opt.ALPN) > 0 {
			uCfg.NextProtos = opt.ALPN
		}
		helloID := ResolveClientHelloID(opt.UTLS.Fingerprint)
		uConn := utls.UClient(rawConn, uCfg, helloID)
		if omitWireSNI || len(opt.ALPN) > 0 {
			if err := uConn.BuildHandshakeState(); err == nil {
				if omitWireSNI {
					RemoveUTLSSNIExtension(uConn)
				}
				if len(opt.ALPN) > 0 {
					for _, ext := range uConn.Extensions {
						if alpnExt, ok := ext.(*utls.ALPNExtension); ok {
							alpnExt.AlpnProtocols = opt.ALPN
						}
					}
				}
				_ = uConn.MarshalClientHello()
			}
		}
		if err := uConn.HandshakeContext(ctx); err != nil {
			_ = rawConn.Close()
			return nil, err
		}
		return uConn, nil
	}

	stdCfg := &tls.Config{
		InsecureSkipVerify: opt.Insecure || (opt.DisableSNI && sni != ""),
		MinVersion:         tls.VersionTLS12,
	}
	if !opt.DisableSNI {
		// Go's standard crypto/tls automatically omits wire SNI if ServerName is an IP while still verifying IP SAN!
		stdCfg.ServerName = sni
	} else if !opt.Insecure && sni != "" {
		stdCfg.VerifyPeerCertificate = BuildPeerCertVerifier(sni)
	}
	if len(opt.ALPN) > 0 {
		stdCfg.NextProtos = opt.ALPN
	}
	tConn := tls.Client(rawConn, stdCfg)
	if err := tConn.HandshakeContext(ctx); err != nil {
		_ = rawConn.Close()
		return nil, err
	}
	return tConn, nil
}
