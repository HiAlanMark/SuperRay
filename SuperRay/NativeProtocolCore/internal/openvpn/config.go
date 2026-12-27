package openvpn

import (
	"crypto/tls"
	"crypto/x509"
	"encoding/hex"
	"encoding/json"
	"encoding/pem"
	"errors"
	"fmt"
	"net"
	"strconv"
	"strings"
)

type RemoteEndpoint struct {
	Host  string `json:"host"`
	Port  int    `json:"port"`
	Proto string `json:"proto"` // "UDP" or "TCP"
}

type CompiledProfile struct {
	Name             string           `json:"name"`
	Remotes          []RemoteEndpoint `json:"remotes"`
	Cipher           string           `json:"cipher"`
	DataCiphers      []string         `json:"dataCiphers"`
	AuthDigest       string           `json:"authDigest"`
	Username         string           `json:"username"`
	Password         string           `json:"password"`
	CACertPEM        string           `json:"caCertPEM"`
	ClientCertPEM    string           `json:"clientCertPEM"`
	ClientKeyPEM     string           `json:"clientKeyPEM"`
	TLSWrapMode      string           `json:"tlsWrapMode"` // "none", "tls-auth", "tls-crypt", "tls-crypt-v2"
	KeyDirection     int              `json:"keyDirection"` // -1 = bidirectional, 0 = dir 0, 1 = dir 1
	StaticKeyHex     string           `json:"staticKeyHex"`
	TLSCryptV2WKcHex string           `json:"tlsCryptV2WKcHex"`
	CompFraming      bool             `json:"compFraming"`
	MTU              int              `json:"mtu"`
}

func ParseAndValidateOVPN(ovpnText, profileName, overrideUser, overridePass string) (*CompiledProfile, error) {
	// Per official OpenVPN 2.x options.c specification, default `--auth` digest when omitted from `.ovpn` is SHA1,
	// while modern NCP defaults to AES-256-GCM (negotiable via `data-ciphers` / `PUSH_REPLY`).
	p := &CompiledProfile{
		Name:         strings.TrimSpace(profileName),
		Cipher:       "AES-256-GCM",
		AuthDigest:   "SHA1",
		TLSWrapMode:  "none",
		KeyDirection: -1,
		MTU:          1400,
	}
	if p.Name == "" {
		p.Name = "OpenVPN"
	}

	defaultProto := "UDP"
	defaultPort := 1194

	lines := strings.Split(strings.ReplaceAll(ovpnText, "\r\n", "\n"), "\n")
	for i := 0; i < len(lines); i++ {
		rawLine := strings.TrimSpace(lines[i])
		if rawLine == "" || strings.HasPrefix(rawLine, "#") || strings.HasPrefix(rawLine, ";") {
			continue
		}

		// Inline XML-like PEM/key blocks: <ca>, <cert>, <key>, <tls-auth>, <tls-crypt>, <tls-crypt-v2>
		if strings.HasPrefix(rawLine, "<") && strings.HasSuffix(rawLine, ">") && !strings.HasPrefix(rawLine, "</") {
			tagName := strings.ToLower(strings.TrimSuffix(strings.TrimPrefix(rawLine, "<"), ">"))
			endTag := "</" + tagName + ">"
			var blockLines []string
			for i+1 < len(lines) {
				i++
				if strings.EqualFold(strings.TrimSpace(lines[i]), endTag) {
					break
				}
				blockLines = append(blockLines, lines[i])
			}
			content := strings.TrimSpace(strings.Join(blockLines, "\n"))
			switch tagName {
			case "ca":
				p.CACertPEM = content
			case "cert":
				p.ClientCertPEM = content
			case "key":
				p.ClientKeyPEM = content
			case "tls-auth":
				p.TLSWrapMode = "tls-auth"
				keyBytes, err := parseOpenVPNStaticKeyV1(content)
				if err != nil {
					return nil, fmt.Errorf("invalid <tls-auth> key block: %w", err)
				}
				p.StaticKeyHex = hex.EncodeToString(keyBytes)
			case "tls-crypt":
				p.TLSWrapMode = "tls-crypt"
				keyBytes, err := parseOpenVPNStaticKeyV1(content)
				if err != nil {
					return nil, fmt.Errorf("invalid <tls-crypt> key block: %w", err)
				}
				p.StaticKeyHex = hex.EncodeToString(keyBytes)
			case "tls-crypt-v2":
				p.TLSWrapMode = "tls-crypt-v2"
				cKey, wkc, err := parseTLSCryptV2ClientKey(content)
				if err != nil {
					return nil, fmt.Errorf("invalid <tls-crypt-v2> key block: %w", err)
				}
				p.StaticKeyHex = hex.EncodeToString(cKey)
				p.TLSCryptV2WKcHex = hex.EncodeToString(wkc)
			}
			continue
		}

		tokens := splitOVPNTokens(rawLine)
		if len(tokens) == 0 {
			continue
		}
		dir := strings.ToLower(tokens[0])
		switch dir {
		case "proto":
			if len(tokens) >= 2 {
				defaultProto = normalizeProto(tokens[1])
			}
		case "port":
			if len(tokens) >= 2 {
				if n, err := strconv.Atoi(tokens[1]); err == nil && n > 0 && n <= 65535 {
					defaultPort = n
				}
			}
		case "remote":
			if len(tokens) >= 2 {
				host := strings.Trim(tokens[1], "[]")
				port := defaultPort
				proto := defaultProto
				if len(tokens) >= 3 {
					if n, err := strconv.Atoi(tokens[2]); err == nil && n > 0 && n <= 65535 {
						port = n
					}
				}
				if len(tokens) >= 4 {
					proto = normalizeProto(tokens[3])
				}
				if host != "" {
					p.Remotes = append(p.Remotes, RemoteEndpoint{Host: host, Port: port, Proto: proto})
				}
			}
		case "cipher", "data-ciphers-fallback":
			if len(tokens) >= 2 {
				c := strings.ToUpper(strings.TrimSpace(tokens[1]))
				if dir == "cipher" || p.Cipher == "" || !isSupportedCipher(p.Cipher) {
					p.Cipher = c
				}
			}
		case "data-ciphers", "ncp-ciphers":
			if len(tokens) >= 2 {
				for _, item := range strings.Split(tokens[1], ":") {
					c := strings.ToUpper(strings.TrimSpace(item))
					if c != "" {
						p.DataCiphers = append(p.DataCiphers, c)
					}
				}
			}
		case "auth":
			if len(tokens) >= 2 {
				p.AuthDigest = strings.ToUpper(strings.TrimSpace(tokens[1]))
			}
		case "key-direction":
			if len(tokens) >= 2 {
				if d, err := strconv.Atoi(tokens[1]); err == nil && (d == 0 || d == 1) {
					p.KeyDirection = d
				}
			}
		case "tls-auth":
			if len(tokens) >= 3 && tokens[1] == "[inline]" {
				if d, err := strconv.Atoi(tokens[2]); err == nil && (d == 0 || d == 1) {
					p.KeyDirection = d
				}
			}
		case "comp-lzo", "compress":
			p.CompFraming = true
		case "tun-mtu":
			if len(tokens) >= 2 {
				if m, err := strconv.Atoi(tokens[1]); err == nil && m >= 576 && m <= 9000 {
					p.MTU = m
				}
			}
		}
	}

	// Apply default proto to any remote lines declared before global `proto tcp`
	for idx := range p.Remotes {
		if p.Remotes[idx].Proto == "" {
			p.Remotes[idx].Proto = defaultProto
		}
	}
	if len(p.Remotes) == 0 {
		return nil, errors.New("OpenVPN config missing valid 'remote <host> [port]' directive")
	}
	for _, r := range p.Remotes {
		if strings.ContainsAny(r.Host, " \t\r\n") || r.Port <= 0 || r.Port > 65535 {
			return nil, fmt.Errorf("invalid remote endpoint %s:%d", r.Host, r.Port)
		}
		_ = net.ParseIP(r.Host)
	}

	if len(p.DataCiphers) > 0 && p.Cipher == "" {
		p.Cipher = p.DataCiphers[0]
	}
	if !isSupportedCipher(p.Cipher) {
		picked := ""
		for _, dc := range p.DataCiphers {
			if isSupportedCipher(dc) {
				picked = dc
				break
			}
		}
		if picked != "" {
			p.Cipher = picked
		} else {
			return nil, fmt.Errorf("unsupported OpenVPN cipher %q", p.Cipher)
		}
	}

	if strings.TrimSpace(p.CACertPEM) == "" {
		return nil, errors.New("OpenVPN config missing <ca> certificate block")
	}
	pool := x509.NewCertPool()
	if !pool.AppendCertsFromPEM([]byte(p.CACertPEM)) {
		return nil, errors.New("OpenVPN <ca> block does not contain a valid X.509 PEM certificate")
	}

	if strings.TrimSpace(p.ClientCertPEM) != "" || strings.TrimSpace(p.ClientKeyPEM) != "" {
		if _, err := tls.X509KeyPair([]byte(p.ClientCertPEM), []byte(p.ClientKeyPEM)); err != nil {
			return nil, fmt.Errorf("OpenVPN <cert>/<key> pair invalid: %w", err)
		}
	}

	p.Username = strings.TrimSpace(overrideUser)
	p.Password = overridePass
	return p, nil
}

func (p *CompiledProfile) ToJSON() (string, error) {
	b, err := json.Marshal(p)
	if err != nil {
		return "", err
	}
	return string(b), nil
}

func normalizeProto(raw string) string {
	l := strings.ToLower(strings.TrimSpace(raw))
	if strings.HasPrefix(l, "tcp") {
		return "TCP"
	}
	return "UDP"
}

func isSupportedCipher(c string) bool {
	switch strings.ToUpper(strings.TrimSpace(c)) {
	case "AES-256-GCM", "AES-128-GCM", "AES-192-GCM", "CHACHA20-POLY1305", "AES-256-CBC", "AES-128-CBC":
		return true
	default:
		return false
	}
}

func splitOVPNTokens(line string) []string {
	var out []string
	var cur strings.Builder
	inQuote := byte(0)
	for i := 0; i < len(line); i++ {
		ch := line[i]
		if inQuote != 0 {
			if ch == inQuote {
				inQuote = 0
			} else if ch == '\\' && i+1 < len(line) {
				i++
				cur.WriteByte(line[i])
			} else {
				cur.WriteByte(ch)
			}
			continue
		}
		if ch == '#' || ch == ';' {
			break
		}
		if ch == '"' || ch == '\'' {
			inQuote = ch
			continue
		}
		if ch == ' ' || ch == '\t' {
			if cur.Len() > 0 {
				out = append(out, cur.String())
				cur.Reset()
			}
			continue
		}
		cur.WriteByte(ch)
	}
	if cur.Len() > 0 {
		out = append(out, cur.String())
	}
	return out
}

// parseOpenVPNStaticKeyV1 parses the 2048-bit (256-byte) OpenVPN Static Key V1 hex format.
func parseOpenVPNStaticKeyV1(text string) ([]byte, error) {
	var hexBuilder strings.Builder
	inBody := false
	for _, rawLine := range strings.Split(strings.ReplaceAll(text, "\r\n", "\n"), "\n") {
		line := strings.TrimSpace(rawLine)
		if line == "" || strings.HasPrefix(line, "#") || strings.HasPrefix(line, ";") {
			continue
		}
		if strings.Contains(line, "BEGIN OpenVPN Static key V1") {
			inBody = true
			continue
		}
		if strings.Contains(line, "END OpenVPN Static key V1") {
			break
		}
		if inBody || isHexLine(line) {
			hexBuilder.WriteString(line)
		}
	}
	raw, err := hex.DecodeString(hexBuilder.String())
	if err != nil {
		return nil, err
	}
	if len(raw) < 256 {
		return nil, fmt.Errorf("expected 256-byte OpenVPN static key, got %d bytes", len(raw))
	}
	return raw[:256], nil
}

func isHexLine(s string) bool {
	if len(s) < 16 || len(s)%2 != 0 {
		return false
	}
	for i := 0; i < len(s); i++ {
		c := s[i]
		if !((c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F')) {
			return false
		}
	}
	return true
}

// parseTLSCryptV2ClientKey parses "-----BEGIN OpenVPN tls-crypt-v2 client key-----" PEM block:
// first 128 bytes = client Kc (64B cipher + 64B HMAC), remainder = wrapped WKc sent to server.
func parseTLSCryptV2ClientKey(text string) (clientKey128 []byte, wrappedWKc []byte, err error) {
	blk, _ := pem.Decode([]byte(text))
	if blk == nil {
		return nil, nil, errors.New("failed to decode tls-crypt-v2 PEM block")
	}
	if len(blk.Bytes) < 128+32 {
		return nil, nil, fmt.Errorf("tls-crypt-v2 client key too short (%d bytes)", len(blk.Bytes))
	}
	// Pad to 256B layout: [client_cipher(64) | client_hmac(64) | server_cipher(64) | server_hmac(64)]
	// Note: in OpenVPN tls-crypt-v2, Kc is 128 bytes where [0..64] is client K, [64..128] is server K?
	// Specifically in OpenVPN tls-crypt-v2 spec: Kc is 256 bytes (2 x key2 structs = 4 x 64B: client cipher+hmac & server cipher+hmac)!
	if len(blk.Bytes) >= 256+32 {
		return blk.Bytes[:256], blk.Bytes[256:], nil
	}
	padded := make([]byte, 256)
	copy(padded, blk.Bytes[:128])
	copy(padded[128:], blk.Bytes[:128])
	return padded, blk.Bytes[128:], nil
}
