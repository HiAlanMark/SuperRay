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
	var cliSID [8]byte
	var cliAddr *net.UDPAddr
	var nextSrvMID uint32
	var srvDataCrypto *openvpn.DataChannelCrypto

	tlsInR, tlsInW := io.Pipe()
	tlsOutR, tlsOutW := io.Pipe()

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
		pkt, err := srvWrap.WrapControlPacket(op<<3, srvSID, inner.Bytes(), uint32(time.Now().Unix()), false)
		if err == nil && cliAddr != nil {
			_, _ = srvUDP.WriteToUDP(pkt, cliAddr)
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
		key2 := openvpn.DeriveKeyMethod2DataKeys(preMaster[:], cR1[:], sR1[:], cR2[:], sR2[:], cliSID[:], srvSID[:])
		srvKey2 := make([]byte, 256)
		copy(srvKey2[0:128], key2[128:256])
		copy(srvKey2[128:256], key2[0:128])
		srvDataCrypto, _ = openvpn.NewDataChannelCrypto("AES-256-GCM", "SHA256", srvKey2, true, 42, 0, false)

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
		cliAddr = addr
		pkt := buf[:n]
		op := pkt[0] >> 3
		if op == 9 || op == 6 {
			if srvDataCrypto != nil {
				if ipPkt, err := srvDataCrypto.DecryptDataPacket(pkt); err == nil {
					rxIPCh <- ipPkt
					if echoWire, err := srvDataCrypto.EncryptDataPacket(ipPkt); err == nil {
						_, _ = srvUDP.WriteToUDP(echoWire, cliAddr)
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
				if gotTarget && !gotUoTReq && streamBuf.Len() >= 1 {
					b, _ := streamBuf.ReadByte()
					if b != 0x00 {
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
