package main

import (
	"bytes"
	"crypto/aes"
	"crypto/cipher"
	"crypto/ed25519"
	"crypto/hmac"
	"crypto/rand"
	"crypto/rsa"
	"crypto/sha1"
	"crypto/sha256"
	"crypto/tls"
	"crypto/x509"
	"crypto/x509/pkix"
	"encoding/base64"
	"encoding/binary"
	"encoding/hex"
	"encoding/pem"
	"fmt"
	"io"
	"math/big"
	"net"
	"net/http"
	"net/url"
	"strings"
	"sync"
	"syscall"
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/quic-go/quic-go"
	"golang.org/x/crypto/chacha20poly1305"
	"golang.org/x/crypto/ssh"
	"lukechampine.com/blake3"
	"superray/nativecore/internal/common"
	"superray/nativecore/internal/openvpn"
)

// generateTestCertPair generates an ephemeral CA + server + client X.509 certificate trio in PEM format.
func generateTestCertPair(t *testing.T) (caPEM, srvCertPEM, srvKeyPEM, cliCertPEM, cliKeyPEM string, srvTLSCert tls.Certificate) {
	t.Helper()
	caKey, err := rsa.GenerateKey(rand.Reader, 2048)
	if err != nil {
		t.Fatal(err)
	}
	caTmpl := &x509.Certificate{
		SerialNumber:          big.NewInt(1),
		Subject:               pkix.Name{CommonName: "SuperRay Test Root CA"},
		NotBefore:             time.Now().Add(-time.Hour),
		NotAfter:              time.Now().Add(24 * time.Hour),
		KeyUsage:              x509.KeyUsageCertSign | x509.KeyUsageCRLSign,
		BasicConstraintsValid: true,
		IsCA:                  true,
	}
	caDER, err := x509.CreateCertificate(rand.Reader, caTmpl, caTmpl, &caKey.PublicKey, caKey)
	if err != nil {
		t.Fatal(err)
	}
	caCert, _ := x509.ParseCertificate(caDER)
	caPEM = string(pem.EncodeToMemory(&pem.Block{Type: "CERTIFICATE", Bytes: caDER}))

	srvKey, _ := rsa.GenerateKey(rand.Reader, 2048)
	srvTmpl := &x509.Certificate{
		SerialNumber: big.NewInt(2),
		Subject:      pkix.Name{CommonName: "example.org"},
		DNSNames:     []string{"example.org", "localhost"},
		IPAddresses:  []net.IP{net.ParseIP("127.0.0.1")},
		NotBefore:    time.Now().Add(-time.Hour),
		NotAfter:     time.Now().Add(24 * time.Hour),
		KeyUsage:     x509.KeyUsageDigitalSignature | x509.KeyUsageKeyEncipherment,
		ExtKeyUsage:  []x509.ExtKeyUsage{x509.ExtKeyUsageServerAuth},
	}
	srvDER, err := x509.CreateCertificate(rand.Reader, srvTmpl, caCert, &srvKey.PublicKey, caKey)
	if err != nil {
		t.Fatal(err)
	}
	srvCertPEM = string(pem.EncodeToMemory(&pem.Block{Type: "CERTIFICATE", Bytes: srvDER}))
	srvKeyPEM = string(pem.EncodeToMemory(&pem.Block{Type: "RSA PRIVATE KEY", Bytes: x509.MarshalPKCS1PrivateKey(srvKey)}))
	srvTLSCert, err = tls.X509KeyPair([]byte(srvCertPEM), []byte(srvKeyPEM))
	if err != nil {
		t.Fatal(err)
	}

	cliKey, _ := rsa.GenerateKey(rand.Reader, 2048)
	cliTmpl := &x509.Certificate{
		SerialNumber: big.NewInt(3),
		Subject:      pkix.Name{CommonName: "superray-client"},
		NotBefore:    time.Now().Add(-time.Hour),
		NotAfter:     time.Now().Add(24 * time.Hour),
		KeyUsage:     x509.KeyUsageDigitalSignature,
		ExtKeyUsage:  []x509.ExtKeyUsage{x509.ExtKeyUsageClientAuth},
	}
	cliDER, err := x509.CreateCertificate(rand.Reader, cliTmpl, caCert, &cliKey.PublicKey, caKey)
	if err != nil {
		t.Fatal(err)
	}
	cliCertPEM = string(pem.EncodeToMemory(&pem.Block{Type: "CERTIFICATE", Bytes: cliDER}))
	cliKeyPEM = string(pem.EncodeToMemory(&pem.Block{Type: "RSA PRIVATE KEY", Bytes: x509.MarshalPKCS1PrivateKey(cliKey)}))
	return
}

func startLocalHTTP204Target(t *testing.T) (targetURL string, targetPort int) {
	t.Helper()
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	mux := http.NewServeMux()
	mux.HandleFunc("/generate_204", func(w http.ResponseWriter, _ *http.Request) {
		w.WriteHeader(http.StatusNoContent)
	})
	mux.HandleFunc("/echo", func(w http.ResponseWriter, _ *http.Request) {
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte("SUPERRAY-CLEANROOM-OK"))
	})
	srv := &http.Server{Handler: mux}
	go func() { _ = srv.Serve(ln) }()
	t.Cleanup(func() { _ = srv.Close() })
	p := ln.Addr().(*net.TCPAddr).Port
	return fmt.Sprintf("http://127.0.0.1:%d/generate_204", p), p
}

// 1. Test SSH Tunnel (Password Auth + Private Key Auth + HTTP 204 Probe + SOCKS5 Relay)
func TestSSHTunnelParity(t *testing.T) {
	url204, targetPort := startLocalHTTP204Target(t)

	_, hostPriv, _ := ed25519.GenerateKey(rand.Reader)
	hostSigner, err := ssh.NewSignerFromKey(hostPriv)
	if err != nil {
		t.Fatal(err)
	}

	clientPub, clientPriv, _ := ed25519.GenerateKey(rand.Reader)
	clientSSHPub, _ := ssh.NewPublicKey(clientPub)
	privBlock, err := ssh.MarshalPrivateKeyWithPassphrase(clientPriv, "superray-key", []byte("keypass123"))
	if err != nil {
		t.Fatal(err)
	}
	clientKeyPEM := string(pem.EncodeToMemory(privBlock))

	sshSrvCfg := &ssh.ServerConfig{
		PasswordCallback: func(c ssh.ConnMetadata, pass []byte) (*ssh.Permissions, error) {
			if c.User() == "devops" && string(pass) == "s3cr3t!" {
				return nil, nil
			}
			return nil, fmt.Errorf("bad password")
		},
		PublicKeyCallback: func(c ssh.ConnMetadata, key ssh.PublicKey) (*ssh.Permissions, error) {
			if c.User() == "devops" && bytes.Equal(key.Marshal(), clientSSHPub.Marshal()) {
				return nil, nil
			}
			return nil, fmt.Errorf("bad pubkey")
		},
	}
	sshSrvCfg.AddHostKey(hostSigner)

	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = ln.Close() })

	go func() {
		for {
			c, err := ln.Accept()
			if err != nil {
				return
			}
			go func(nc net.Conn) {
				_, chans, reqs, err := ssh.NewServerConn(nc, sshSrvCfg)
				if err != nil {
					_ = nc.Close()
					return
				}
				go ssh.DiscardRequests(reqs)
				for newCh := range chans {
					if newCh.ChannelType() != "direct-tcpip" {
						_ = newCh.Reject(ssh.UnknownChannelType, "unsupported")
						continue
					}
					var payload struct {
						DestHost string
						DestPort uint32
						OrigHost string
						OrigPort uint32
					}
					if err := ssh.Unmarshal(newCh.ExtraData(), &payload); err != nil {
						_ = newCh.Reject(ssh.ConnectionFailed, err.Error())
						continue
					}
					up, err := net.DialTimeout("tcp", fmt.Sprintf("%s:%d", payload.DestHost, payload.DestPort), 3*time.Second)
					if err != nil {
						_ = newCh.Reject(ssh.ConnectionFailed, err.Error())
						continue
					}
					ch, chReqs, err := newCh.Accept()
					if err != nil {
						_ = up.Close()
						continue
					}
					go ssh.DiscardRequests(chReqs)
					go func() {
						defer ch.Close()
						defer up.Close()
						go func() { _, _ = io.Copy(up, ch) }()
						_, _ = io.Copy(ch, up)
					}()
				}
			}(c)
		}
	}()

	sshPort := ln.Addr().(*net.TCPAddr).Port

	// A) Password Auth + ProbeOutboundHTTP204
	pwOutbound := fmt.Sprintf(`{"type":"ssh","tag":"proxy","server":"127.0.0.1","server_port":%d,"user":"devops","password":"s3cr3t!","client_version":"SSH-2.0-OpenSSH_9.8"}`, sshPort)
	ms, err := ProbeOutboundHTTP204(pwOutbound, url204, 4000)
	if err != nil || ms <= 0 {
		t.Fatalf("SSH password ProbeOutboundHTTP204 failed: ms=%d err=%v", ms, err)
	}

	// B) Encrypted PEM Key + Passphrase + Mixed SOCKS5 / HTTP Payload Transfer
	keyJSONBytes, _ := pemToJSONEscaped(clientKeyPEM)
	pLn, _ := net.Listen("tcp", "127.0.0.1:0")
	mixedPort := pLn.Addr().(*net.TCPAddr).Port
	_ = pLn.Close()

	fullCfg := fmt.Sprintf(`{
		"inbounds":[{"type":"mixed","tag":"in","listen":"127.0.0.1","listen_port":%d}],
		"outbounds":[{"type":"ssh","tag":"proxy","server":"127.0.0.1","server_port":%d,"user":"devops","private_key":%s,"private_key_passphrase":"keypass123"}]
	}`, mixedPort, sshPort, keyJSONBytes)

	inst, err := StartEngineInstance(fullCfg)
	if err != nil {
		t.Fatalf("StartEngineInstance SSH key failed: %v", err)
	}
	defer inst.Close()

	body := fetchViaHTTPProxy(t, mixedPort, fmt.Sprintf("http://127.0.0.1:%d/echo", targetPort))
	if body != "SUPERRAY-CLEANROOM-OK" {
		t.Fatalf("unexpected SSH echoed body: %q", body)
	}
}

// 2. Test TUIC v5 Parity (QUIC TLS 1.3 + ExportKeyingMaterial + TCP Connect + UDP Native & Fragmented Relay)
func TestTUICv5Parity(t *testing.T) {
	url204, targetPort := startLocalHTTP204Target(t)
	_, _, _, _, _, srvCert := generateTestCertPair(t)

	// Start local UDP echo server
	udpEcho, err := net.ListenUDP("udp", &net.UDPAddr{IP: net.ParseIP("127.0.0.1"), Port: 0})
	if err != nil {
		t.Fatal(err)
	}
	defer udpEcho.Close()
	go func() {
		buf := make([]byte, 65535)
		for {
			n, addr, err := udpEcho.ReadFromUDP(buf)
			if err != nil {
				return
			}
			_, _ = udpEcho.WriteToUDP(append([]byte("ECHO:"), buf[:n]...), addr)
		}
	}()
	udpEchoPort := udpEcho.LocalAddr().(*net.UDPAddr).Port

	testUUID := uuid.MustParse("b831381d-6324-4d53-ad4f-8cda48b30811")
	testPass := "tuic-secret-2026"

	qLn, err := quic.ListenAddr("127.0.0.1:0", &tls.Config{
		Certificates: []tls.Certificate{srvCert},
		NextProtos:   []string{"h3"},
		MinVersion:   tls.VersionTLS13,
	}, &quic.Config{EnableDatagrams: true})
	if err != nil {
		t.Fatal(err)
	}
	defer qLn.Close()
	tuicPort := qLn.Addr().(*net.UDPAddr).Port

	go func() {
		for {
			qc, err := qLn.Accept(t.Context())
			if err != nil {
				return
			}
			go func(conn *quic.Conn) {
				authOK := make(chan struct{})
				// Accept unidirectional stream for Authenticate (0x00)
				go func() {
					for {
						uni, err := conn.AcceptUniStream(conn.Context())
						if err != nil {
							return
						}
						var hdr [2]byte
						if _, err := io.ReadFull(uni, hdr[:]); err != nil || hdr[0] != 0x05 {
							continue
						}
						if hdr[1] == 0x00 {
							var cred [48]byte
							if _, err := io.ReadFull(uni, cred[:]); err != nil {
								return
							}
							st := conn.ConnectionState().TLS
							expTok, _ := st.ExportKeyingMaterial(string(testUUID[:]), []byte(testPass), 32)
							if bytes.Equal(cred[:16], testUUID[:]) && bytes.Equal(cred[16:48], expTok) {
								close(authOK)
							}
						}
					}
				}()

				// Handle Datagrams (UDP Packet 0x02)
				go func() {
					<-authOK
					var reasmMu sync.Mutex
					parts := make(map[uint16][][]byte)
					var dstSaved string
					for {
						dg, err := conn.ReceiveDatagram(conn.Context())
						if err != nil {
							return
						}
						if len(dg) < 10 || dg[0] != 0x05 || dg[1] != 0x02 {
							continue
						}
						assocID := binary.BigEndian.Uint16(dg[2:4])
						pktID := binary.BigEndian.Uint16(dg[4:6])
						ft := dg[6]
						fi := dg[7]
						sz := int(binary.BigEndian.Uint16(dg[8:10]))
						r := bytes.NewReader(dg[10:])
						atyp, _ := r.ReadByte()
						var host string
						var port uint16
						switch atyp {
						case 0x01:
							var b [6]byte
							_, _ = io.ReadFull(r, b[:])
							host = net.IP(b[:4]).String()
							port = binary.BigEndian.Uint16(b[4:6])
						case 0x00:
							lb, _ := r.ReadByte()
							b := make([]byte, int(lb)+2)
							_, _ = io.ReadFull(r, b)
							host = string(b[:lb])
							port = binary.BigEndian.Uint16(b[lb:])
						}
						chunk := make([]byte, sz)
						_, _ = io.ReadFull(r, chunk)

						var full []byte
						if ft == 1 {
							full = chunk
							dstSaved = fmt.Sprintf("%s:%d", host, port)
						} else {
							reasmMu.Lock()
							if parts[pktID] == nil {
								parts[pktID] = make([][]byte, ft)
							}
							if fi == 0 {
								dstSaved = fmt.Sprintf("%s:%d", host, port)
							}
							parts[pktID][fi] = chunk
							done := true
							for _, pc := range parts[pktID] {
								if pc == nil {
									done = false
								}
							}
							if done {
								full = bytes.Join(parts[pktID], nil)
								delete(parts, pktID)
							}
							reasmMu.Unlock()
						}
						if full == nil {
							continue
						}

						uConn, err := net.Dial("udp", dstSaved)
						if err != nil {
							continue
						}
						_, _ = uConn.Write(full)
						resp := make([]byte, 65535)
						_ = uConn.SetReadDeadline(time.Now().Add(2 * time.Second))
						rn, err := uConn.Read(resp)
						_ = uConn.Close()
						if err != nil {
							continue
						}
						// Send reply datagram (single or fragmented)
						replyPayload := resp[:rn]
						const mChunk = 1000
						tot := (len(replyPayload) + mChunk - 1) / mChunk
						for idx := 0; idx < tot; idx++ {
							s := idx * mChunk
							e := min(len(replyPayload), s+mChunk)
							var out bytes.Buffer
							out.Write([]byte{0x05, 0x02})
							_ = binary.Write(&out, binary.BigEndian, assocID)
							_ = binary.Write(&out, binary.BigEndian, uint16(99))
							out.WriteByte(byte(tot))
							out.WriteByte(byte(idx))
							_ = binary.Write(&out, binary.BigEndian, uint16(e-s))
							if idx == 0 {
								out.WriteByte(0x01)
								out.Write(net.ParseIP("127.0.0.1").To4())
								_ = binary.Write(&out, binary.BigEndian, uint16(udpEchoPort))
							} else {
								out.WriteByte(0xff)
							}
							out.Write(replyPayload[s:e])
							_ = conn.SendDatagram(out.Bytes())
						}
					}
				}()

				// Accept bidirectional streams for TCP Connect (0x01)
				for {
					st, err := conn.AcceptStream(conn.Context())
					if err != nil {
						return
					}
					go func(s *quic.Stream) {
						defer s.Close()
						<-authOK
						var hdr [3]byte
						if _, err := io.ReadFull(s, hdr[:]); err != nil || hdr[0] != 0x05 || hdr[1] != 0x01 {
							return
						}
						var host string
						var port uint16
						switch hdr[2] {
						case 0x01:
							var b [6]byte
							_, _ = io.ReadFull(s, b[:])
							host = net.IP(b[:4]).String()
							port = binary.BigEndian.Uint16(b[4:6])
						case 0x00:
							var lb [1]byte
							_, _ = io.ReadFull(s, lb[:])
							b := make([]byte, int(lb[0])+2)
							_, _ = io.ReadFull(s, b)
							host = string(b[:lb[0]])
							port = binary.BigEndian.Uint16(b[lb[0]:])
						}
						up, err := net.Dial("tcp", fmt.Sprintf("%s:%d", host, port))
						if err != nil {
							return
						}
						defer up.Close()
						go func() { _, _ = io.Copy(up, s) }()
						_, _ = io.Copy(s, up)
					}(st)
				}
			}(qc)
		}
	}()

	tuicFrag := fmt.Sprintf(`{
		"type":"tuic","tag":"proxy","server":"127.0.0.1","server_port":%d,
		"uuid":"%s","password":"%s","congestion_control":"bbr","udp_relay_mode":"native",
		"tls":{"enabled":true,"server_name":"example.org","insecure":true,"alpn":["h3"]}
	}`, tuicPort, testUUID.String(), testPass)

	// Verify HTTP 204 Ping
	ms, err := ProbeOutboundHTTP204(tuicFrag, url204, 4000)
	if err != nil || ms <= 0 {
		t.Fatalf("TUIC v5 ProbeOutboundHTTP204 failed: ms=%d err=%v", ms, err)
	}

	// Verify TCP + Fragmented UDP (>2400 bytes) via Outbound directly
	_, outbounds, primary, err := ParseAndBuildConfig(fmt.Sprintf(`{"outbounds":[%s]}`, tuicFrag))
	if err != nil {
		t.Fatal(err)
	}
	defer func() {
		for _, o := range outbounds {
			_ = o.Close()
		}
	}()

	// TCP echo check
	tcpConn, err := primary.DialTCP(t.Context(), common.TargetAddr{Host: "127.0.0.1", IP: net.ParseIP("127.0.0.1"), Port: uint16(targetPort)})
	if err != nil {
		t.Fatal(err)
	}
	_, _ = io.WriteString(tcpConn, "GET /echo HTTP/1.1\r\nHost: 127.0.0.1\r\nConnection: close\r\n\r\n")
	rawResp, _ := io.ReadAll(tcpConn)
	_ = tcpConn.Close()
	if !strings.Contains(string(rawResp), "SUPERRAY-CLEANROOM-OK") {
		t.Fatalf("TUIC TCP unexpected response: %s", string(rawResp))
	}

	// Fragmented UDP (>2400 bytes -> 3 fragments each way) check
	udpSess, err := primary.DialUDP(t.Context())
	if err != nil {
		t.Fatal(err)
	}
	defer udpSess.Close()
	largePayload := bytes.Repeat([]byte("TUIC-V5-UDP-"), 210) // 2520 bytes
	if err := udpSess.WriteTo(largePayload, common.TargetAddr{Host: "127.0.0.1", IP: net.ParseIP("127.0.0.1"), Port: uint16(udpEchoPort)}); err != nil {
		t.Fatal(err)
	}
	gotUDP, _, err := udpSess.ReadFrom()
	if err != nil {
		t.Fatal(err)
	}
	if !bytes.Equal(gotUDP, append([]byte("ECHO:"), largePayload...)) {
		t.Fatalf("TUIC fragmented UDP mismatch: got %d bytes", len(gotUDP))
	}
}

// 3. Test AnyTLS v2 Parity (uTLS Chrome Fingerprint + SHA256 Auth + Padding0 + Waste Padding + Multiplexed Streams)
func TestAnyTLSv2Parity(t *testing.T) {
	url204, targetPort := startLocalHTTP204Target(t)
	_, _, _, _, _, srvCert := generateTestCertPair(t)

	pass := "anytls-pass-99"
	expectHash := sha256.Sum256([]byte(pass))

	tlsLn, err := tls.Listen("tcp", "127.0.0.1:0", &tls.Config{
		Certificates: []tls.Certificate{srvCert},
	})
	if err != nil {
		t.Fatal(err)
	}
	defer tlsLn.Close()
	anyPort := tlsLn.Addr().(*net.TCPAddr).Port

	go func() {
		for {
			conn, err := tlsLn.Accept()
			if err != nil {
				return
			}
			go func(c net.Conn) {
				defer c.Close()
				var authHdr [34]byte
				if _, err := io.ReadFull(c, authHdr[:]); err != nil {
					return
				}
				if !bytes.Equal(authHdr[:32], expectHash[:]) {
					return
				}
				pad0Len := int(binary.BigEndian.Uint16(authHdr[32:34]))
				if pad0Len > 0 {
					if _, err := io.ReadFull(c, make([]byte, pad0Len)); err != nil {
						return
					}
				}

				var writeMu sync.Mutex
				sendFrame := func(cmd byte, sid uint32, data []byte) {
					writeMu.Lock()
					defer writeMu.Unlock()
					f := make([]byte, 7+len(data))
					f[0] = cmd
					binary.BigEndian.PutUint32(f[1:5], sid)
					binary.BigEndian.PutUint16(f[5:7], uint16(len(data)))
					copy(f[7:], data)
					_, _ = c.Write(f)
				}

				type srvStream struct {
					gotAddr bool
					buf     bytes.Buffer
					up      net.Conn
				}
				streams := make(map[uint32]*srvStream)
				var hdr [7]byte
				for {
					if _, err := io.ReadFull(c, hdr[:]); err != nil {
						return
					}
					cmd := hdr[0]
					sid := binary.BigEndian.Uint32(hdr[1:5])
					l := int(binary.BigEndian.Uint16(hdr[5:7]))
					var data []byte
					if l > 0 {
						data = make([]byte, l)
						if _, err := io.ReadFull(c, data); err != nil {
							return
						}
					}
					switch cmd {
					case 0: // cmdWaste
					case 4: // cmdSettings
						sendFrame(10, 0, []byte("v=2")) // cmdServerSettings
					case 8: // cmdHeartRequest
						sendFrame(9, sid, nil)
					case 1: // cmdSYN
						streams[sid] = &srvStream{}
					case 2: // cmdPSH
						st := streams[sid]
						if st == nil {
							continue
						}
						if !st.gotAddr {
							st.buf.Write(data)
							dst, _, err := common.ReadSOCKS5Addr(&st.buf)
							if err != nil {
								continue
							}
							st.gotAddr = true
							up, err := net.Dial("tcp", dst.String())
							if err != nil {
								sendFrame(7, sid, []byte(err.Error()))
								continue
							}
							st.up = up
							sendFrame(7, sid, nil) // cmdSYNACK success
							if st.buf.Len() > 0 {
								_, _ = up.Write(st.buf.Bytes())
								st.buf.Reset()
							}
							go func(id uint32, u net.Conn) {
								defer u.Close()
								b := make([]byte, 16384)
								for {
									n, err := u.Read(b)
									if n > 0 {
										sendFrame(2, id, b[:n])
									}
									if err != nil {
										sendFrame(3, id, nil)
										return
									}
								}
							}(sid, up)
						} else if st.up != nil {
							_, _ = st.up.Write(data)
						}
					case 3: // cmdFIN
						if st := streams[sid]; st != nil && st.up != nil {
							_ = st.up.Close()
							delete(streams, sid)
						}
					}
				}
			}(conn)
		}
	}()

	anyFrag := fmt.Sprintf(`{
		"type":"anytls","tag":"proxy","server":"127.0.0.1","server_port":%d,
		"password":"%s","min_idle_session":1,
		"tls":{"enabled":true,"server_name":"example.org","insecure":true,"utls":{"enabled":true,"fingerprint":"chrome"}}
	}`, anyPort, pass)

	ms, err := ProbeOutboundHTTP204(anyFrag, url204, 4000)
	if err != nil || ms <= 0 {
		t.Fatalf("AnyTLS v2 (with uTLS Chrome) ProbeOutboundHTTP204 failed: ms=%d err=%v", ms, err)
	}

	pLn, _ := net.Listen("tcp", "127.0.0.1:0")
	mPort := pLn.Addr().(*net.TCPAddr).Port
	_ = pLn.Close()
	inst, err := StartEngineInstance(fmt.Sprintf(`{"inbounds":[{"type":"mixed","listen":"127.0.0.1","listen_port":%d}],"outbounds":[%s]}`, mPort, anyFrag))
	if err != nil {
		t.Fatal(err)
	}
	defer inst.Close()

	for i := 0; i < 3; i++ {
		got := fetchViaHTTPProxy(t, mPort, fmt.Sprintf("http://127.0.0.1:%d/echo", targetPort))
		if got != "SUPERRAY-CLEANROOM-OK" {
			t.Fatalf("AnyTLS request %d body=%q", i, got)
		}
	}
}

// 4. Test ShadowTLS v3 + Inner Shadowsocks-2022 BLAKE3 Parity
func TestShadowTLSv3AndSS2022Parity(t *testing.T) {
	url204, _ := startLocalHTTP204Target(t)
	_, _, _, _, _, donorCert := generateTestCertPair(t)

	// 4a. Start Real TLS 1.3 Camouflage Donor Server
	donorLn, err := tls.Listen("tcp", "127.0.0.1:0", &tls.Config{
		Certificates: []tls.Certificate{donorCert},
		MinVersion:   tls.VersionTLS13,
		MaxVersion:   tls.VersionTLS13,
	})
	if err != nil {
		t.Fatal(err)
	}
	defer donorLn.Close()
	go func() {
		for {
			c, err := donorLn.Accept()
			if err != nil {
				return
			}
			go func(nc net.Conn) {
				defer nc.Close()
				var b [1024]byte
				_, _ = nc.Read(b[:])
			}(c)
		}
	}()
	donorAddr := donorLn.Addr().String()

	// 4b. Start Real Shadowsocks-2022 (2022-blake3-aes-128-gcm) Backend Server
	rawPSK := make([]byte, 16)
	_, _ = rand.Read(rawPSK)
	pskB64 := base64.StdEncoding.EncodeToString(rawPSK)

	ssLn, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer ssLn.Close()
	go func() {
		for {
			c, err := ssLn.Accept()
			if err != nil {
				return
			}
			go serveSS2022Conn(c, rawPSK)
		}
	}()
	ssBackendAddr := ssLn.Addr().String()

	// 4c. Start Real ShadowTLS v3 Server (authenticates ClientHello.session_id, proxies handshake to Donor, relays to SS-2022)
	stlsPass := "stls-v3-secret"
	stlsLn, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer stlsLn.Close()
	go func() {
		for {
			c, err := stlsLn.Accept()
			if err != nil {
				return
			}
			go serveShadowTLSv3Conn(c, []byte(stlsPass), donorAddr, ssBackendAddr)
		}
	}()
	stlsPort := stlsLn.Addr().(*net.TCPAddr).Port

	frag := fmt.Sprintf(`
		{"type":"shadowsocks","tag":"proxy","detour":"proxy-stls","method":"2022-blake3-aes-128-gcm","password":"%s"},
		{"type":"shadowtls","tag":"proxy-stls","server":"127.0.0.1","server_port":%d,"version":3,"password":"%s","tls":{"enabled":true,"server_name":"example.org","insecure":true}}
	`, pskB64, stlsPort, stlsPass)

	ms, err := ProbeOutboundHTTP204(frag, url204, 4000)
	if err != nil || ms <= 0 {
		t.Fatalf("ShadowTLS v3 + SS-2022 ProbeOutboundHTTP204 failed: ms=%d err=%v", ms, err)
	}
}

// 5. Test Clean-Room OpenVPN Engine (UDP & TCP + tls-crypt + X.509 mTLS + Key-Method-2 + PUSH_REPLY + P_DATA_V2 AES-256-GCM + utun FD Packet Pump!)
func TestOpenVPNFullTunnelParity(t *testing.T) {
	caPEM, srvCertPEM, srvKeyPEM, cliCertPEM, cliKeyPEM, srvTLSCert := generateTestCertPair(t)
	_ = srvCertPEM
	_ = srvKeyPEM

	// Generate 256-byte OpenVPN Static Key V1 for <tls-crypt>
	staticKey := make([]byte, 256)
	_, _ = rand.Read(staticKey)
	var skBlock strings.Builder
	skBlock.WriteString("-----BEGIN OpenVPN Static key V1-----\n")
	hexStr := hex.EncodeToString(staticKey)
	for i := 0; i < len(hexStr); i += 32 {
		skBlock.WriteString(hexStr[i : i+32])
		skBlock.WriteByte('\n')
	}
	skBlock.WriteString("-----END OpenVPN Static key V1-----")

	// Start Clean-Room OpenVPN UDP Server supporting tls-crypt + X.509 + Key-Method-2 + PUSH_REPLY + P_DATA_V2 Echo
	udpAddr, err := net.ResolveUDPAddr("udp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	srvUDP, err := net.ListenUDP("udp", udpAddr)
	if err != nil {
		t.Fatal(err)
	}
	defer srvUDP.Close()
	ovpnPort := srvUDP.LocalAddr().(*net.UDPAddr).Port

	serverReceivedIP := make(chan []byte, 4)
	go runTestOpenVPNUDPServer(t, srvUDP, staticKey, caPEM, srvTLSCert, serverReceivedIP)

	ovpnConfig := fmt.Sprintf(`
client
dev tun
proto udp
remote 127.0.0.1 %d
cipher AES-256-GCM
auth SHA256
auth-user-pass
<ca>
%s
</ca>
<cert>
%s
</cert>
<key>
%s
</key>
<tls-crypt>
%s
</tls-crypt>
`, ovpnPort, caPEM, cliCertPEM, cliKeyPEM, skBlock.String())

	prof, err := openvpn.ParseAndValidateOVPN(ovpnConfig, "Test-OVPN", "alice", "wonderland")
	if err != nil {
		t.Fatalf("ParseAndValidateOVPN failed: %v", err)
	}
	profJSON, err := prof.ToJSON()
	if err != nil {
		t.Fatal(err)
	}

	// Create UNIX DGRAM socketpair simulating Darwin utun file descriptor ([4B AF_INET] + IPv4 packet)!
	fds, err := syscall.Socketpair(syscall.AF_UNIX, syscall.SOCK_DGRAM, 0)
	if err != nil {
		t.Fatal(err)
	}
	defer syscall.Close(fds[0])
	defer syscall.Close(fds[1])

	var gotSettings openvpn.DynamicTunnelSettings
	settingsCh := make(chan struct{}, 1)

	tun, err := openvpn.StartTunnel(profJSON, fds[1], openvpn.TunnelCallbacks{
		OnNetworkSettings: func(s openvpn.DynamicTunnelSettings) {
			gotSettings = s
			select {
			case settingsCh <- struct{}{}:
			default:
			}
		},
	})
	if err != nil {
		t.Fatalf("openvpn.StartTunnel failed: %v", err)
	}
	defer tun.Stop()

	select {
	case <-settingsCh:
	case <-time.After(5 * time.Second):
		t.Fatal("timed out waiting for OpenVPN OnNetworkSettings")
	}

	if gotSettings.IPv4Address != "10.8.0.6" || gotSettings.IPv4Mask != "255.255.255.0" {
		t.Fatalf("unexpected pushed IPv4 settings: %+v", gotSettings)
	}

	// Inject a real 28-byte IPv4 packet into fds[0] (utun kernel side) and verify round-trip encryption & decryption!
	sampleIPv4 := make([]byte, 28)
	sampleIPv4[0] = 0x45 // IPv4, IHL=5
	binary.BigEndian.PutUint16(sampleIPv4[2:4], 28)
	copy(sampleIPv4[12:16], net.ParseIP("10.8.0.6").To4())
	copy(sampleIPv4[16:20], net.ParseIP("10.8.0.1").To4())
	copy(sampleIPv4[20:28], []byte("PINGOVPN"))

	utunFrame := make([]byte, 4+len(sampleIPv4))
	binary.BigEndian.PutUint32(utunFrame[0:4], syscall.AF_INET)
	copy(utunFrame[4:], sampleIPv4)
	if _, err := syscall.Write(fds[0], utunFrame); err != nil {
		t.Fatal(err)
	}

	select {
	case rxOnSrv := <-serverReceivedIP:
		if !bytes.Equal(rxOnSrv, sampleIPv4) {
			t.Fatalf("OpenVPN server decrypted packet mismatch: %x vs %x", rxOnSrv, sampleIPv4)
		}
	case <-time.After(4 * time.Second):
		t.Fatal("OpenVPN server did not receive P_DATA_V2 packet")
	}

	// Read echoed P_DATA_V2 packet back from utun fds[0]!
	readBuf := make([]byte, 2048)
	_ = syscall.SetNonblock(fds[0], false)
	rn, err := syscall.Read(fds[0], readBuf)
	if err != nil {
		t.Fatal(err)
	}
	if rn != 4+len(sampleIPv4) || !bytes.Equal(readBuf[4:rn], sampleIPv4) {
		t.Fatalf("utun downlink packet mismatch: n=%d", rn)
	}
	rxStat, txStat := tun.Stats()
	if rxStat < 28 || txStat < 28 {
		t.Fatalf("expected non-zero OpenVPN traffic counters, got rx=%d tx=%d", rxStat, txStat)
	}
}

// ============================================================================
// Minimal Clean-Room Test Server Helpers
// ============================================================================

func pemToJSONEscaped(s string) (string, error) {
	var b bytes.Buffer
	b.WriteByte('"')
	for _, r := range s {
		switch r {
		case '\n':
			b.WriteString(`\n`)
		case '\r':
		case '"':
			b.WriteString(`\"`)
		case '\\':
			b.WriteString(`\\`)
		default:
			b.WriteRune(r)
		}
	}
	b.WriteByte('"')
	return b.String(), nil
}

func fetchViaHTTPProxy(t *testing.T, proxyPort int, target string) string {
	t.Helper()
	pURL, _ := url.Parse(fmt.Sprintf("http://127.0.0.1:%d", proxyPort))
	cl := &http.Client{
		Transport: &http.Transport{Proxy: http.ProxyURL(pURL)},
		Timeout:   5 * time.Second,
	}
	resp, err := cl.Get(target)
	if err != nil {
		t.Fatalf("HTTP GET via proxy failed: %v", err)
	}
	defer resp.Body.Close()
	data, _ := io.ReadAll(resp.Body)
	return string(data)
}

func serveSS2022Conn(c net.Conn, psk []byte) {
	defer c.Close()
	var cSalt [16]byte
	if _, err := io.ReadFull(c, cSalt[:]); err != nil {
		return
	}
	cSub := make([]byte, 16)
	blake3.DeriveKey(cSub, "shadowsocks 2022 session subkey", append(append([]byte(nil), psk...), cSalt[:]...))
	cBlk, _ := aes.NewCipher(cSub)
	cAEAD, _ := cipher.NewGCM(cBlk)
	var cNonce [12]byte
	incN := func(n *[12]byte) {
		for i := 0; i < 12; i++ {
			n[i]++
			if n[i] != 0 {
				return
			}
		}
	}

	encFixed := make([]byte, 11+16)
	if _, err := io.ReadFull(c, encFixed); err != nil {
		return
	}
	fixed, err := cAEAD.Open(nil, cNonce[:], encFixed, nil)
	if err != nil || fixed[0] != 0x00 {
		return
	}
	incN(&cNonce)
	varLen := int(binary.BigEndian.Uint16(fixed[9:11]))
	encVar := make([]byte, varLen+16)
	if _, err := io.ReadFull(c, encVar); err != nil {
		return
	}
	varPlain, err := cAEAD.Open(nil, cNonce[:], encVar, nil)
	if err != nil {
		return
	}
	incN(&cNonce)

	vr := bytes.NewReader(varPlain)
	dst, _, err := common.ReadSOCKS5Addr(vr)
	if err != nil {
		return
	}
	var padLen uint16
	_ = binary.Read(vr, binary.BigEndian, &padLen)
	if padLen > 0 {
		_, _ = io.ReadFull(vr, make([]byte, int(padLen)))
	}
	initData, _ := io.ReadAll(vr)

	up, err := net.Dial("tcp", dst.String())
	if err != nil {
		return
	}
	defer up.Close()
	if len(initData) > 0 {
		_, _ = up.Write(initData)
	}

	// Read response from target and wrap in SS-2022 server stream header
	var sSalt [16]byte
	_, _ = rand.Read(sSalt[:])
	sSub := make([]byte, 16)
	blake3.DeriveKey(sSub, "shadowsocks 2022 session subkey", append(append([]byte(nil), psk...), sSalt[:]...))
	sBlk, _ := aes.NewCipher(sSub)
	sAEAD, _ := cipher.NewGCM(sBlk)
	var sNonce [12]byte

	buf := make([]byte, 16384)
	n, err := up.Read(buf)
	if n <= 0 && err != nil {
		return
	}
	firstChunk := buf[:n]

	sFixed := make([]byte, 1+8+16+2)
	sFixed[0] = 0x01
	binary.BigEndian.PutUint64(sFixed[1:9], uint64(time.Now().Unix()))
	copy(sFixed[9:25], cSalt[:])
	binary.BigEndian.PutUint16(sFixed[25:27], uint16(len(firstChunk)))

	out := bytes.NewBuffer(sSalt[:])
	out.Write(sAEAD.Seal(nil, sNonce[:], sFixed, nil))
	incN(&sNonce)
	if len(firstChunk) > 0 {
		out.Write(sAEAD.Seal(nil, sNonce[:], firstChunk, nil))
		incN(&sNonce)
	}
	_, _ = c.Write(out.Bytes())

	// Relay remaining chunks both ways
	go func() {
		for {
			var el [2 + 16]byte
			if _, err := io.ReadFull(c, el[:]); err != nil {
				return
			}
			lb, err := cAEAD.Open(nil, cNonce[:], el[:], nil)
			if err != nil {
				return
			}
			incN(&cNonce)
			cl := int(binary.BigEndian.Uint16(lb))
			ed := make([]byte, cl+16)
			if _, err := io.ReadFull(c, ed); err != nil {
				return
			}
			pt, err := cAEAD.Open(nil, cNonce[:], ed, nil)
			if err != nil {
				return
			}
			incN(&cNonce)
			_, _ = up.Write(pt)
		}
	}()
	for {
		rn, err := up.Read(buf)
		if rn > 0 {
			var lb [2]byte
			binary.BigEndian.PutUint16(lb[:], uint16(rn))
			_, _ = c.Write(sAEAD.Seal(nil, sNonce[:], lb[:], nil))
			incN(&sNonce)
			_, _ = c.Write(sAEAD.Seal(nil, sNonce[:], buf[:rn], nil))
			incN(&sNonce)
		}
		if err != nil {
			return
		}
	}
}

func serveShadowTLSv3Conn(cli net.Conn, pass []byte, donorAddr, dataBackendAddr string) {
	defer cli.Close()
	var hdr [5]byte
	if _, err := io.ReadFull(cli, hdr[:]); err != nil || hdr[0] != 0x16 {
		return
	}
	l := int(binary.BigEndian.Uint16(hdr[3:5]))
	body := make([]byte, l)
	if _, err := io.ReadFull(cli, body); err != nil {
		return
	}
	// Verify ClientHello session_id[28..32] HMAC-SHA1
	sidOff := 4 + 2 + 32
	if len(body) < sidOff+1+32 || body[sidOff] != 32 {
		return
	}
	gotTag := append([]byte(nil), body[sidOff+1+28:sidOff+1+32]...)
	checkBody := append([]byte(nil), body...)
	copy(checkBody[sidOff+1+28:sidOff+1+32], []byte{0, 0, 0, 0})
	mac := hmac.New(sha1.New, pass)
	mac.Write(checkBody)
	if !bytes.Equal(gotTag, mac.Sum(nil)[:4]) {
		return
	}

	donor, err := net.Dial("tcp", donorAddr)
	if err != nil {
		return
	}
	defer donor.Close()
	_, _ = donor.Write(append(hdr[:], body...))

	var srvRandom [32]byte
	var gotSR bool
	srMAC := hmac.New(sha1.New, pass)
	var xorKey [32]byte

	// Relay donor ServerHello & handshake records to client, wrapping donor 0x17 records with HMAC_SR + XOR
	donorDone := make(chan struct{})
	go func() {
		defer close(donorDone)
		var dh [5]byte
		for {
			if _, err := io.ReadFull(donor, dh[:]); err != nil {
				return
			}
			dl := int(binary.BigEndian.Uint16(dh[3:5]))
			db := make([]byte, dl)
			if _, err := io.ReadFull(donor, db); err != nil {
				return
			}
			if !gotSR && dh[0] == 0x16 && len(db) >= 38 && db[0] == 0x02 {
				copy(srvRandom[:], db[6:38])
				gotSR = true
				srMAC.Write(srvRandom[:])
				sum := sha256.Sum256(append(append([]byte(nil), pass...), srvRandom[:]...))
				xorKey = sum
			}
			if gotSR && dh[0] == 0x17 {
				obf := append([]byte(nil), db...)
				for i := range obf {
					obf[i] ^= xorKey[i&31]
				}
				srMAC.Write(obf)
				tag := srMAC.Sum(nil)[:4]
				out := make([]byte, 5+4+len(obf))
				out[0] = 0x17
				out[1] = 0x03
				out[2] = 0x03
				binary.BigEndian.PutUint16(out[3:5], uint16(4+len(obf)))
				copy(out[5:9], tag)
				copy(out[9:], obf)
				_, _ = cli.Write(out)
				continue
			}
			_, _ = cli.Write(append(dh[:], db...))
		}
	}()

	// Wait for client records until one matches HMAC(pass, ServerRandom + "C")
	var hmacC, hmacS interface {
		Write([]byte) (int, error)
		Sum([]byte) []byte
	}
	var backend net.Conn
	for {
		var ch [5]byte
		if _, err := io.ReadFull(cli, ch[:]); err != nil {
			return
		}
		cl := int(binary.BigEndian.Uint16(ch[3:5]))
		cb := make([]byte, cl)
		if _, err := io.ReadFull(cli, cb); err != nil {
			return
		}
		if backend == nil {
			if gotSR && ch[0] == 0x17 && len(cb) >= 4 {
				if hmacC == nil {
					hc := hmac.New(sha1.New, pass)
					hc.Write(srvRandom[:])
					hc.Write([]byte("C"))
					hmacC = hc

					hs := hmac.New(sha1.New, pass)
					hs.Write(srvRandom[:])
					hs.Write([]byte("S"))
					hmacS = hs
				}
				testHC := hmac.New(sha1.New, pass)
				testHC.Write(srvRandom[:])
				testHC.Write([]byte("C"))
				testHC.Write(cb[4:])
				if bytes.Equal(cb[:4], testHC.Sum(nil)[:4]) {
					// Authenticated ShadowTLS v3 data switch!
					_ = donor.Close()
					<-donorDone
					hmacC.Write(cb[4:])
					hmacC.Write(cb[:4])
					plain := append([]byte(nil), cb[4:]...)
					var err error
					backend, err = net.Dial("tcp", dataBackendAddr)
					if err != nil {
						return
					}
					defer backend.Close()
					_, _ = backend.Write(plain)
					go func() {
						buf := make([]byte, 16380)
						for {
							n, err := backend.Read(buf)
							if n > 0 {
								chunk := append([]byte(nil), buf[:n]...)
								_, _ = hmacS.Write(chunk)
								tag := hmacS.Sum(nil)[:4]
								_, _ = hmacS.Write(tag)
								rec := make([]byte, 5+4+len(chunk))
								rec[0] = 0x17
								rec[1] = 0x03
								rec[2] = 0x03
								binary.BigEndian.PutUint16(rec[3:5], uint16(4+len(chunk)))
								copy(rec[5:9], tag)
								copy(rec[9:], chunk)
								_, _ = cli.Write(rec)
							}
							if err != nil {
								return
							}
						}
					}()
					continue
				}
			}
			_, _ = donor.Write(append(ch[:], cb...))
			continue
		}

		// Subsequent ShadowTLS v3 client data frames
		if ch[0] != 0x17 || len(cb) < 4 {
			return
		}
		_, _ = hmacC.Write(cb[4:])
		exp := hmacC.Sum(nil)[:4]
		if !bytes.Equal(cb[:4], exp) {
			return
		}
		_, _ = hmacC.Write(cb[:4])
		_, _ = backend.Write(cb[4:])
	}
}

func runTestOpenVPNUDPServer(t *testing.T, srvUDP *net.UDPConn, staticKey []byte, caPEM string, srvTLSCert tls.Certificate, rxIPCh chan<- []byte) {
	// Server direction in tls-crypt is inverse of client: server TX = Key[1], server RX = Key[0]!
	swappedKey := make([]byte, 256)
	copy(swappedKey[0:128], staticKey[128:256])
	copy(swappedKey[128:256], staticKey[0:128])
	srvWrap, err := openvpn.NewControlWrapper("tls-crypt", -1, swappedKey, "SHA256", nil)
	if err != nil {
		return
	}

	var srvSID [8]byte
	_, _ = rand.Read(srvSID[:])
	var srvMu sync.Mutex
	var cliSID [8]byte
	var cliAddr *net.UDPAddr
	var nextSrvMID uint32
	var srvDataCrypto *openvpn.DataChannelCrypto

	tlsInR, tlsInW := io.Pipe()
	tlsOutR, tlsOutW := io.Pipe()

	sendCtrl := func(op byte, ackID *uint32, payload []byte) {
		srvMu.Lock()
		cSID := cliSID
		var targetAddr *net.UDPAddr
		if cliAddr != nil {
			cp := *cliAddr
			cp.IP = append(net.IP(nil), cliAddr.IP...)
			targetAddr = &cp
		}
		var mid uint32
		if op != 5 {
			mid = nextSrvMID
			nextSrvMID++
		}
		srvMu.Unlock()

		var inner bytes.Buffer
		if ackID != nil {
			inner.WriteByte(1)
			_ = binary.Write(&inner, binary.BigEndian, *ackID)
			inner.Write(cSID[:])
		} else {
			inner.WriteByte(0)
		}
		if op != 5 {
			_ = binary.Write(&inner, binary.BigEndian, mid)
			inner.Write(payload)
		}
		pkt, err := srvWrap.WrapControlPacket(op<<3, srvSID, inner.Bytes(), uint32(time.Now().Unix()), false)
		if err == nil && targetAddr != nil {
			_, _ = srvUDP.WriteToUDP(pkt, targetAddr)
		}
	}

	go func() {
		buf := make([]byte, 900)
		for {
			n, err := tlsOutR.Read(buf)
			if err != nil {
				return
			}
			sendCtrl(4, nil, buf[:n])
		}
	}()

	// Server TLS control handler
	go func() {
		caPool := x509.NewCertPool()
		caPool.AppendCertsFromPEM([]byte(caPEM))
		tlsSrv := tls.Server(&pipeConn{r: tlsInR, w: tlsOutW}, &tls.Config{
			Certificates: []tls.Certificate{srvTLSCert},
			ClientAuth:   tls.RequireAndVerifyClientCert,
			ClientCAs:    caPool,
		})
		if err := tlsSrv.Handshake(); err != nil {
			return
		}
		// Read Client Key-Method-2
		var hdr [5]byte
		if _, err := io.ReadFull(tlsSrv, hdr[:]); err != nil {
			return
		}
		var preMaster [48]byte
		var cR1, cR2 [32]byte
		_, _ = io.ReadFull(tlsSrv, preMaster[:])
		_, _ = io.ReadFull(tlsSrv, cR1[:])
		_, _ = io.ReadFull(tlsSrv, cR2[:])
		for i := 0; i < 4; i++ {
			var sl uint16
			if err := binary.Read(tlsSrv, binary.BigEndian, &sl); err != nil {
				return
			}
			if sl > 0 {
				_, _ = io.ReadFull(tlsSrv, make([]byte, int(sl)))
			}
		}

		var sR1, sR2 [32]byte
		_, _ = rand.Read(sR1[:])
		_, _ = rand.Read(sR2[:])
		var resp bytes.Buffer
		resp.Write([]byte{0, 0, 0, 0, 0x02})
		resp.Write(sR1[:])
		resp.Write(sR2[:])
		srvOpt := "V4,dev-type tun,link-mtu 1542,tun-mtu 1400,proto UDPv4,cipher AES-256-GCM,auth SHA256,keysize 256,key-method 2,tls-server\x00"
		_ = binary.Write(&resp, binary.BigEndian, uint16(len(srvOpt)))
		resp.WriteString(srvOpt)
		_, _ = tlsSrv.Write(resp.Bytes())

		// Wait for PUSH_REQUEST
		prBuf := make([]byte, 256)
		_, _ = tlsSrv.Read(prBuf)

		// Derive server data keys (swap client/server halves of 256-byte key2 block!)
		srvMu.Lock()
		cSIDSnap := cliSID
		srvMu.Unlock()
		key2 := openvpn.DeriveKeyMethod2DataKeys(preMaster[:], cR1[:], sR1[:], cR2[:], sR2[:], cSIDSnap[:], srvSID[:])
		srvKey2 := make([]byte, 256)
		copy(srvKey2[0:128], key2[128:256])
		copy(srvKey2[128:256], key2[0:128])
		dcBuilt, _ := openvpn.NewDataChannelCrypto("AES-256-GCM", "SHA256", srvKey2, true, 42, 0, false)
		srvMu.Lock()
		srvDataCrypto = dcBuilt
		srvMu.Unlock()

		pushMsg := "\x00\x00\x00\x00PUSH_REPLY,route-gateway 10.8.0.1,topology subnet,ping 5,ifconfig 10.8.0.6 255.255.255.0,dhcp-option DNS 1.1.1.1,peer-id 42,cipher AES-256-GCM\x00"
		_, _ = tlsSrv.Write([]byte(pushMsg))
	}()

	buf := make([]byte, 65535)
	var expectMID uint32
	for {
		n, addr, err := srvUDP.ReadFromUDP(buf)
		if err != nil {
			return
		}
		addrCopy := *addr
		addrCopy.IP = append(net.IP(nil), addr.IP...)
		srvMu.Lock()
		cliAddr = &addrCopy
		dcSnap := srvDataCrypto
		srvMu.Unlock()
		pkt := buf[:n]
		op := pkt[0] >> 3
		if op == 9 || op == 6 {
			if dcSnap != nil {
				if ipPkt, err := dcSnap.DecryptDataPacket(pkt); err == nil {
					rxIPCh <- ipPkt
					if echoWire, err := dcSnap.EncryptDataPacket(ipPkt); err == nil {
						_, _ = srvUDP.WriteToUDP(echoWire, &addrCopy)
					}
				}
			}
			continue
		}

		opKey, sid, inner, err := srvWrap.UnwrapControlPacket(pkt)
		if err != nil {
			continue
		}
		srvMu.Lock()
		cliSID = sid
		srvMu.Unlock()
		ctrlOp := opKey >> 3
		r := bytes.NewReader(inner)
		ac, _ := r.ReadByte()
		if ac > 0 {
			_, _ = io.ReadFull(r, make([]byte, int(ac)*4+8))
		}
		if ctrlOp == 5 || r.Len() < 4 {
			continue
		}
		var mid uint32
		_ = binary.Read(r, binary.BigEndian, &mid)
		body, _ := io.ReadAll(r)

		if ctrlOp == 7 { // HARD_RESET_CLIENT_V2
			expectMID = 1
			sendCtrl(8, &mid, nil) // HARD_RESET_SERVER_V2
			continue
		}
		sendCtrl(5, &mid, nil)
		if mid == expectMID {
			expectMID++
			if len(body) > 0 {
				_, _ = tlsInW.Write(body)
			}
		}
	}
}

type pipeConn struct {
	r *io.PipeReader
	w *io.PipeWriter
}

func (p *pipeConn) Read(b []byte) (int, error)         { return p.r.Read(b) }
func (p *pipeConn) Write(b []byte) (int, error)        { return p.w.Write(b) }
func (p *pipeConn) Close() error                       { _ = p.r.Close(); return p.w.Close() }
func (p *pipeConn) LocalAddr() net.Addr                { return &net.IPAddr{} }
func (p *pipeConn) RemoteAddr() net.Addr               { return &net.IPAddr{} }
func (p *pipeConn) SetDeadline(_ time.Time) error      { return nil }
func (p *pipeConn) SetReadDeadline(_ time.Time) error  { return nil }
func (p *pipeConn) SetWriteDeadline(_ time.Time) error { return nil }

// 6. Test OpenVPN TCP Framing + tls-auth (key-direction 1) + ChaCha20-Poly1305 & AES-256-CBC Data Ciphers
func TestOpenVPNTCPTlsAuthAndCipherMatrix(t *testing.T) {
	caPEM, _, _, cliCertPEM, cliKeyPEM, srvTLSCert := generateTestCertPair(t)

	staticKey := make([]byte, 256)
	_, _ = rand.Read(staticKey)
	var skBlock strings.Builder
	skBlock.WriteString("-----BEGIN OpenVPN Static key V1-----\n")
	hexStr := hex.EncodeToString(staticKey)
	for i := 0; i < len(hexStr); i += 32 {
		skBlock.WriteString(hexStr[i : i+32])
		skBlock.WriteByte('\n')
	}
	skBlock.WriteString("-----END OpenVPN Static key V1-----")

	// 6a. Verify AES-256-CBC + HMAC-SHA256 and CHACHA20-POLY1305 DataChannelCrypto bit-exact symmetry (V1 & V2)
	key2 := make([]byte, 256)
	_, _ = rand.Read(key2)
	srvKey2 := make([]byte, 256)
	copy(srvKey2[0:128], key2[128:256])
	copy(srvKey2[128:256], key2[0:128])

	for _, ciph := range []string{"CHACHA20-POLY1305", "AES-256-CBC", "AES-128-CBC", "AES-128-GCM"} {
		for _, useV2 := range []bool{true, false} {
			cliDC, err := openvpn.NewDataChannelCrypto(ciph, "SHA256", key2, useV2, 7, 0, true)
			if err != nil {
				t.Fatalf("NewDataChannelCrypto client %s v2=%v: %v", ciph, useV2, err)
			}
			srvDC, err := openvpn.NewDataChannelCrypto(ciph, "SHA256", srvKey2, useV2, 7, 0, true)
			if err != nil {
				t.Fatalf("NewDataChannelCrypto server %s v2=%v: %v", ciph, useV2, err)
			}
			payload := []byte("SUPERRAY-CIPHER-MATRIX-" + ciph)
			wire, err := cliDC.EncryptDataPacket(payload)
			if err != nil {
				t.Fatalf("EncryptDataPacket %s: %v", ciph, err)
			}
			dec, err := srvDC.DecryptDataPacket(wire)
			if err != nil || !bytes.Equal(dec, payload) {
				t.Fatalf("DecryptDataPacket %s v2=%v mismatch: err=%v dec=%q", ciph, useV2, err, string(dec))
			}
		}
	}

	// 6b. Full OpenVPN TCP + tls-auth (key-direction 1) + CHACHA20-POLY1305 Tunnel Test
	tcpLn, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer tcpLn.Close()
	tcpPort := tcpLn.Addr().(*net.TCPAddr).Port

	srvRxCh := make(chan []byte, 2)
	go func() {
		conn, err := tcpLn.Accept()
		if err != nil {
			return
		}
		defer conn.Close()

		// Client uses key-direction 1 -> Server uses key-direction 0
		srvWrap, err := openvpn.NewControlWrapper("tls-auth", 0, staticKey, "SHA256", nil)
		if err != nil {
			return
		}
		var srvSID, cliSID [8]byte
		_, _ = rand.Read(srvSID[:])
		var nextSrvMID uint32
		var srvDataCrypto *openvpn.DataChannelCrypto
		var writeMu sync.Mutex

		writeTCP := func(pkt []byte) {
			writeMu.Lock()
			defer writeMu.Unlock()
			frame := make([]byte, 2+len(pkt))
			binary.BigEndian.PutUint16(frame[0:2], uint16(len(pkt)))
			copy(frame[2:], pkt)
			_, _ = conn.Write(frame)
		}

		sendCtrl := func(op byte, ackID *uint32, payload []byte) {
			var inner bytes.Buffer
			if ackID != nil {
				inner.WriteByte(1)
				_ = binary.Write(&inner, binary.BigEndian, *ackID)
				inner.Write(cliSID[:])
			} else {
				inner.WriteByte(0)
			}
			if op != 5 {
				_ = binary.Write(&inner, binary.BigEndian, nextSrvMID)
				nextSrvMID++
				inner.Write(payload)
			}
			pkt, err := srvWrap.WrapControlPacket(op<<3, srvSID, inner.Bytes(), uint32(time.Now().Unix()), true)
			if err == nil {
				writeTCP(pkt)
			}
		}

		tlsInR, tlsInW := io.Pipe()
		tlsOutR, tlsOutW := io.Pipe()
		go func() {
			buf := make([]byte, 900)
			for {
				n, err := tlsOutR.Read(buf)
				if err != nil {
					return
				}
				sendCtrl(4, nil, buf[:n])
			}
		}()

		go func() {
			caPool := x509.NewCertPool()
			caPool.AppendCertsFromPEM([]byte(caPEM))
			tlsSrv := tls.Server(&pipeConn{r: tlsInR, w: tlsOutW}, &tls.Config{
				Certificates: []tls.Certificate{srvTLSCert},
				ClientAuth:   tls.RequireAndVerifyClientCert,
				ClientCAs:    caPool,
			})
			if err := tlsSrv.Handshake(); err != nil {
				return
			}
			var hdr [5]byte
			if _, err := io.ReadFull(tlsSrv, hdr[:]); err != nil {
				return
			}
			var preMaster [48]byte
			var cR1, cR2 [32]byte
			_, _ = io.ReadFull(tlsSrv, preMaster[:])
			_, _ = io.ReadFull(tlsSrv, cR1[:])
			_, _ = io.ReadFull(tlsSrv, cR2[:])
			for i := 0; i < 4; i++ {
				var sl uint16
				if err := binary.Read(tlsSrv, binary.BigEndian, &sl); err != nil {
					return
				}
				if sl > 0 {
					_, _ = io.ReadFull(tlsSrv, make([]byte, int(sl)))
				}
			}
			var sR1, sR2 [32]byte
			_, _ = rand.Read(sR1[:])
			_, _ = rand.Read(sR2[:])
			var resp bytes.Buffer
			resp.Write([]byte{0, 0, 0, 0, 0x02})
			resp.Write(sR1[:])
			resp.Write(sR2[:])
			srvOpt := "V4,dev-type tun,proto TCPv4_SERVER,cipher CHACHA20-POLY1305,key-method 2,tls-server\x00"
			_ = binary.Write(&resp, binary.BigEndian, uint16(len(srvOpt)))
			resp.WriteString(srvOpt)
			_, _ = tlsSrv.Write(resp.Bytes())

			prBuf := make([]byte, 256)
			_, _ = tlsSrv.Read(prBuf)

			dk := openvpn.DeriveKeyMethod2DataKeys(preMaster[:], cR1[:], sR1[:], cR2[:], sR2[:], cliSID[:], srvSID[:])
			sdk := make([]byte, 256)
			copy(sdk[0:128], dk[128:256])
			copy(sdk[128:256], dk[0:128])
			srvDataCrypto, _ = openvpn.NewDataChannelCrypto("CHACHA20-POLY1305", "SHA256", sdk, true, 19, 0, false)

			pushMsg := "\x00\x00\x00\x00PUSH_REPLY,route-gateway 10.9.0.1,topology subnet,ifconfig 10.9.0.8 255.255.255.0,dhcp-option DNS 8.8.8.8,peer-id 19,cipher CHACHA20-POLY1305\x00"
			_, _ = tlsSrv.Write([]byte(pushMsg))
		}()

		var expectMID uint32
		for {
			var lenHdr [2]byte
			if _, err := io.ReadFull(conn, lenHdr[:]); err != nil {
				return
			}
			pkt := make([]byte, int(binary.BigEndian.Uint16(lenHdr[:])))
			if _, err := io.ReadFull(conn, pkt); err != nil {
				return
			}
			op := pkt[0] >> 3
			if op == 9 || op == 6 {
				if srvDataCrypto != nil {
					if ipPkt, err := srvDataCrypto.DecryptDataPacket(pkt); err == nil {
						select {
						case srvRxCh <- ipPkt:
						default:
						}
						if echoWire, err := srvDataCrypto.EncryptDataPacket(ipPkt); err == nil {
							writeTCP(echoWire)
						}
					}
				}
				continue
			}
			opKey, sid, inner, err := srvWrap.UnwrapControlPacket(pkt)
			if err != nil {
				continue
			}
			cliSID = sid
			ctrlOp := opKey >> 3
			r := bytes.NewReader(inner)
			ac, _ := r.ReadByte()
			if ac > 0 {
				_, _ = io.ReadFull(r, make([]byte, int(ac)*4+8))
			}
			if ctrlOp == 5 || r.Len() < 4 {
				continue
			}
			var mid uint32
			_ = binary.Read(r, binary.BigEndian, &mid)
			body, _ := io.ReadAll(r)
			if ctrlOp == 7 {
				expectMID = 1
				sendCtrl(8, &mid, nil)
				continue
			}
			sendCtrl(5, &mid, nil)
			if mid == expectMID {
				expectMID++
				if len(body) > 0 {
					_, _ = tlsInW.Write(body)
				}
			}
		}
	}()

	ovpnTCP := fmt.Sprintf(`
client
dev tun
proto tcp
remote 127.0.0.1 %d
cipher CHACHA20-POLY1305
auth SHA256
key-direction 1
<ca>
%s
</ca>
<cert>
%s
</cert>
<key>
%s
</key>
<tls-auth>
%s
</tls-auth>
`, tcpPort, caPEM, cliCertPEM, cliKeyPEM, skBlock.String())

	prof, err := openvpn.ParseAndValidateOVPN(ovpnTCP, "TCP-OVPN", "", "")
	if err != nil {
		t.Fatalf("ParseAndValidateOVPN TCP failed: %v", err)
	}
	profJSON, _ := prof.ToJSON()

	fds, err := syscall.Socketpair(syscall.AF_UNIX, syscall.SOCK_DGRAM, 0)
	if err != nil {
		t.Fatal(err)
	}
	defer syscall.Close(fds[0])
	defer syscall.Close(fds[1])

	readyCh := make(chan openvpn.DynamicTunnelSettings, 1)
	tun, err := openvpn.StartTunnel(profJSON, fds[1], openvpn.TunnelCallbacks{
		OnNetworkSettings: func(s openvpn.DynamicTunnelSettings) {
			select {
			case readyCh <- s:
			default:
			}
		},
	})
	if err != nil {
		t.Fatal(err)
	}
	defer tun.Stop()

	select {
	case st := <-readyCh:
		if st.IPv4Address != "10.9.0.8" {
			t.Fatalf("unexpected TCP OpenVPN IP: %+v", st)
		}
	case <-time.After(5 * time.Second):
		t.Fatal("timed out waiting for TCP OpenVPN push settings")
	}

	ipPkt := make([]byte, 24)
	ipPkt[0] = 0x45
	binary.BigEndian.PutUint16(ipPkt[2:4], 24)
	copy(ipPkt[20:24], []byte("TCP!"))
	utunFrame := make([]byte, 4+len(ipPkt))
	binary.BigEndian.PutUint32(utunFrame[0:4], syscall.AF_INET)
	copy(utunFrame[4:], ipPkt)
	if _, err := syscall.Write(fds[0], utunFrame); err != nil {
		t.Fatal(err)
	}

	select {
	case got := <-srvRxCh:
		if !bytes.Equal(got, ipPkt) {
			t.Fatalf("TCP OpenVPN server packet mismatch")
		}
	case <-time.After(4 * time.Second):
		t.Fatal("TCP OpenVPN server did not receive data packet")
	}

	rb := make([]byte, 512)
	rn, err := syscall.Read(fds[0], rb)
	if err != nil || rn != 28 || !bytes.Equal(rb[4:28], ipPkt) {
		t.Fatalf("TCP OpenVPN downlink echo failed: n=%d err=%v", rn, err)
	}
}

// 7. Test Official RFC 6066 IP-SNI Omission, AnyTLS UoT v2 UDP Relay, XChaCha20-Poly1305, and OpenVPN 2.x Default SHA1 & NCP Fallback
func TestOfficialRFCEdgeCasesParity(t *testing.T) {
	_, _, _, _, _, srvCert := generateTestCertPair(t)

	// 7a. Verify AnyTLS with IP-literal SNI ("127.0.0.1") omits wire SNI per RFC 6066 & AnyTLS spec AND relays UoT v2 UDP!
	var observedWireSNI string
	var sniMu sync.Mutex
	pass := "anytls-ip-sni-test"
	expectHash := sha256.Sum256([]byte(pass))

	tlsLn, err := tls.Listen("tcp", "127.0.0.1:0", &tls.Config{
		Certificates: []tls.Certificate{srvCert},
		GetConfigForClient: func(chi *tls.ClientHelloInfo) (*tls.Config, error) {
			sniMu.Lock()
			observedWireSNI = chi.ServerName
			sniMu.Unlock()
			return nil, nil
		},
	})
	if err != nil {
		t.Fatal(err)
	}
	defer tlsLn.Close()
	anyPort := tlsLn.Addr().(*net.TCPAddr).Port

	go func() {
		conn, err := tlsLn.Accept()
		if err != nil {
			return
		}
		defer conn.Close()
		var authHdr [34]byte
		if _, err := io.ReadFull(conn, authHdr[:]); err != nil || !bytes.Equal(authHdr[:32], expectHash[:]) {
			return
		}
		pad0 := int(binary.BigEndian.Uint16(authHdr[32:34]))
		if pad0 > 0 {
			_, _ = io.ReadFull(conn, make([]byte, pad0))
		}
		sendFrame := func(cmd byte, sid uint32, data []byte) {
			f := make([]byte, 7+len(data))
			f[0] = cmd
			binary.BigEndian.PutUint32(f[1:5], sid)
			binary.BigEndian.PutUint16(f[5:7], uint16(len(data)))
			copy(f[7:], data)
			_, _ = conn.Write(f)
		}
		var streamBuf bytes.Buffer
		gotTarget := false
		gotUoTReq := false
		var hdr [7]byte
		for {
			if _, err := io.ReadFull(conn, hdr[:]); err != nil {
				return
			}
			cmd := hdr[0]
			sid := binary.BigEndian.Uint32(hdr[1:5])
			l := int(binary.BigEndian.Uint16(hdr[5:7]))
			var data []byte
			if l > 0 {
				data = make([]byte, l)
				if _, err := io.ReadFull(conn, data); err != nil {
					return
				}
			}
			switch cmd {
			case 4:
				sendFrame(10, 0, []byte("v=2"))
			case 2: // cmdPSH
				streamBuf.Write(data)
				if !gotTarget {
					dst, _, err := common.ReadSOCKS5Addr(&streamBuf)
					if err != nil || dst.Host != "sp.v2.udp-over-tcp.arpa" {
						return
					}
					gotTarget = true
					sendFrame(7, sid, nil)
				}
				if gotTarget && !gotUoTReq && streamBuf.Len() >= 8 {
					isConn, reqDst, reqErr := common.ReadUoTV2Request(&streamBuf)
					if reqErr != nil || isConn || reqDst.Port != 0 {
						return
					}
					gotUoTReq = true
				}
				// Read UoT v2 IPv4 packet: [0x00 | 4B IP | 2B Port | 2B Len | Payload]
				if gotUoTReq && streamBuf.Len() >= 9 {
					raw := streamBuf.Bytes()
					pLen := int(binary.BigEndian.Uint16(raw[7:9]))
					if len(raw) >= 9+pLen {
						pkt := append([]byte(nil), raw[:9+pLen]...)
						streamBuf.Next(9 + pLen)
						// Echo back with "UOT:" prepended to payload
						echoPay := append([]byte("UOT:"), pkt[9:]...)
						reply := make([]byte, 9+len(echoPay))
						copy(reply[:7], pkt[:7])
						binary.BigEndian.PutUint16(reply[7:9], uint16(len(echoPay)))
						copy(reply[9:], echoPay)
						sendFrame(2, sid, reply)
					}
				}
			}
		}
	}()

	_, outs, primary, err := ParseAndBuildConfig(fmt.Sprintf(`{"outbounds":[{
		"type":"anytls","tag":"proxy","server":"127.0.0.1","server_port":%d,
		"password":"%s",
		"tls":{"enabled":true,"server_name":"127.0.0.1","insecure":true,"utls":{"enabled":true,"fingerprint":"chrome"}}
	}]}`, anyPort, pass))
	if err != nil {
		t.Fatal(err)
	}
	defer func() {
		for _, o := range outs {
			_ = o.Close()
		}
	}()

	udpSess, err := primary.DialUDP(t.Context())
	if err != nil {
		t.Fatalf("AnyTLS DialUDP failed: %v", err)
	}
	defer udpSess.Close()

	sniMu.Lock()
	gotSNI := observedWireSNI
	sniMu.Unlock()
	if gotSNI != "" {
		t.Fatalf("RFC 6066 violation: expected empty wire SNI for IP literal 127.0.0.1, got %q", gotSNI)
	}

	if err := udpSess.WriteTo([]byte("DNS-QUERY"), common.TargetAddr{Host: "1.1.1.1", IP: net.ParseIP("1.1.1.1"), Port: 53}); err != nil {
		t.Fatal(err)
	}
	rxPay, rxSrc, err := udpSess.ReadFrom()
	if err != nil || string(rxPay) != "UOT:DNS-QUERY" || rxSrc.Port != 53 {
		t.Fatalf("AnyTLS UoT v2 UDP echo mismatch: pay=%q port=%d err=%v", string(rxPay), rxSrc.Port, err)
	}

	// 7b. Verify OpenVPN 2.x default SHA1 digest when omitted & ncp-ciphers fallback from legacy BF-CBC
	caPEM, _, _, _, _, _ := generateTestCertPair(t)
	legacyOVPN := fmt.Sprintf("client\ndev tun\nproto udp\nremote 198.51.100.25 1194\ncipher BF-CBC\nncp-ciphers AES-256-GCM:CHACHA20-POLY1305\n<ca>\n%s\n</ca>\n", caPEM)
	prof, err := openvpn.ParseAndValidateOVPN(legacyOVPN, "Legacy-OVPN", "", "")
	if err != nil {
		t.Fatalf("ParseAndValidateOVPN legacy BF-CBC + ncp-ciphers failed: %v", err)
	}
	if prof.AuthDigest != "SHA1" || prof.Cipher != "AES-256-GCM" {
		t.Fatalf("unexpected OpenVPN 2.x defaults: auth=%s cipher=%s", prof.AuthDigest, prof.Cipher)
	}
}

func TestOfficialWireSpecFullGranularityMatrix(t *testing.T) {
	_, targetPort := startLocalHTTP204Target(t)
	echoURL := fmt.Sprintf("http://127.0.0.1:%d/echo", targetPort)
	_, _, _, _, _, srvTLSCert := generateTestCertPair(t)

	// -------------------------------------------------------------------------
	// 1. ShadowTLS v1, v2, and v3 (80KB Large Handshake + Custom ALPN + DisableSNI + UoT v2 UDP)
	// -------------------------------------------------------------------------
	t.Run("ShadowTLS_v1_v2_v3_LargeHandshake_ALPN_DisableSNI_And_UoTv2", func(t *testing.T) {
		ssPSK := make([]byte, 16)
		_, _ = rand.Read(ssPSK)
		ssPSKB64 := base64.StdEncoding.EncodeToString(ssPSK)

		// Backend SS-2022 server supporting BOTH TCP and sing-uot v2 (`sp.v2.udp-over-tcp.arpa:0`)
		ssLn, err := net.Listen("tcp", "127.0.0.1:0")
		if err != nil {
			t.Fatal(err)
		}
		defer ssLn.Close()
		go func() {
			for {
				c, err := ssLn.Accept()
				if err != nil {
					return
				}
				go serveSS2022WithUoTConn(c, ssPSK)
			}
		}()

		// 1a. ShadowTLS v1 (TLS 1.2 handshake -> raw SS-2022 stream relay)
		donorV1Ln, err := tls.Listen("tcp", "127.0.0.1:0", &tls.Config{
			Certificates: []tls.Certificate{srvTLSCert},
			MaxVersion:   tls.VersionTLS12,
		})
		if err != nil {
			t.Fatal(err)
		}
		defer donorV1Ln.Close()
		go func() {
			for {
				dc, err := donorV1Ln.Accept()
				if err != nil {
					return
				}
				go func(conn net.Conn) {
					defer conn.Close()
					_ = conn.(*tls.Conn).Handshake()
					_, _ = io.Copy(io.Discard, conn)
				}(dc)
			}
		}()

		stlsV1Ln, err := net.Listen("tcp", "127.0.0.1:0")
		if err != nil {
			t.Fatal(err)
		}
		defer stlsV1Ln.Close()
		go func() {
			for {
				cli, err := stlsV1Ln.Accept()
				if err != nil {
					return
				}
				go serveShadowTLSv1Conn(cli, donorV1Ln.Addr().String(), ssLn.Addr().String())
			}
		}()

		inLnV1, err := net.Listen("tcp", "127.0.0.1:0")
		if err != nil {
			t.Fatal(err)
		}
		proxyV1Port := inLnV1.Addr().(*net.TCPAddr).Port
		_ = inLnV1.Close()

		cfgV1 := fmt.Sprintf(`{
			"inbounds":[{"type":"mixed","listen":"127.0.0.1","listen_port":%d}],
			"outbounds":[
				{"type":"shadowsocks","tag":"ss-main","detour":"stls-v1","method":"2022-blake3-aes-128-gcm","password":"%s"},
				{"type":"shadowtls","tag":"stls-v1","server":"127.0.0.1","server_port":%d,"version":1,"tls":{"enabled":true,"server_name":"example.org","insecure":true}}
			]
		}`, proxyV1Port, ssPSKB64, stlsV1Ln.Addr().(*net.TCPAddr).Port)
		instV1, err := StartEngineInstance(cfgV1)
		if err != nil {
			t.Fatalf("ShadowTLS v1 StartEngineInstance failed: %v", err)
		}
		if body := fetchViaHTTPProxy(t, proxyV1Port, echoURL); body != "SUPERRAY-CLEANROOM-OK" {
			instV1.Close()
			t.Fatalf("ShadowTLS v1 HTTP mismatch: %q", body)
		}
		instV1.Close()

		// 1b. ShadowTLS v2 (8-byte HMAC-SHA1 strictly over server-sent handshake bytes + TLS appdata relay)
		stlsPass := "stls-official-secret"
		donorV2Ln, err := tls.Listen("tcp", "127.0.0.1:0", &tls.Config{
			Certificates: []tls.Certificate{srvTLSCert},
		})
		if err != nil {
			t.Fatal(err)
		}
		defer donorV2Ln.Close()
		go func() {
			for {
				dc, err := donorV2Ln.Accept()
				if err != nil {
					return
				}
				go func(conn net.Conn) {
					defer conn.Close()
					_ = conn.(*tls.Conn).Handshake()
					_, _ = io.Copy(io.Discard, conn)
				}(dc)
			}
		}()

		stlsV2Ln, err := net.Listen("tcp", "127.0.0.1:0")
		if err != nil {
			t.Fatal(err)
		}
		defer stlsV2Ln.Close()
		go func() {
			for {
				cli, err := stlsV2Ln.Accept()
				if err != nil {
					return
				}
				go serveShadowTLSv2Conn(cli, []byte(stlsPass), donorV2Ln.Addr().String(), ssLn.Addr().String())
			}
		}()

		inLnV2, err := net.Listen("tcp", "127.0.0.1:0")
		if err != nil {
			t.Fatal(err)
		}
		proxyV2Port := inLnV2.Addr().(*net.TCPAddr).Port
		_ = inLnV2.Close()

		cfgV2 := fmt.Sprintf(`{
			"inbounds":[{"type":"mixed","listen":"127.0.0.1","listen_port":%d}],
			"outbounds":[
				{"type":"shadowsocks","tag":"ss-main","detour":"stls-v2","method":"2022-blake3-aes-128-gcm","password":"%s"},
				{"type":"shadowtls","tag":"stls-v2","server":"127.0.0.1","server_port":%d,"version":2,"password":"%s","tls":{"enabled":true,"server_name":"example.org","insecure":true}}
			]
		}`, proxyV2Port, ssPSKB64, stlsV2Ln.Addr().(*net.TCPAddr).Port, stlsPass)
		instV2, err := StartEngineInstance(cfgV2)
		if err != nil {
			t.Fatalf("ShadowTLS v2 StartEngineInstance failed: %v", err)
		}
		if body := fetchViaHTTPProxy(t, proxyV2Port, echoURL); body != "SUPERRAY-CLEANROOM-OK" {
			instV2.Close()
			t.Fatalf("ShadowTLS v2 HTTP mismatch: %q", body)
		}
		instV2.Close()

		// 1c. ShadowTLS v3 with >80 KB certificate chain (proves O(1) BinaryMarshaler SHA-1 state clone without 64KB buffer cap!),
		// custom ALPN ["h2"], disable_sni: true, AND sing-uot v2 UDP over ShadowTLS v3!
		bigCertChain := srvTLSCert
		for len(bigCertChain.Certificate)*len(bigCertChain.Certificate[0]) < 82000 {
			bigCertChain.Certificate = append(bigCertChain.Certificate, srvTLSCert.Certificate[0])
		}
		var observedALPN []string
		var observedSNI string
		var hsMu sync.Mutex
		donorV3BigLn, err := tls.Listen("tcp", "127.0.0.1:0", &tls.Config{
			Certificates: []tls.Certificate{bigCertChain},
			NextProtos:   []string{"h2", "http/1.1"},
			GetConfigForClient: func(chi *tls.ClientHelloInfo) (*tls.Config, error) {
				hsMu.Lock()
				observedALPN = append([]string(nil), chi.SupportedProtos...)
				observedSNI = chi.ServerName
				hsMu.Unlock()
				return nil, nil
			},
		})
		if err != nil {
			t.Fatal(err)
		}
		defer donorV3BigLn.Close()
		go func() {
			for {
				dc, err := donorV3BigLn.Accept()
				if err != nil {
					return
				}
				go func(conn net.Conn) {
					defer conn.Close()
					_ = conn.(*tls.Conn).Handshake()
					_, _ = io.Copy(io.Discard, conn)
				}(dc)
			}
		}()

		stlsV3BigLn, err := net.Listen("tcp", "127.0.0.1:0")
		if err != nil {
			t.Fatal(err)
		}
		defer stlsV3BigLn.Close()
		go func() {
			for {
				cli, err := stlsV3BigLn.Accept()
				if err != nil {
					return
				}
				go serveShadowTLSv3Conn(cli, []byte(stlsPass), donorV3BigLn.Addr().String(), ssLn.Addr().String())
			}
		}()

		_, outsV3, primaryV3, err := ParseAndBuildConfig(fmt.Sprintf(`{
			"outbounds":[
				{"type":"shadowsocks","tag":"ss-main","detour":"stls-v3","method":"2022-blake3-aes-128-gcm","password":"%s","udp_over_tcp":true},
				{"type":"shadowtls","tag":"stls-v3","server":"127.0.0.1","server_port":%d,"version":3,"password":"%s",
				 "tls":{"enabled":true,"server_name":"example.org","insecure":true,"disable_sni":true,"alpn":["h2"],"utls":{"enabled":true,"fingerprint":"chrome"}}}
			]
		}`, ssPSKB64, stlsV3BigLn.Addr().(*net.TCPAddr).Port, stlsPass))
		if err != nil {
			t.Fatal(err)
		}
		defer func() {
			for _, o := range outsV3 {
				_ = o.Close()
			}
		}()

		udpOverSTLS, err := primaryV3.DialUDP(t.Context())
		if err != nil {
			t.Fatalf("DialUDP over ShadowTLS v3 (80KB handshake) failed: %v", err)
		}
		defer udpOverSTLS.Close()

		hsMu.Lock()
		gotSNI := observedSNI
		gotALPN := observedALPN
		hsMu.Unlock()
		if gotSNI != "" {
			t.Fatalf("ShadowTLS v3 disable_sni failed: server received SNI %q", gotSNI)
		}
		if len(gotALPN) != 1 || gotALPN[0] != "h2" {
			t.Fatalf("ShadowTLS v3 uTLS ALPN override failed: got %v", gotALPN)
		}

		if err := udpOverSTLS.WriteTo([]byte("STLS-V3-UOT-PING"), common.TargetAddr{Host: "8.8.8.8", IP: net.ParseIP("8.8.8.8"), Port: 53}); err != nil {
			t.Fatal(err)
		}
		uPay, uSrc, err := udpOverSTLS.ReadFrom()
		if err != nil || string(uPay) != "SS2022-UOT:STLS-V3-UOT-PING" || uSrc.Port != 53 {
			t.Fatalf("UoT v2 over ShadowTLS v3 mismatch: pay=%q port=%d err=%v", string(uPay), uSrc.Port, err)
		}
	})

	// -------------------------------------------------------------------------
	// 2. Shadowsocks SIP022 / SIP023 Multi-User EIH (TCP + Native UDP) & All AEAD Ciphers UDP
	// -------------------------------------------------------------------------
	t.Run("Shadowsocks_SIP022_SIP023_MultiUser_EIH_TCP_And_NativeUDP_And_AllCiphers", func(t *testing.T) {
		iPSK := make([]byte, 16)
		uPSK := make([]byte, 16)
		_, _ = rand.Read(iPSK)
		_, _ = rand.Read(uPSK)
		eihPassword := base64.StdEncoding.EncodeToString(iPSK) + ":" + base64.StdEncoding.EncodeToString(uPSK)
		uPSKHash := blake3.Sum512(uPSK)

		// 2a. SIP023 Multi-User EIH TCP Server
		eihTCPLn, err := net.Listen("tcp", "127.0.0.1:0")
		if err != nil {
			t.Fatal(err)
		}
		defer eihTCPLn.Close()
		go func() {
			for {
				c, err := eihTCPLn.Accept()
				if err != nil {
					return
				}
				go func(conn net.Conn) {
					defer conn.Close()
					var cSalt [16]byte
					if _, err := io.ReadFull(conn, cSalt[:]); err != nil {
						return
					}
					var eihHdr [16]byte
					if _, err := io.ReadFull(conn, eihHdr[:]); err != nil {
						return
					}
					// Verify SIP023 TCP EIH header decrypts to blake3.Sum512(uPSK)[:16]
					idSubKey := make([]byte, 16)
					blake3.DeriveKey(idSubKey, "shadowsocks 2022 identity subkey", append(append([]byte(nil), iPSK...), cSalt[:]...))
					idBlk, _ := aes.NewCipher(idSubKey)
					var gotHash [16]byte
					idBlk.Decrypt(gotHash[:], eihHdr[:])
					if !bytes.Equal(gotHash[:], uPSKHash[:16]) {
						return
					}
					// Remainder uses uPSK with pre-read cSalt!
					serveSS2022ConnWithPreReadSalt(conn, uPSK, cSalt)
				}(c)
			}
		}()

		// 2b. SIP023 Multi-User EIH Native UDP Server
		eihUDPSrv, err := net.ListenUDP("udp", &net.UDPAddr{IP: net.ParseIP("127.0.0.1"), Port: 0})
		if err != nil {
			t.Fatal(err)
		}
		defer eihUDPSrv.Close()
		go func() {
			buf := make([]byte, 4096)
			for {
				n, cliAddr, err := eihUDPSrv.ReadFromUDP(buf)
				if err != nil {
					return
				}
				if n < 16+16+16 {
					continue
				}
				encSep := buf[:16]
				eihBlk := buf[16:32]
				body := buf[32:n]

				// Decrypt separate header using iPSK
				iBlk, _ := aes.NewCipher(iPSK)
				var sepHdr [16]byte
				iBlk.Decrypt(sepHdr[:], encSep)

				// Decrypt EIH using iPSK then XOR encSep -> must equal uPSKHash[:16]!
				var decEIH [16]byte
				iBlk.Decrypt(decEIH[:], eihBlk)
				for i := 0; i < 16; i++ {
					decEIH[i] ^= encSep[i]
				}
				if !bytes.Equal(decEIH[:], uPSKHash[:16]) {
					continue
				}

				cliSessID := binary.BigEndian.Uint64(sepHdr[0:8])
				uSub := make([]byte, 16)
				blake3.DeriveKey(uSub, "shadowsocks 2022 session subkey", append(append([]byte(nil), uPSK...), sepHdr[0:8]...))
				uBlk, _ := aes.NewCipher(uSub)
				uAEAD, _ := cipher.NewGCM(uBlk)
				plain, err := uAEAD.Open(nil, sepHdr[4:16], body, nil)
				if err != nil || len(plain) < 12 || plain[0] != 0x00 {
					continue
				}
				pr := bytes.NewReader(plain[9:])
				var padLen uint16
				_ = binary.Read(pr, binary.BigEndian, &padLen)
				if padLen > 0 {
					_, _ = io.ReadFull(pr, make([]byte, int(padLen)))
				}
				dst, _, err := common.ReadSOCKS5Addr(pr)
				if err != nil {
					continue
				}
				reqPay, _ := io.ReadAll(pr)

				// Build SIP022 server UDP response (type=1, serverSessionID, pktID=1, timestamp, clientSessionID, pad=0, addr, payload)
				var srvSep [16]byte
				_, _ = rand.Read(srvSep[0:8])
				binary.BigEndian.PutUint64(srvSep[8:16], 1)

				var respBody bytes.Buffer
				respBody.WriteByte(0x01)
				_ = binary.Write(&respBody, binary.BigEndian, uint64(time.Now().Unix()))
				_ = binary.Write(&respBody, binary.BigEndian, cliSessID)
				_ = binary.Write(&respBody, binary.BigEndian, uint16(0))
				ab, _ := dst.EncodeSOCKS5Addr()
				respBody.Write(ab)
				respBody.WriteString("EIH-UDP:")
				respBody.Write(reqPay)

				sSub := make([]byte, 16)
				blake3.DeriveKey(sSub, "shadowsocks 2022 session subkey", append(append([]byte(nil), uPSK...), srvSep[0:8]...))
				sBlk, _ := aes.NewCipher(sSub)
				sAEAD, _ := cipher.NewGCM(sBlk)
				ct := sAEAD.Seal(nil, srvSep[4:16], respBody.Bytes(), nil)

				uUserBlk, _ := aes.NewCipher(uPSK)
				var encSrvSep [16]byte
				uUserBlk.Encrypt(encSrvSep[:], srvSep[:])

				out := append(encSrvSep[:], ct...)
				_, _ = eihUDPSrv.WriteToUDP(out, cliAddr)
			}
		}()

		_, outsEIH, primaryEIHTCP, err := ParseAndBuildConfig(fmt.Sprintf(`{
			"outbounds":[{"type":"shadowsocks","tag":"eih-tcp","server":"127.0.0.1","server_port":%d,"method":"2022-blake3-aes-128-gcm","password":"%s"}]
		}`, eihTCPLn.Addr().(*net.TCPAddr).Port, eihPassword))
		if err != nil {
			t.Fatal(err)
		}
		defer func() {
			for _, o := range outsEIH {
				_ = o.Close()
			}
		}()

		eihStream, err := primaryEIHTCP.DialTCP(t.Context(), common.TargetAddr{Host: "127.0.0.1", IP: net.ParseIP("127.0.0.1"), Port: uint16(targetPort)})
		if err != nil {
			t.Fatalf("SIP023 EIH DialTCP failed: %v", err)
		}
		_, _ = fmt.Fprintf(eihStream, "GET /echo HTTP/1.1\r\nHost: 127.0.0.1\r\nConnection: close\r\n\r\n")
		httpRaw, err := io.ReadAll(eihStream)
		_ = eihStream.Close()
		if err != nil || !strings.Contains(string(httpRaw), "SUPERRAY-CLEANROOM-OK") {
			t.Fatalf("SIP023 EIH TCP HTTP response mismatch: %q err=%v", string(httpRaw), err)
		}

		_, outsEIHUDP, primaryEIHUDP, err := ParseAndBuildConfig(fmt.Sprintf(`{
			"outbounds":[{"type":"shadowsocks","tag":"eih-udp","server":"127.0.0.1","server_port":%d,"method":"2022-blake3-aes-128-gcm","password":"%s"}]
		}`, eihUDPSrv.LocalAddr().(*net.UDPAddr).Port, eihPassword))
		if err != nil {
			t.Fatal(err)
		}
		defer func() {
			for _, o := range outsEIHUDP {
				_ = o.Close()
			}
		}()
		eihUDPSess, err := primaryEIHUDP.DialUDP(t.Context())
		if err != nil {
			t.Fatalf("SIP023 EIH DialUDP failed: %v", err)
		}
		defer eihUDPSess.Close()
		if err := eihUDPSess.WriteTo([]byte("HELLO-EIH"), common.TargetAddr{Host: "1.1.1.1", IP: net.ParseIP("1.1.1.1"), Port: 53}); err != nil {
			t.Fatal(err)
		}
		gotEIHUDP, gotEIHSrc, err := eihUDPSess.ReadFrom()
		if err != nil || string(gotEIHUDP) != "EIH-UDP:HELLO-EIH" || gotEIHSrc.Port != 53 {
			t.Fatalf("SIP023 EIH Native UDP mismatch: %q port=%d err=%v", string(gotEIHUDP), gotEIHSrc.Port, err)
		}

		// 2c. 2022-blake3-chacha20-poly1305 Native UDP (24B XChaCha20-Poly1305 nonce + 0x00/0x01 header)
		ccKey := make([]byte, 32)
		_, _ = rand.Read(ccKey)
		ccUDPSrv, err := net.ListenUDP("udp", &net.UDPAddr{IP: net.ParseIP("127.0.0.1"), Port: 0})
		if err != nil {
			t.Fatal(err)
		}
		defer ccUDPSrv.Close()
		go func() {
			aead, _ := chacha20poly1305.NewX(ccKey)
			buf := make([]byte, 4096)
			for {
				n, cliAddr, err := ccUDPSrv.ReadFromUDP(buf)
				if err != nil {
					return
				}
				if n < 24+16 {
					continue
				}
				pt, err := aead.Open(nil, buf[:24], buf[24:n], nil)
				if err != nil || len(pt) < 28 {
					continue
				}
				cliSID := binary.BigEndian.Uint64(pt[0:8])
				if pt[16] != 0x00 {
					continue
				}
				pr := bytes.NewReader(pt[25:])
				var padLen uint16
				_ = binary.Read(pr, binary.BigEndian, &padLen)
				if padLen > 0 {
					_, _ = io.ReadFull(pr, make([]byte, int(padLen)))
				}
				dst, _, err := common.ReadSOCKS5Addr(pr)
				if err != nil {
					continue
				}
				pay, _ := io.ReadAll(pr)

				var resp bytes.Buffer
				var srvSID [8]byte
				_, _ = rand.Read(srvSID[:])
				resp.Write(srvSID[:])
				_ = binary.Write(&resp, binary.BigEndian, uint64(1))
				resp.WriteByte(0x01)
				_ = binary.Write(&resp, binary.BigEndian, uint64(time.Now().Unix()))
				_ = binary.Write(&resp, binary.BigEndian, cliSID)
				_ = binary.Write(&resp, binary.BigEndian, uint16(0))
				ab, _ := dst.EncodeSOCKS5Addr()
				resp.Write(ab)
				resp.WriteString("CC2022:")
				resp.Write(pay)

				var nonce [24]byte
				_, _ = rand.Read(nonce[:])
				out := append(nonce[:], aead.Seal(nil, nonce[:], resp.Bytes(), nil)...)
				_, _ = ccUDPSrv.WriteToUDP(out, cliAddr)
			}
		}()

		_, outsCC, primaryCC, err := ParseAndBuildConfig(fmt.Sprintf(`{
			"outbounds":[{"type":"shadowsocks","tag":"cc-udp","server":"127.0.0.1","server_port":%d,"method":"2022-blake3-chacha20-poly1305","password":"%s"}]
		}`, ccUDPSrv.LocalAddr().(*net.UDPAddr).Port, base64.StdEncoding.EncodeToString(ccKey)))
		if err != nil {
			t.Fatal(err)
		}
		defer func() {
			for _, o := range outsCC {
				_ = o.Close()
			}
		}()
		ccSess, err := primaryCC.DialUDP(t.Context())
		if err != nil {
			t.Fatal(err)
		}
		defer ccSess.Close()
		if err := ccSess.WriteTo([]byte("PING24"), common.TargetAddr{Host: "9.9.9.9", IP: net.ParseIP("9.9.9.9"), Port: 53}); err != nil {
			t.Fatal(err)
		}
		ccRx, _, err := ccSess.ReadFrom()
		if err != nil || string(ccRx) != "CC2022:PING24" {
			t.Fatalf("2022-blake3-chacha20-poly1305 Native UDP mismatch: %q err=%v", string(ccRx), err)
		}
	})

	// -------------------------------------------------------------------------
	// 2b. AnyTLS v2: Pre-warmed min_idle_session, custom padding_scheme, cmdUpdatePaddingScheme,
	//     idle_session_timeout pruning, and UoT v2 IPv6 (0x01) + Domain (0x02) UDP!
	// -------------------------------------------------------------------------
	t.Run("AnyTLSv2_PrewarmedPool_CustomPadding_DynamicUpdate_IdleTimeout_UoTv2_IPv6_Domain", func(t *testing.T) {
		anyPass := "anytls-pool-pass"
		expectHash := sha256.Sum256([]byte(anyPass))
		var acceptedSessions int
		var sawSettingsOnWarm int
		var anyMu sync.Mutex

		anyLn, err := tls.Listen("tcp", "127.0.0.1:0", &tls.Config{Certificates: []tls.Certificate{srvTLSCert}})
		if err != nil {
			t.Fatal(err)
		}
		defer anyLn.Close()

		go func() {
			for {
				conn, err := anyLn.Accept()
				if err != nil {
					return
				}
				go func(c net.Conn) {
					defer c.Close()
					var authHdr [34]byte
					if _, err := io.ReadFull(c, authHdr[:]); err != nil || !bytes.Equal(authHdr[:32], expectHash[:]) {
						return
					}
					pad0 := int(binary.BigEndian.Uint16(authHdr[32:34]))
					if pad0 > 0 {
						_, _ = io.ReadFull(c, make([]byte, pad0))
					}
					anyMu.Lock()
					acceptedSessions++
					anyMu.Unlock()

					sendFrame := func(cmd byte, sid uint32, data []byte) {
						f := make([]byte, 7+len(data))
						f[0] = cmd
						binary.BigEndian.PutUint32(f[1:5], sid)
						binary.BigEndian.PutUint16(f[5:7], uint16(len(data)))
						copy(f[7:], data)
						_, _ = c.Write(f)
					}

					var streamBuf bytes.Buffer
					gotTarget := false
					gotUoT := false
					var hdr [7]byte
					for {
						if _, err := io.ReadFull(c, hdr[:]); err != nil {
							return
						}
						cmd := hdr[0]
						sid := binary.BigEndian.Uint32(hdr[1:5])
						l := int(binary.BigEndian.Uint16(hdr[5:7]))
						var data []byte
						if l > 0 {
							data = make([]byte, l)
							if _, err := io.ReadFull(c, data); err != nil {
								return
							}
						}
						switch cmd {
						case 4: // cmdSettings flushed immediately on pre-warmed session!
							anyMu.Lock()
							sawSettingsOnWarm++
							anyMu.Unlock()
							sendFrame(10, 0, []byte("v=2"))
							// Also push dynamic cmdUpdatePaddingScheme (cmd=8)!
							sendFrame(8, 0, []byte("stop=4\n0=12-12\n1=20-30\n"))
						case 2: // cmdPSH
							streamBuf.Write(data)
							if !gotTarget {
								dst, _, err := common.ReadSOCKS5Addr(&streamBuf)
								if err != nil || dst.Host != common.UoTV2MagicHost {
									return
								}
								gotTarget = true
								sendFrame(7, sid, nil)
							}
							if gotTarget && !gotUoT && streamBuf.Len() >= 8 {
								isConn, _, err := common.ReadUoTV2Request(&streamBuf)
								if err != nil || isConn {
									return
								}
								gotUoT = true
							}
							for gotUoT && streamBuf.Len() > 0 {
								snap := streamBuf.Bytes()
								r := bytes.NewReader(snap)
								pay, addr, err := common.ReadUoTV2Packet(r)
								if err != nil {
									break
								}
								consumed := len(snap) - r.Len()
								streamBuf.Next(consumed)
								var reply bytes.Buffer
								_ = common.WriteUoTV2Packet(&reply, append([]byte("ANY-UOT:"), pay...), addr)
								sendFrame(2, sid, reply.Bytes())
							}
						}
					}
				}(conn)
			}
		}()

		_, outsAny, primaryAny, err := ParseAndBuildConfig(fmt.Sprintf(`{
			"outbounds":[{
				"type":"anytls","tag":"any-pool","server":"127.0.0.1","server_port":%d,
				"password":"%s",
				"min_idle_session":2,
				"idle_session_check_interval":"60ms",
				"idle_session_timeout":"160ms",
				"padding_scheme":["stop=4","0=16-16","1=32-48"],
				"tls":{"enabled":true,"server_name":"example.org","insecure":true}
			}]
		}`, anyLn.Addr().(*net.TCPAddr).Port, anyPass))
		if err != nil {
			t.Fatal(err)
		}
		defer func() {
			for _, o := range outsAny {
				_ = o.Close()
			}
		}()

		// Wait 120ms for min_idle_session=2 pre-warming to dial & flush cmdSettings immediately without stream open!
		time.Sleep(120 * time.Millisecond)
		anyMu.Lock()
		warmAccepted := acceptedSessions
		warmSettings := sawSettingsOnWarm
		anyMu.Unlock()
		if warmAccepted < 2 || warmSettings < 2 {
			t.Fatalf("AnyTLS min_idle_session=2 pre-warm / immediate cmdSettings flush failed: accepted=%d settings=%d", warmAccepted, warmSettings)
		}

		// Test UoT v2 with IPv6 (0x01) AND Domain (0x02) destinations!
		anyUDP, err := primaryAny.DialUDP(t.Context())
		if err != nil {
			t.Fatal(err)
		}
		if err := anyUDP.WriteTo([]byte("V6PKT"), common.TargetAddr{Host: "2606:4700:4700::1111", IP: net.ParseIP("2606:4700:4700::1111"), Port: 53}); err != nil {
			t.Fatal(err)
		}
		rxV6, srcV6, err := anyUDP.ReadFrom()
		if err != nil || string(rxV6) != "ANY-UOT:V6PKT" || srcV6.Port != 53 {
			t.Fatalf("AnyTLS UoT v2 IPv6 mismatch: %q src=%+v err=%v", string(rxV6), srcV6, err)
		}
		if err := anyUDP.WriteTo([]byte("DOMPKT"), common.TargetAddr{Host: "dns.google", Port: 853}); err != nil {
			t.Fatal(err)
		}
		rxDom, srcDom, err := anyUDP.ReadFrom()
		if err != nil || string(rxDom) != "ANY-UOT:DOMPKT" || srcDom.Host != "dns.google" || srcDom.Port != 853 {
			t.Fatalf("AnyTLS UoT v2 Domain mismatch: %q src=%+v err=%v", string(rxDom), srcDom, err)
		}
		_ = anyUDP.Close()
	})

	// -------------------------------------------------------------------------
	// 3. TUIC v5: 0-RTT SessionCache Reuse, QUIC UniStream UDP ("quic"), udp_over_stream, Congestion, Heartbeat
	// -------------------------------------------------------------------------
	t.Run("TUICv5_0RTT_SessionCache_QUIC_UniStreamUDP_UDPOverStream_Congestion_Heartbeat", func(t *testing.T) {
		tuicUUID := uuid.New()
		tuicPass := "tuic-official-pass"
		var resumeCount int
		var tuicMu sync.Mutex

		qTLS := &tls.Config{
			Certificates: []tls.Certificate{srvTLSCert},
			NextProtos:   []string{"h3"},
		}
		udpConn, err := net.ListenUDP("udp", &net.UDPAddr{IP: net.ParseIP("127.0.0.1"), Port: 0})
		if err != nil {
			t.Fatal(err)
		}
		defer udpConn.Close()
		qTr := &quic.Transport{Conn: udpConn}
		defer qTr.Close()
		qLn, err := qTr.ListenEarly(qTLS, &quic.Config{EnableDatagrams: true, Allow0RTT: true})
		if err != nil {
			t.Fatal(err)
		}
		defer qLn.Close()

		var gotUniUDP, gotDissociate, gotHeartbeat bool
		go func() {
			for {
				qc, err := qLn.Accept(t.Context())
				if err != nil {
					return
				}
				go func(conn *quic.Conn) {
					<-conn.HandshakeComplete()
					if conn.ConnectionState().TLS.DidResume {
						tuicMu.Lock()
						resumeCount++
						tuicMu.Unlock()
					}
					// Accept unidirectional streams (Authenticate=0x00, Packet in "quic" mode=0x02, Dissociate=0x03, Heartbeat=0x04)
					go func() {
						for {
							us, err := conn.AcceptUniStream(t.Context())
							if err != nil {
								return
							}
							go func(r *quic.ReceiveStream) {
								var verCmd [2]byte
								if _, err := io.ReadFull(r, verCmd[:]); err != nil || verCmd[0] != 0x05 {
									return
								}
								switch verCmd[1] {
								case 0x00: // Authenticate
									var uBytes [16]byte
									var tok [32]byte
									_, _ = io.ReadFull(r, uBytes[:])
									_, _ = io.ReadFull(r, tok[:])
								case 0x02: // QUIC unidirectional stream UDP packet ([assoc_id(2B) | pkt_id(2B) | frag_total(1B) | frag_id(1B) | size(2B)])
									var hdr [8]byte
									if _, err := io.ReadFull(r, hdr[:]); err != nil {
										return
									}
									assocID := binary.BigEndian.Uint16(hdr[0:2])
									pSize := int(binary.BigEndian.Uint16(hdr[6:8]))
									dst, err := readTUICAddrForTest(r)
									if err != nil {
										return
									}
									pay := make([]byte, pSize)
									_, _ = io.ReadFull(r, pay)
									tuicMu.Lock()
									gotUniUDP = true
									tuicMu.Unlock()

									// Reply via server->client unidirectional stream
									ws, err := conn.OpenUniStream()
									if err == nil {
										replyPay := append([]byte("QUIC-UNI:"), pay...)
										var out bytes.Buffer
										out.Write([]byte{0x05, 0x02})
										_ = binary.Write(&out, binary.BigEndian, assocID)
										_ = binary.Write(&out, binary.BigEndian, uint16(1))
										out.Write([]byte{1, 0})
										_ = binary.Write(&out, binary.BigEndian, uint16(len(replyPay)))
										writeTUICAddrForTest(&out, dst)
										out.Write(replyPay)
										_, _ = ws.Write(out.Bytes())
										_ = ws.Close()
									}
								case 0x03: // Dissociate
									tuicMu.Lock()
									firstDiss := !gotDissociate
									gotDissociate = true
									tuicMu.Unlock()
									if firstDiss {
										// Simulate network roam / server connection drop after first session dissociates
										// so the client Outbound reconnects using its persistent tls.ClientSessionCache!
										go func(c *quic.Conn) {
											time.Sleep(15 * time.Millisecond)
											_ = c.CloseWithError(0, "simulated network roam")
										}(conn)
									}
								case 0x04: // Heartbeat
									tuicMu.Lock()
									gotHeartbeat = true
									tuicMu.Unlock()
								}
							}(us)
						}
					}()
					// Accept bidirectional streams (UoS UDP when dst == sp.v2.udp-over-tcp.arpa)
					for {
						bs, err := conn.AcceptStream(t.Context())
						if err != nil {
							return
						}
						go func(s *quic.Stream) {
							defer s.Close()
							var vc [2]byte
							if _, err := io.ReadFull(s, vc[:]); err != nil || vc[0] != 0x05 || vc[1] != 0x01 {
								return
							}
							dst, err := readTUICAddrForTest(s)
							if err != nil {
								return
							}
							if dst.Host == common.UoTV2MagicHost {
								_, _, err := common.ReadUoTV2Request(s)
								if err != nil {
									return
								}
								pay, addr, err := common.ReadUoTV2Packet(s)
								if err != nil {
									return
								}
								_ = common.WriteUoTV2Packet(s, append([]byte("TUIC-UOS:"), pay...), addr)
							}
						}(bs)
					}
				}(qc)
			}
		}()

		// Build TUIC outbound with zero_rtt_handshake, udp_relay_mode="quic", congestion_control="bbr", disable_sni=true, heartbeat="80ms"
		_, outsTUIC, primaryTUIC, err := ParseAndBuildConfig(fmt.Sprintf(`{
			"outbounds":[{
				"type":"tuic","tag":"tuic-quic","server":"127.0.0.1","server_port":%d,
				"uuid":"%s","password":"%s",
				"udp_relay_mode":"quic","zero_rtt_handshake":true,"congestion_control":"bbr","heartbeat":"80ms",
				"tls":{"enabled":true,"server_name":"example.org","disable_sni":true,"insecure":true,"alpn":["h3"]}
			}]
		}`, udpConn.LocalAddr().(*net.UDPAddr).Port, tuicUUID.String(), tuicPass))
		if err != nil {
			t.Fatal(err)
		}

		u1, err := primaryTUIC.DialUDP(t.Context())
		if err != nil {
			t.Fatalf("TUIC quic-mode DialUDP failed: %v", err)
		}
		if err := u1.WriteTo([]byte("HELLO-UNI"), common.TargetAddr{Host: "1.1.1.1", IP: net.ParseIP("1.1.1.1"), Port: 53}); err != nil {
			t.Fatal(err)
		}
		rxUni, _, err := u1.ReadFrom()
		if err != nil || string(rxUni) != "QUIC-UNI:HELLO-UNI" {
			t.Fatalf("TUIC quic-mode UDP mismatch: %q err=%v", string(rxUni), err)
		}
		time.Sleep(130 * time.Millisecond) // allow at least 1 heartbeat + TLS session ticket delivery
		_ = u1.Close()                     // triggers cmdDissociate -> server closes first QUIC conn
		time.Sleep(60 * time.Millisecond)

		// Dial again on the SAME Outbound after server closed first QUIC conn: proves BOTH transparent reconnect AND persistent tls.ClientSessionCache resumption!
		u2, err := primaryTUIC.DialUDP(t.Context())
		if err != nil {
			t.Fatalf("TUIC second DialUDP (0-RTT session resumption) failed: %v", err)
		}
		if err := u2.WriteTo([]byte("AFTER-ROAM"), common.TargetAddr{Host: "1.1.1.1", IP: net.ParseIP("1.1.1.1"), Port: 53}); err != nil {
			t.Fatal(err)
		}
		rx2, _, err := u2.ReadFrom()
		if err != nil || string(rx2) != "QUIC-UNI:AFTER-ROAM" {
			t.Fatalf("TUIC post-reconnect UDP mismatch: %q err=%v", string(rx2), err)
		}
		_ = u2.Close()
		for _, o := range outsTUIC {
			_ = o.Close()
		}

		tuicMu.Lock()
		uniOK, dissOK, hbOK, resumed := gotUniUDP, gotDissociate, gotHeartbeat, resumeCount
		tuicMu.Unlock()
		if !uniOK || !dissOK || !hbOK {
			t.Fatalf("TUIC v5 feature flags incomplete: uniUDP=%v dissociate=%v heartbeat=%v", uniOK, dissOK, hbOK)
		}
		if resumed < 1 {
			t.Fatalf("TUIC v5 persistent TLS ClientSessionCache did not resume on reconnect (resumeCount=%d)", resumed)
		}

		// Also verify `udp_over_stream: true` + `congestion_control: "cubic"`
		_, outsUoS, primaryUoS, err := ParseAndBuildConfig(fmt.Sprintf(`{
			"outbounds":[{
				"type":"tuic","tag":"tuic-uos","server":"127.0.0.1","server_port":%d,
				"uuid":"%s","password":"%s",
				"udp_over_stream":true,"congestion_control":"cubic",
				"tls":{"enabled":true,"server_name":"example.org","insecure":true,"alpn":["h3"]}
			}]
		}`, udpConn.LocalAddr().(*net.UDPAddr).Port, tuicUUID.String(), tuicPass))
		if err != nil {
			t.Fatal(err)
		}
		defer func() {
			for _, o := range outsUoS {
				_ = o.Close()
			}
		}()
		uosSess, err := primaryUoS.DialUDP(t.Context())
		if err != nil {
			t.Fatal(err)
		}
		defer uosSess.Close()
		if err := uosSess.WriteTo([]byte("PING-UOS"), common.TargetAddr{Host: "8.8.4.4", IP: net.ParseIP("8.8.4.4"), Port: 53}); err != nil {
			t.Fatal(err)
		}
		uosRx, _, err := uosSess.ReadFrom()
		if err != nil || string(uosRx) != "TUIC-UOS:PING-UOS" {
			t.Fatalf("TUIC udp_over_stream mismatch: %q err=%v", string(uosRx), err)
		}
	})

	// -------------------------------------------------------------------------
	// 4. SSH Tunnel: Pinned host_key Pass AND Mismatch Rejection + Encrypted Private Key
	// -------------------------------------------------------------------------
	t.Run("SSH_PinnedHostKey_Pass_And_MismatchReject_EncryptedKey", func(t *testing.T) {
		_, hostPriv, _ := ed25519.GenerateKey(rand.Reader)
		hostSigner, _ := ssh.NewSignerFromKey(hostPriv)
		pinnedAuthorizedKey := strings.TrimSpace(string(ssh.MarshalAuthorizedKey(hostSigner.PublicKey())))

		_, wrongPriv, _ := ed25519.GenerateKey(rand.Reader)
		wrongSigner, _ := ssh.NewSignerFromKey(wrongPriv)
		wrongAuthorizedKey := strings.TrimSpace(string(ssh.MarshalAuthorizedKey(wrongSigner.PublicKey())))

		// Generate passphrase-encrypted RSA client private key (PEM Proc-Type: 4,ENCRYPTED)
		cliRSA, _ := rsa.GenerateKey(rand.Reader, 2048)
		cliSigner, _ := ssh.NewSignerFromKey(cliRSA)
		keyPass := "ssh-key-secret-2027"
		// MarshalEncryptedPrivateKey / x509.EncryptPEMBlock for test fixture
		//nolint:staticcheck // Intentional test fixture for RFC 1423 encrypted PEM support in ssh.ParseRawPrivateKeyWithPassphrase
		encBlock, err := x509.EncryptPEMBlock(rand.Reader, "RSA PRIVATE KEY", x509.MarshalPKCS1PrivateKey(cliRSA), []byte(keyPass), x509.PEMCipherAES256)
		if err != nil {
			t.Fatal(err)
		}
		encPrivPEM, _ := pemToJSONEscaped(string(pem.EncodeToMemory(encBlock)))

		sshCfg := &ssh.ServerConfig{
			PublicKeyCallback: func(_ ssh.ConnMetadata, pub ssh.PublicKey) (*ssh.Permissions, error) {
				if bytes.Equal(pub.Marshal(), cliSigner.PublicKey().Marshal()) {
					return &ssh.Permissions{}, nil
				}
				return nil, fmt.Errorf("unauthorized key")
			},
		}
		sshCfg.AddHostKey(hostSigner)

		sshLn, err := net.Listen("tcp", "127.0.0.1:0")
		if err != nil {
			t.Fatal(err)
		}
		defer sshLn.Close()
		go func() {
			for {
				tc, err := sshLn.Accept()
				if err != nil {
					return
				}
				go func(c net.Conn) {
					sc, chans, reqs, err := ssh.NewServerConn(c, sshCfg)
					if err != nil {
						_ = c.Close()
						return
					}
					defer sc.Close()
					go ssh.DiscardRequests(reqs)
					for newCh := range chans {
						if newCh.ChannelType() != "direct-tcpip" {
							_ = newCh.Reject(ssh.UnknownChannelType, "unsupported")
							continue
						}
						var d struct {
							Host string
							Port uint32
							Orig string
							OP   uint32
						}
						_ = ssh.Unmarshal(newCh.ExtraData(), &d)
						up, err := net.Dial("tcp", fmt.Sprintf("%s:%d", d.Host, d.Port))
						if err != nil {
							_ = newCh.Reject(ssh.ConnectionFailed, err.Error())
							continue
						}
						ch, rqs, err := newCh.Accept()
						if err != nil {
							_ = up.Close()
							continue
						}
						go ssh.DiscardRequests(rqs)
						go func() {
							defer ch.Close()
							defer up.Close()
							go func() { _, _ = io.Copy(up, ch) }()
							_, _ = io.Copy(ch, up)
						}()
					}
				}(tc)
			}
		}()

		tPort := targetPort

		// 4a. Wrong pinned host_key MUST fail handshake!
		_, outsBad, primaryBad, err := ParseAndBuildConfig(fmt.Sprintf(`{
			"outbounds":[{
				"type":"ssh","tag":"ssh-bad","server":"127.0.0.1","server_port":%d,
				"user":"tester","private_key":%s,"private_key_passphrase":"%s",
				"host_key":["%s"],"host_key_algorithms":["ssh-ed25519"]
			}]
		}`, sshLn.Addr().(*net.TCPAddr).Port, encPrivPEM, keyPass, wrongAuthorizedKey))
		if err != nil {
			t.Fatal(err)
		}
		if _, err := primaryBad.DialTCP(t.Context(), common.TargetAddr{Host: "127.0.0.1", Port: uint16(tPort)}); err == nil {
			for _, o := range outsBad {
				_ = o.Close()
			}
			t.Fatal("SSH outbound accepted mismatched pinned host_key!")
		}
		for _, o := range outsBad {
			_ = o.Close()
		}

		// 4b. Matching pinned host_key + encrypted private key MUST succeed!
		_, outsGood, primaryGood, err := ParseAndBuildConfig(fmt.Sprintf(`{
			"outbounds":[{
				"type":"ssh","tag":"ssh-good","server":"127.0.0.1","server_port":%d,
				"user":"tester","private_key":%s,"private_key_passphrase":"%s",
				"host_key":["%s"],"host_key_algorithms":["ssh-ed25519"]
			}]
		}`, sshLn.Addr().(*net.TCPAddr).Port, encPrivPEM, keyPass, pinnedAuthorizedKey))
		if err != nil {
			t.Fatal(err)
		}
		defer func() {
			for _, o := range outsGood {
				_ = o.Close()
			}
		}()
		sshConn, err := primaryGood.DialTCP(t.Context(), common.TargetAddr{Host: "127.0.0.1", Port: uint16(tPort)})
		if err != nil {
			t.Fatalf("SSH DialTCP with matching pinned host_key failed: %v", err)
		}
		_, _ = fmt.Fprintf(sshConn, "GET /echo HTTP/1.1\r\nHost: 127.0.0.1\r\nConnection: close\r\n\r\n")
		sshResp, _ := io.ReadAll(sshConn)
		_ = sshConn.Close()
		if !strings.Contains(string(sshResp), "SUPERRAY-CLEANROOM-OK") {
			t.Fatalf("SSH response mismatch: %q", string(sshResp))
		}
	})

	// -------------------------------------------------------------------------
	// 5. OpenVPN 2.6+: Compression Modes (v1, v1-swap, v2, Raw LZ4), Anti-Replay,
	//    tls-crypt-v2, tls-ekm, Encrypted <key>, Multi-Remote Failover, and Live P_CONTROL_SOFT_RESET_V1 Renegotiation
	// -------------------------------------------------------------------------
	t.Run("OpenVPN_CompModes_LZ4_AntiReplay_TLSCryptV2_TLSEKM_MultiRemote_And_SoftResetRenegotiation", func(t *testing.T) {
		// 5a. Compression wire modes (v1, v1-swap 0xFB + 0x69 LZ4, v2 0-byte / 0x50,0x00 / 0x50,0x01 LZ4) & Anti-Replay
		key2 := make([]byte, 256)
		_, _ = rand.Read(key2)
		srvKey2 := make([]byte, 256)
		copy(srvKey2[0:128], key2[128:256])
		copy(srvKey2[128:256], key2[0:128])

		for _, mode := range []string{"v1", "v1-swap", "v2"} {
			cliDC, err := openvpn.NewDataChannelCrypto("AES-256-GCM", "SHA256", key2, true, 7, 0, true, mode)
			if err != nil {
				t.Fatal(err)
			}
			srvDC, err := openvpn.NewDataChannelCrypto("AES-256-GCM", "SHA256", srvKey2, true, 7, 0, true, mode)
			if err != nil {
				t.Fatal(err)
			}
			// Test both standard IPv4 first byte (0x45) AND 0x50 first byte (triggers v2 [0x50, 0x00] escape!)
			for _, pfx := range []byte{0x45, 0x50} {
				orig := append([]byte{pfx}, []byte("-OPENVPN-COMP-PAYLOAD-1234567890")...)
				w, err := cliDC.EncryptDataPacket(orig)
				if err != nil {
					t.Fatal(err)
				}
				dec, err := srvDC.DecryptDataPacket(w)
				if err != nil || !bytes.Equal(dec, orig) {
					t.Fatalf("OpenVPN compMode=%s pfx=0x%02x roundtrip mismatch: got=%x err=%v", mode, pfx, dec, err)
				}
				// Replaying the exact same wire packet MUST be rejected by anti-replay!
				if _, replayErr := srvDC.DecryptDataPacket(w); replayErr == nil {
					t.Fatalf("OpenVPN compMode=%s failed to reject replayed packet!", mode)
				}
			}
		}

		// Verify LZ4 raw block decompressor on compressed OpenVPN `0x69` (`v1-swap`) and `[0x50, 0x01]` (`v2`) server downlink packets!
		// Construct a valid raw LZ4 block for "ABCDABCDABCDABCDEND" (literal "ABCD" + match offset=4, len=12 (token low nibble=8) + trailing literal "END"):
		// Seq 1: token = (4 << 4) | 8 = 0x48, literals = "ABCD", offset = 0x04, 0x00 (LE 4) -> produces "ABCD" + 12 bytes = "ABCDABCDABCDABCD"
		// Seq 2 (final): token = (3 << 4) | 0 = 0x30, literals = "END"
		lz4Raw := []byte{0x48, 'A', 'B', 'C', 'D', 0x04, 0x00, 0x30, 'E', 'N', 'D'}
		wantLZ4Plain := []byte("ABCDABCDABCDABCDEND")
		gotLZ4, err := openvpn.DecompressLZ4Block(lz4Raw, 4096)
		if err != nil || !bytes.Equal(gotLZ4, wantLZ4Plain) {
			t.Fatalf("DecompressLZ4Block mismatch: got=%q err=%v", string(gotLZ4), err)
		}

		// Encrypt `[0x50, 0x01] || lz4Raw` from a raw (no-comp) server DC to a `v2` client DC -> client must decompress transparently!
		rawSrvDC, _ := openvpn.NewDataChannelCrypto("CHACHA20-POLY1305", "SHA256", srvKey2, true, 9, 0, false)
		v2CliDC, _ := openvpn.NewDataChannelCrypto("CHACHA20-POLY1305", "SHA256", key2, true, 9, 0, true, "v2")
		lz4V2Wire, err := rawSrvDC.EncryptDataPacket(append([]byte{0x50, 0x01}, lz4Raw...))
		if err != nil {
			t.Fatal(err)
		}
		decV2LZ4, err := v2CliDC.DecryptDataPacket(lz4V2Wire)
		if err != nil || !bytes.Equal(decV2LZ4, wantLZ4Plain) {
			t.Fatalf("OpenVPN LZ4v2 [0x50, 0x01] downlink decompress failed: got=%q err=%v", string(decV2LZ4), err)
		}

		// Encrypt `[0x69] || lz4Raw[1:] || lz4Raw[0]` (OpenVPN `comp-lz4.c` tail-swapped `LZ4_COMPRESS_BYTE`) to a `v1-swap` client DC!
		v1SwapCliDC, _ := openvpn.NewDataChannelCrypto("CHACHA20-POLY1305", "SHA256", key2, true, 9, 0, true, "v1-swap")
		swappedLZ4 := make([]byte, 1+len(lz4Raw))
		swappedLZ4[0] = 0x69
		copy(swappedLZ4[1:len(lz4Raw)], lz4Raw[1:])
		swappedLZ4[len(lz4Raw)] = lz4Raw[0]
		lz4V1SwapWire, err := rawSrvDC.EncryptDataPacket(swappedLZ4)
		if err != nil {
			t.Fatal(err)
		}
		decV1SwapLZ4, err := v1SwapCliDC.DecryptDataPacket(lz4V1SwapWire)
		if err != nil || !bytes.Equal(decV1SwapLZ4, wantLZ4Plain) {
			t.Fatalf("OpenVPN LZ4 v1-swap (0x69) downlink decompress failed: got=%q err=%v", string(decV1SwapLZ4), err)
		}

		// 5b. Full Live OpenVPN TCP Tunnel Testing:
		//     - Encrypted `<key>` PEM with `#superray-key-passphrase`
		//     - `tls-crypt-v2` (`P_CONTROL_HARD_RESET_CLIENT_V3` opcode 10 + `WKc` metadata tail!)
		//     - Multi-remote failover (`remote 127.0.0.1 <dead_tcp_port> tcp` -> `remote 127.0.0.1 <live_tcp_port> tcp`)
		//     - `key-derivation tls-ekm` (`RFC 5705 EXPORTER-OpenVPN-datakeys`)
		//     - Pushed `ifconfig-ipv6`, split `route`, `compress stub-v2`
		//     - Live `P_CONTROL_SOFT_RESET_V1` key renegotiation (`key_id = 0 -> 1`) with uninterrupted `utun` IPv4 + IPv6 packet delivery!
		caPEM, _, _, cliCertPEM, cliKeyPEM, ovpnSrvCert := generateTestCertPair(t)
		blk, _ := pem.Decode([]byte(cliKeyPEM))
		ovpnKeyPass := "ovpn-pem-pass-2027"
		//nolint:staticcheck // Intentional RFC 1423 encrypted <key> block test
		encCliKeyBlk, err := x509.EncryptPEMBlock(rand.Reader, blk.Type, blk.Bytes, []byte(ovpnKeyPass), x509.PEMCipherAES256)
		if err != nil {
			t.Fatal(err)
		}
		encCliKeyPEM := string(pem.EncodeToMemory(encCliKeyBlk))

		// Build tls-crypt-v2 client PEM: 256B static key + 48B WKc
		v2StaticKey := make([]byte, 256)
		wkcBytes := bytes.Repeat([]byte{0xA5}, 48)
		_, _ = rand.Read(v2StaticKey)
		tlsCryptV2ClientPEM := string(pem.EncodeToMemory(&pem.Block{
			Type:  "OpenVPN tls-crypt-v2 client key",
			Bytes: append(append([]byte(nil), v2StaticKey...), wkcBytes...),
		}))

		// Closed TCP port for multi-remote failover verification
		deadLn, err := net.Listen("tcp", "127.0.0.1:0")
		if err != nil {
			t.Fatal(err)
		}
		deadPort := deadLn.Addr().(*net.TCPAddr).Port
		_ = deadLn.Close()

		liveLn, err := net.Listen("tcp", "127.0.0.1:0")
		if err != nil {
			t.Fatal(err)
		}
		defer liveLn.Close()
		livePort := liveLn.Addr().(*net.TCPAddr).Port

		triggerRenegCh := make(chan struct{})
		renegDoneCh := make(chan struct{})
		sawHardResetV3 := make(chan bool, 1)

		go runTestOpenVPNTLSCryptV2RenegTCPServer(t, liveLn, v2StaticKey, wkcBytes, caPEM, ovpnSrvCert, triggerRenegCh, renegDoneCh, sawHardResetV3)

		fds, err := syscall.Socketpair(syscall.AF_UNIX, syscall.SOCK_DGRAM, 0)
		if err != nil {
			t.Fatal(err)
		}
		defer syscall.Close(fds[0])
		defer syscall.Close(fds[1])

		ovpnCfg := fmt.Sprintf(`client
dev tun
proto tcp
remote 127.0.0.1 %d tcp
remote 127.0.0.1 %d tcp
cipher CHACHA20-POLY1305
auth SHA256
#superray-key-passphrase %s
<ca>
%s</ca>
<cert>
%s</cert>
<key>
%s</key>
<tls-crypt-v2>
%s</tls-crypt-v2>
`, deadPort, livePort, base64.StdEncoding.EncodeToString([]byte(ovpnKeyPass)), caPEM, cliCertPEM, encCliKeyPEM, tlsCryptV2ClientPEM)

		prof, err := openvpn.ParseAndValidateOVPN(ovpnCfg, "OVPN-2.6-Full", "", "")
		if err != nil {
			t.Fatalf("ParseAndValidateOVPN tls-crypt-v2 + encrypted key failed: %v", err)
		}
		profJSON, err := prof.ToJSON()
		if err != nil {
			t.Fatal(err)
		}

		var gotNetCfg openvpn.DynamicTunnelSettings
		netReadyCh := make(chan struct{}, 1)
		tun, err := openvpn.StartTunnel(profJSON, fds[0], openvpn.TunnelCallbacks{
			OnNetworkSettings: func(cfg openvpn.DynamicTunnelSettings) {
				gotNetCfg = cfg
				select {
				case netReadyCh <- struct{}{}:
				default:
				}
			},
		})
		if err != nil {
			t.Fatalf("OpenVPN StartTunnel (failover + tls-crypt-v2 + tls-ekm + encrypted key) failed: %v", err)
		}
		defer tun.Stop()

		select {
		case <-netReadyCh:
		case <-time.After(3 * time.Second):
			t.Fatal("timed out waiting for OpenVPN OnNetworkSettings")
		}
		if ok := <-sawHardResetV3; !ok {
			t.Fatal("server did not observe valid P_CONTROL_HARD_RESET_CLIENT_V3 with WKc!")
		}
		if gotNetCfg.IPv6Address != "fd00:beef::2" || gotNetCfg.IPv6PrefixLength != 64 || gotNetCfg.RedirectGateway || len(gotNetCfg.Routes) != 1 || gotNetCfg.Routes[0].Network != "10.99.0.0" {
			t.Fatalf("pushed split routes / IPv6 mismatch: %+v", gotNetCfg)
		}

		// Send IPv4 packet on key_id = 0 via utun socketpair and verify echo
		ipv4Pkt := make([]byte, 28)
		ipv4Pkt[0] = 0x45
		copy(ipv4Pkt[20:], []byte("KEY0-V4!"))
		utunV4 := make([]byte, 4+len(ipv4Pkt))
		binary.BigEndian.PutUint32(utunV4[0:4], syscall.AF_INET)
		copy(utunV4[4:], ipv4Pkt)
		if _, err := syscall.Write(fds[1], utunV4); err != nil {
			t.Fatal(err)
		}
		rxBuf := make([]byte, 2048)
		_ = syscall.SetNonblock(fds[1], false)
		rn, err := syscall.Read(fds[1], rxBuf)
		if err != nil || !bytes.Equal(rxBuf[4:rn], ipv4Pkt) {
			t.Fatalf("key_id=0 IPv4 echo mismatch: got=%x err=%v", rxBuf[:rn], err)
		}

		// Trigger live server `P_CONTROL_SOFT_RESET_V1` renegotiation to `key_id = 1`!
		close(triggerRenegCh)
		select {
		case <-renegDoneCh:
		case <-time.After(5 * time.Second):
			t.Fatal("timed out waiting for live OpenVPN P_CONTROL_SOFT_RESET_V1 key_id=1 renegotiation")
		}
		time.Sleep(50 * time.Millisecond)

		// Send IPv6 packet (40B header + payload) after key rotation -> must encrypt & echo on `key_id = 1`!
		ipv6Pkt := make([]byte, 48)
		ipv6Pkt[0] = 0x60 // IPv6 version 6
		copy(ipv6Pkt[40:], []byte("KEY1-V6!"))
		utunV6 := make([]byte, 4+len(ipv6Pkt))
		binary.BigEndian.PutUint32(utunV6[0:4], syscall.AF_INET6)
		copy(utunV6[4:], ipv6Pkt)
		if _, err := syscall.Write(fds[1], utunV6); err != nil {
			t.Fatal(err)
		}
		rn6, err := syscall.Read(fds[1], rxBuf)
		if err != nil || binary.BigEndian.Uint32(rxBuf[0:4]) != syscall.AF_INET6 || !bytes.Equal(rxBuf[4:rn6], ipv6Pkt) {
			t.Fatalf("key_id=1 post-renegotiation IPv6 echo mismatch: got=%x err=%v", rxBuf[:rn6], err)
		}
	})
}

func serveSS2022ConnWithPreReadSalt(c net.Conn, psk []byte, cSalt [16]byte) {
	cSub := make([]byte, 16)
	blake3.DeriveKey(cSub, "shadowsocks 2022 session subkey", append(append([]byte(nil), psk...), cSalt[:]...))
	cBlk, _ := aes.NewCipher(cSub)
	cAEAD, _ := cipher.NewGCM(cBlk)
	var cNonce [12]byte
	incN := func(n *[12]byte) {
		for i := 0; i < 12; i++ {
			n[i]++
			if n[i] != 0 {
				return
			}
		}
	}

	encFixed := make([]byte, 11+16)
	if _, err := io.ReadFull(c, encFixed); err != nil {
		return
	}
	fixed, err := cAEAD.Open(nil, cNonce[:], encFixed, nil)
	if err != nil || fixed[0] != 0x00 {
		return
	}
	incN(&cNonce)
	varLen := int(binary.BigEndian.Uint16(fixed[9:11]))
	encVar := make([]byte, varLen+16)
	if _, err := io.ReadFull(c, encVar); err != nil {
		return
	}
	varPlain, err := cAEAD.Open(nil, cNonce[:], encVar, nil)
	if err != nil {
		return
	}
	incN(&cNonce)

	vr := bytes.NewReader(varPlain)
	dst, _, err := common.ReadSOCKS5Addr(vr)
	if err != nil {
		return
	}
	var padLen uint16
	_ = binary.Read(vr, binary.BigEndian, &padLen)
	if padLen > 0 {
		_, _ = io.ReadFull(vr, make([]byte, int(padLen)))
	}
	initData, _ := io.ReadAll(vr)

	// Support BOTH regular TCP destination AND `sp.v2.udp-over-tcp.arpa:0` (sing-uot v2)!
	var up net.Conn
	if dst.Host == common.UoTV2MagicHost {
		pCli, pSrv := net.Pipe()
		up = pCli
		go func() {
			defer pSrv.Close()
			if _, _, err := common.ReadUoTV2Request(pSrv); err != nil {
				return
			}
			for {
				pay, addr, err := common.ReadUoTV2Packet(pSrv)
				if err != nil {
					return
				}
				_ = common.WriteUoTV2Packet(pSrv, append([]byte("SS2022-UOT:"), pay...), addr)
			}
		}()
	} else {
		var dErr error
		up, dErr = net.Dial("tcp", dst.String())
		if dErr != nil {
			return
		}
	}
	defer up.Close()
	if len(initData) > 0 {
		_, _ = up.Write(initData)
	}

	// Start client -> upstream decryptor immediately so streams whose initial header carried only
	// a protocol preamble (e.g. 8-byte sing-uot v2 Request) receive subsequent data chunks right away!
	go func() {
		for {
			var el [2 + 16]byte
			if _, err := io.ReadFull(c, el[:]); err != nil {
				return
			}
			lb, err := cAEAD.Open(nil, cNonce[:], el[:], nil)
			if err != nil {
				return
			}
			incN(&cNonce)
			cl := int(binary.BigEndian.Uint16(lb))
			ed := make([]byte, cl+16)
			if _, err := io.ReadFull(c, ed); err != nil {
				return
			}
			pt, err := cAEAD.Open(nil, cNonce[:], ed, nil)
			if err != nil {
				return
			}
			incN(&cNonce)
			_, _ = up.Write(pt)
		}
	}()

	var sSalt [16]byte
	_, _ = rand.Read(sSalt[:])
	sSub := make([]byte, 16)
	blake3.DeriveKey(sSub, "shadowsocks 2022 session subkey", append(append([]byte(nil), psk...), sSalt[:]...))
	sBlk, _ := aes.NewCipher(sSub)
	sAEAD, _ := cipher.NewGCM(sBlk)
	var sNonce [12]byte

	buf := make([]byte, 16384)
	n, err := up.Read(buf)
	if n <= 0 && err != nil {
		return
	}
	firstChunk := buf[:n]

	sFixed := make([]byte, 1+8+16+2)
	sFixed[0] = 0x01
	binary.BigEndian.PutUint64(sFixed[1:9], uint64(time.Now().Unix()))
	copy(sFixed[9:25], cSalt[:])
	binary.BigEndian.PutUint16(sFixed[25:27], uint16(len(firstChunk)))

	out := bytes.NewBuffer(sSalt[:])
	out.Write(sAEAD.Seal(nil, sNonce[:], sFixed, nil))
	incN(&sNonce)
	if len(firstChunk) > 0 {
		out.Write(sAEAD.Seal(nil, sNonce[:], firstChunk, nil))
		incN(&sNonce)
	}
	_, _ = c.Write(out.Bytes())

	for {
		rn, err := up.Read(buf)
		if rn > 0 {
			var lb [2]byte
			binary.BigEndian.PutUint16(lb[:], uint16(rn))
			_, _ = c.Write(sAEAD.Seal(nil, sNonce[:], lb[:], nil))
			incN(&sNonce)
			_, _ = c.Write(sAEAD.Seal(nil, sNonce[:], buf[:rn], nil))
			incN(&sNonce)
		}
		if err != nil {
			return
		}
	}
}

func serveSS2022WithUoTConn(c net.Conn, psk []byte) {
	defer c.Close()
	var cSalt [16]byte
	if _, err := io.ReadFull(c, cSalt[:]); err != nil {
		return
	}
	serveSS2022ConnWithPreReadSalt(c, psk, cSalt)
}

func serveShadowTLSv1Conn(cli net.Conn, donorAddr, dataBackendAddr string) {
	defer cli.Close()
	donor, err := net.Dial("tcp", donorAddr)
	if err != nil {
		return
	}
	defer donor.Close()

	// Relay TLS 1.2 handshake records until both client and server send ChangeCipherSpec (0x14) + encrypted Finished (0x16)!
	cliDone := make(chan error, 1)
	srvDone := make(chan error, 1)
	relayTLS12Handshake := func(dst, src net.Conn, done chan<- error) {
		sawCCS := false
		for {
			var hdr [5]byte
			if _, err := io.ReadFull(src, hdr[:]); err != nil {
				done <- err
				return
			}
			l := int(binary.BigEndian.Uint16(hdr[3:5]))
			rec := make([]byte, 5+l)
			copy(rec[:5], hdr[:])
			if _, err := io.ReadFull(src, rec[5:]); err != nil {
				done <- err
				return
			}
			if _, err := dst.Write(rec); err != nil {
				done <- err
				return
			}
			if hdr[0] == 0x14 {
				sawCCS = true
			} else if sawCCS && hdr[0] == 0x16 {
				done <- nil
				return
			}
		}
	}
	go relayTLS12Handshake(donor, cli, cliDone)
	go relayTLS12Handshake(cli, donor, srvDone)
	if err := <-cliDone; err != nil {
		return
	}
	if err := <-srvDone; err != nil {
		return
	}
	_ = donor.Close()

	backend, err := net.Dial("tcp", dataBackendAddr)
	if err != nil {
		return
	}
	defer backend.Close()
	go func() { _, _ = io.Copy(backend, cli) }()
	_, _ = io.Copy(cli, backend)
}

func serveShadowTLSv2Conn(cli net.Conn, pass []byte, donorAddr, dataBackendAddr string) {
	defer cli.Close()
	donor, err := net.Dial("tcp", donorAddr)
	if err != nil {
		return
	}
	defer donor.Close()

	mac := hmac.New(sha1.New, pass)
	var macMu sync.Mutex

	// Copy server->client TLS records while hashing EVERY server-sent byte into HMAC-SHA1!
	stopDonor := make(chan struct{})
	go func() {
		buf := make([]byte, 16384)
		for {
			select {
			case <-stopDonor:
				return
			default:
			}
			_ = donor.SetReadDeadline(time.Now().Add(80 * time.Millisecond))
			n, err := donor.Read(buf)
			if n > 0 {
				macMu.Lock()
				mac.Write(buf[:n])
				macMu.Unlock()
				_, _ = cli.Write(buf[:n])
			}
			if err != nil {
				if ne, ok := err.(net.Error); ok && ne.Timeout() {
					continue
				}
				return
			}
		}
	}()

	var backend net.Conn
	for {
		var hdr [5]byte
		if _, err := io.ReadFull(cli, hdr[:]); err != nil {
			close(stopDonor)
			return
		}
		l := int(binary.BigEndian.Uint16(hdr[3:5]))
		body := make([]byte, l)
		if _, err := io.ReadFull(cli, body); err != nil {
			close(stopDonor)
			return
		}
		if hdr[0] == 0x17 && l >= 8 {
			macMu.Lock()
			// Clone digest check via sum on current server-bytes HMAC
			expect := mac.Sum(nil)[:8]
			macMu.Unlock()
			if hmac.Equal(body[:8], expect) {
				close(stopDonor)
				_ = donor.Close()
				var dErr error
				backend, dErr = net.Dial("tcp", dataBackendAddr)
				if dErr != nil {
					return
				}
				defer backend.Close()
				if len(body) > 8 {
					_, _ = backend.Write(body[8:])
				}
				break
			}
		}
		// Forward handshake records to donor (WITHOUT hashing client->server bytes in v2!)
		rec := append(hdr[:], body...)
		_, _ = donor.Write(rec)
	}

	// Relay bidirectional ShadowTLS v2 ApplicationData frames
	go func() {
		for {
			var hdr [5]byte
			if _, err := io.ReadFull(cli, hdr[:]); err != nil || hdr[0] != 0x17 {
				_ = backend.Close()
				return
			}
			l := int(binary.BigEndian.Uint16(hdr[3:5]))
			b := make([]byte, l)
			if _, err := io.ReadFull(cli, b); err != nil {
				_ = backend.Close()
				return
			}
			_, _ = backend.Write(b)
		}
	}()
	buf := make([]byte, 8192)
	for {
		n, err := backend.Read(buf)
		if n > 0 {
			rec := make([]byte, 5+n)
			rec[0] = 0x17
			rec[1] = 0x03
			rec[2] = 0x03
			binary.BigEndian.PutUint16(rec[3:5], uint16(n))
			copy(rec[5:], buf[:n])
			if _, wErr := cli.Write(rec); wErr != nil {
				return
			}
		}
		if err != nil {
			return
		}
	}
}

func readTUICAddrForTest(r io.Reader) (common.TargetAddr, error) {
	var atyp [1]byte
	if _, err := io.ReadFull(r, atyp[:]); err != nil {
		return common.TargetAddr{}, err
	}
	switch atyp[0] {
	case 0x00:
		var lb [1]byte
		if _, err := io.ReadFull(r, lb[:]); err != nil {
			return common.TargetAddr{}, err
		}
		b := make([]byte, int(lb[0])+2)
		if _, err := io.ReadFull(r, b); err != nil {
			return common.TargetAddr{}, err
		}
		return common.TargetAddr{Host: string(b[:lb[0]]), Port: binary.BigEndian.Uint16(b[lb[0]:])}, nil
	case 0x01:
		var b [6]byte
		if _, err := io.ReadFull(r, b[:]); err != nil {
			return common.TargetAddr{}, err
		}
		ip := net.IP(append([]byte(nil), b[:4]...))
		return common.TargetAddr{Host: ip.String(), IP: ip, Port: binary.BigEndian.Uint16(b[4:6])}, nil
	case 0x02:
		var b [18]byte
		if _, err := io.ReadFull(r, b[:]); err != nil {
			return common.TargetAddr{}, err
		}
		ip := net.IP(append([]byte(nil), b[:16]...))
		return common.TargetAddr{Host: ip.String(), IP: ip, Port: binary.BigEndian.Uint16(b[16:18])}, nil
	default:
		return common.TargetAddr{}, fmt.Errorf("bad tuic atyp %d", atyp[0])
	}
}

func writeTUICAddrForTest(w *bytes.Buffer, a common.TargetAddr) {
	if ip4 := a.IP.To4(); ip4 != nil {
		w.WriteByte(0x01)
		w.Write(ip4)
		_ = binary.Write(w, binary.BigEndian, a.Port)
		return
	}
	w.WriteByte(0x00)
	w.WriteByte(byte(len(a.Host)))
	w.WriteString(a.Host)
	_ = binary.Write(w, binary.BigEndian, a.Port)
}

func runTestOpenVPNTLSCryptV2RenegTCPServer(
	t *testing.T,
	ln net.Listener,
	staticKey []byte,
	expectWKc []byte,
	caPEM string,
	srvTLSCert tls.Certificate,
	triggerRenegCh <-chan struct{},
	renegDoneCh chan<- struct{},
	sawHardResetV3 chan<- bool,
) {
	conn, err := ln.Accept()
	if err != nil {
		return
	}
	defer conn.Close()

	swappedKey := make([]byte, 256)
	copy(swappedKey[0:128], staticKey[128:256])
	copy(swappedKey[128:256], staticKey[0:128])
	srvWrap, err := openvpn.NewControlWrapper("tls-crypt", -1, swappedKey, "SHA256", nil)
	if err != nil {
		return
	}

	var srvSID [8]byte
	_, _ = rand.Read(srvSID[:])
	var cliSID [8]byte
	var writeMu sync.Mutex

	writeTCPFrame := func(pkt []byte) {
		writeMu.Lock()
		defer writeMu.Unlock()
		f := make([]byte, 2+len(pkt))
		binary.BigEndian.PutUint16(f[0:2], uint16(len(pkt)))
		copy(f[2:], pkt)
		_, _ = conn.Write(f)
	}

	type srvKeySlot struct {
		nextSendMID uint32
		expectMID   uint32
		tlsInR      *io.PipeReader
		tlsInW      *io.PipeWriter
		tlsOutR     *io.PipeReader
		tlsOutW     *io.PipeWriter
		dataCrypto  *openvpn.DataChannelCrypto
	}
	var slotMu sync.Mutex
	var slots [8]*srvKeySlot

	initSlot := func(kid uint8) *srvKeySlot {
		inR, inW := io.Pipe()
		outR, outW := io.Pipe()
		s := &srvKeySlot{tlsInR: inR, tlsInW: inW, tlsOutR: outR, tlsOutW: outW}
		slots[kid] = s
		return s
	}

	sendCtrl := func(kid uint8, op byte, ackID *uint32, payload []byte) {
		slotMu.Lock()
		s := slots[kid]
		var inner bytes.Buffer
		if ackID != nil {
			inner.WriteByte(1)
			_ = binary.Write(&inner, binary.BigEndian, *ackID)
			inner.Write(cliSID[:])
		} else {
			inner.WriteByte(0)
		}
		if op != 5 {
			_ = binary.Write(&inner, binary.BigEndian, s.nextSendMID)
			s.nextSendMID++
			inner.Write(payload)
		}
		slotMu.Unlock()
		pkt, err := srvWrap.WrapControlPacket((op<<3)|(kid&0x07), srvSID, inner.Bytes(), uint32(time.Now().Unix()), false)
		if err == nil {
			writeTCPFrame(pkt)
		}
	}

	startSlotTLS := func(kid uint8, isInitial bool) {
		slotMu.Lock()
		s := slots[kid]
		slotMu.Unlock()

		go func() {
			buf := make([]byte, 900)
			for {
				n, err := s.tlsOutR.Read(buf)
				if err != nil {
					return
				}
				sendCtrl(kid, 4, nil, buf[:n])
			}
		}()

		go func() {
			caPool := x509.NewCertPool()
			caPool.AppendCertsFromPEM([]byte(caPEM))
			tlsSrv := tls.Server(&pipeConn{r: s.tlsInR, w: s.tlsOutW}, &tls.Config{
				Certificates: []tls.Certificate{srvTLSCert},
				ClientAuth:   tls.RequireAndVerifyClientCert,
				ClientCAs:    caPool,
			})
			if err := tlsSrv.Handshake(); err != nil {
				return
			}
			var hdr [5]byte
			if _, err := io.ReadFull(tlsSrv, hdr[:]); err != nil {
				return
			}
			var preMaster [48]byte
			var cR1, cR2 [32]byte
			_, _ = io.ReadFull(tlsSrv, preMaster[:])
			_, _ = io.ReadFull(tlsSrv, cR1[:])
			_, _ = io.ReadFull(tlsSrv, cR2[:])
			for i := 0; i < 4; i++ {
				var sl uint16
				if err := binary.Read(tlsSrv, binary.BigEndian, &sl); err != nil {
					return
				}
				if sl > 0 {
					_, _ = io.ReadFull(tlsSrv, make([]byte, int(sl)))
				}
			}

			var sR1, sR2 [32]byte
			_, _ = rand.Read(sR1[:])
			_, _ = rand.Read(sR2[:])
			var resp bytes.Buffer
			resp.Write([]byte{0, 0, 0, 0, 0x02})
			resp.Write(sR1[:])
			resp.Write(sR2[:])
			srvOpt := "V4,dev-type tun,link-mtu 1542,tun-mtu 1400,proto TCPv4_SERVER,cipher CHACHA20-POLY1305,auth SHA256,keysize 256,key-method 2,tls-server\x00"
			_ = binary.Write(&resp, binary.BigEndian, uint16(len(srvOpt)))
			resp.WriteString(srvOpt)
			_, _ = tlsSrv.Write(resp.Bytes())

			// Export RFC 5705 `EXPORTER-OpenVPN-datakeys` (`key-derivation tls-ekm`)!
			st := tlsSrv.ConnectionState()
			ekm256, err := st.ExportKeyingMaterial("EXPORTER-OpenVPN-datakeys", nil, 256)
			if err != nil {
				return
			}
			srvKey2 := make([]byte, 256)
			copy(srvKey2[0:128], ekm256[128:256])
			copy(srvKey2[128:256], ekm256[0:128])
			dc, err := openvpn.NewDataChannelCrypto("CHACHA20-POLY1305", "SHA256", srvKey2, true, 55, kid, true, "v2")
			if err != nil {
				return
			}

			if isInitial {
				prBuf := make([]byte, 256)
				_, _ = tlsSrv.Read(prBuf)
				slotMu.Lock()
				s.dataCrypto = dc
				slotMu.Unlock()
				pushMsg := "\x00\x00\x00\x00PUSH_REPLY,topology subnet,route-gateway 10.8.0.1,ifconfig 10.8.0.9 255.255.255.0,ifconfig-ipv6 fd00:beef::2/64 fd00:beef::1,route 10.99.0.0 255.255.0.0,compress stub-v2,peer-id 55,cipher CHACHA20-POLY1305,key-derivation tls-ekm\x00"
				_, _ = tlsSrv.Write([]byte(pushMsg))
			} else {
				slotMu.Lock()
				s.dataCrypto = dc
				slotMu.Unlock()
				close(renegDoneCh)
			}
		}()
	}

	initSlot(0)
	startSlotTLS(0, true)

	// Wait for test trigger to send `P_CONTROL_SOFT_RESET_V1` (opcode 3) on `key_id = 1`
	go func() {
		<-triggerRenegCh
		slotMu.Lock()
		initSlot(1)
		slotMu.Unlock()
		startSlotTLS(1, false)
		sendCtrl(1, 3, nil, nil) // P_CONTROL_SOFT_RESET_V1 (mid=0) on key_id=1
	}()

	for {
		var lenBuf [2]byte
		if _, err := io.ReadFull(conn, lenBuf[:]); err != nil {
			return
		}
		pkt := make([]byte, int(binary.BigEndian.Uint16(lenBuf[:])))
		if _, err := io.ReadFull(conn, pkt); err != nil {
			return
		}
		op := pkt[0] >> 3
		kid := pkt[0] & 0x07

		if op == 9 || op == 6 {
			slotMu.Lock()
			s := slots[kid]
			var dc *openvpn.DataChannelCrypto
			if s != nil {
				dc = s.dataCrypto
			}
			slotMu.Unlock()
			if dc != nil {
				if ipPkt, err := dc.DecryptDataPacket(pkt); err == nil {
					if echoWire, err := dc.EncryptDataPacket(ipPkt); err == nil {
						writeTCPFrame(echoWire)
					}
				}
			}
			continue
		}

		// Check for P_CONTROL_HARD_RESET_CLIENT_V3 (opcode 10) carrying trailing WKc!
		unwrapIn := pkt
		if op == 10 && len(pkt) > len(expectWKc) && bytes.Equal(pkt[len(pkt)-len(expectWKc):], expectWKc) {
			unwrapIn = pkt[:len(pkt)-len(expectWKc)]
			select {
			case sawHardResetV3 <- true:
			default:
			}
		}

		opKey, sid, inner, err := srvWrap.UnwrapControlPacket(unwrapIn)
		if err != nil {
			continue
		}
		cliSID = sid
		ctrlOp := opKey >> 3
		r := bytes.NewReader(inner)
		ac, _ := r.ReadByte()
		if ac > 0 {
			_, _ = io.ReadFull(r, make([]byte, int(ac)*4+8))
		}
		if ctrlOp == 5 || r.Len() < 4 {
			continue
		}
		var mid uint32
		_ = binary.Read(r, binary.BigEndian, &mid)
		body, _ := io.ReadAll(r)

		if ctrlOp == 10 || ctrlOp == 7 { // HARD_RESET_CLIENT_V3 or V2
			slotMu.Lock()
			slots[kid].expectMID = 1
			slotMu.Unlock()
			sendCtrl(kid, 8, &mid, nil) // HARD_RESET_SERVER_V2
			continue
		}
		if ctrlOp == 3 { // Client P_CONTROL_SOFT_RESET_V1 (mid=0) on key_id=1
			slotMu.Lock()
			slots[kid].expectMID = 1
			slotMu.Unlock()
			sendCtrl(kid, 5, &mid, nil)
			continue
		}
		sendCtrl(kid, 5, &mid, nil)
		slotMu.Lock()
		s := slots[kid]
		var deliver bool
		if s != nil && mid == s.expectMID {
			s.expectMID++
			deliver = len(body) > 0
		}
		slotMu.Unlock()
		if deliver {
			_, _ = s.tlsInW.Write(body)
		}
	}
}
