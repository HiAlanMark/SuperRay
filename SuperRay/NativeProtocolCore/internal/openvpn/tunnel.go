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

type DynamicTunnelSettings struct {
	RemoteHost  string   `json:"remoteHost"`
	IPv4Address string   `json:"ipv4Address"`
	IPv4Mask    string   `json:"ipv4Mask"`
	Gateway     string   `json:"gateway"`
	DNSServers  []string `json:"dnsServers"`
	MTU         int      `json:"mtu"`
}

type TunnelCallbacks struct {
	OnNetworkSettings func(DynamicTunnelSettings)
	OnDisconnect      func(reason string)
}

type ActiveTunnel struct {
	profile   *CompiledProfile
	tunFD     int
	callbacks TunnelCallbacks

	ctx        context.Context
	cancel     context.CancelFunc
	rxBytes    atomic.Int64
	txBytes    atomic.Int64

	netConn    net.Conn
	isTCP      bool
	netWriteMu sync.Mutex

	ctrlWrap   *ControlWrapper
	clientSID  [8]byte
	serverSID  [8]byte
	hasPeerSID atomic.Bool

	ctrlMu      sync.Mutex
	nextSendMID uint32
	unacked     map[uint32]unackedFrame
	nextExpect  uint32
	earlyCtrl   map[uint32][]byte
	pendingACKs []uint32

	tlsReadPipeR  *io.PipeReader
	tlsReadPipeW  *io.PipeWriter

	dataCryptoPtr atomic.Pointer[DataChannelCrypto]
	closeOnce     sync.Once
}

type unackedFrame struct {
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
	pr, pw := io.Pipe()
	t := &ActiveTunnel{
		profile:      &prof,
		tunFD:        tunFD,
		callbacks:    cb,
		ctx:          ctx,
		cancel:       cancel,
		ctrlWrap:     cw,
		unacked:      make(map[uint32]unackedFrame),
		earlyCtrl:    make(map[uint32][]byte),
		tlsReadPipeR: pr,
		tlsReadPipeW: pw,
	}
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
		_ = t.tlsReadPipeW.Close()
		_ = t.tlsReadPipeR.Close()
		if t.netConn != nil {
			_ = t.netConn.Close()
		}
	})
}

func (t *ActiveTunnel) connectAndNegotiate() error {
	ep := t.profile.Remotes[0]
	t.isTCP = strings.EqualFold(ep.Proto, "TCP")
	network := "udp"
	if t.isTCP {
		network = "tcp"
	}

	dialCtx, dialCancel := context.WithTimeout(t.ctx, 12*time.Second)
	defer dialCancel()
	var d net.Dialer
	conn, err := d.DialContext(dialCtx, network, net.JoinHostPort(ep.Host, strconv.Itoa(ep.Port)))
	if err != nil {
		return fmt.Errorf("connect %s %s:%d failed: %w", strings.ToUpper(network), ep.Host, ep.Port, err)
	}
	t.netConn = conn

	// Start packet demux & reliable control retransmit goroutines
	peerReadyCh := make(chan struct{})
	var peerReadyOnce sync.Once
	go t.socketReadLoop(func() {
		peerReadyOnce.Do(func() { close(peerReadyCh) })
	})
	go t.retransmitLoop()

	// Step 1: Send P_CONTROL_HARD_RESET_CLIENT_V2 (or V3 for tls-crypt-v2) as message_id = 0
	resetOp := byte(opControlHardResetClientV2)
	if t.profile.TLSWrapMode == "tls-crypt-v2" {
		resetOp = opControlHardResetClientV3
	}
	if err := t.queueReliableControl(resetOp, nil); err != nil {
		return err
	}

	select {
	case <-peerReadyCh:
	case <-time.After(10 * time.Second):
		return fmt.Errorf("OpenVPN handshake timed out waiting for server %s:%d (%s)", ep.Host, ep.Port, ep.Proto)
	case <-t.ctx.Done():
		return t.ctx.Err()
	}

	// Step 2: Run X.509 TLS handshake over our reliable P_CONTROL_V1 stream!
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
		kp, err := tls.X509KeyPair([]byte(t.profile.ClientCertPEM), []byte(t.profile.ClientKeyPEM))
		if err != nil {
			return err
		}
		tlsCfg.Certificates = []tls.Certificate{kp}
	}

	ctrlStream := &controlTLSStream{tunnel: t}
	tlsConn := tls.Client(ctrlStream, tlsCfg)
	hsCtx, hsCancel := context.WithTimeout(t.ctx, 12*time.Second)
	defer hsCancel()
	if err := tlsConn.HandshakeContext(hsCtx); err != nil {
		return fmt.Errorf("OpenVPN TLS control handshake failed: %w", err)
	}

	// Step 3: Exchange OpenVPN Key-Method-2 credentials & options over tlsConn
	var preMaster [48]byte
	var cRand1, cRand2 [32]byte
	_, _ = rand.Read(preMaster[:])
	_, _ = rand.Read(cRand1[:])
	_, _ = rand.Read(cRand2[:])

	optStr := fmt.Sprintf("V4,dev-type tun,link-mtu 1542,tun-mtu %d,proto %sv4,cipher %s,auth %s,keysize 256,key-method 2,tls-client",
		t.profile.MTU, strings.ToUpper(ep.Proto), t.profile.Cipher, t.profile.AuthDigest)
	peerInfo := "IV_VER=2.6.12\nIV_PLAT=mac\nIV_PROTO=6\nIV_NCP=2\nIV_CIPHERS=AES-256-GCM:AES-128-GCM:CHACHA20-POLY1305:AES-256-CBC:AES-128-CBC\n"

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
		return fmt.Errorf("failed writing Key-Method-2 request: %w", err)
	}

	// Read Server Key-Method-2 packet: [0,0,0,0, 0x02] + sRand1(32B) + sRand2(32B) + optionsStr + optional peerInfo
	var srvHdr [5]byte
	if _, err := io.ReadFull(tlsConn, srvHdr[:]); err != nil {
		return fmt.Errorf("failed reading server Key-Method-2 response: %w", err)
	}
	if srvHdr[4] != 0x02 {
		return fmt.Errorf("unexpected OpenVPN server key method %d", srvHdr[4])
	}
	var sRand1, sRand2 [32]byte
	if _, err := io.ReadFull(tlsConn, sRand1[:]); err != nil {
		return err
	}
	if _, err := io.ReadFull(tlsConn, sRand2[:]); err != nil {
		return err
	}
	_, err = readOpenVPNString(tlsConn) // server options string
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
	var key256 []byte
	if parsedPush.useTLSEKM {
		st := tlsConn.ConnectionState()
		key256, err = st.ExportKeyingMaterial("EXPORTER-OpenVPN-datakeys", nil, 256)
		if err != nil {
			return fmt.Errorf("OpenVPN EKM key derivation failed: %w", err)
		}
	} else {
		t.ctrlMu.Lock()
		sSID := t.serverSID
		t.ctrlMu.Unlock()
		key256 = DeriveKeyMethod2DataKeys(preMaster[:], cRand1[:], sRand1[:], cRand2[:], sRand2[:], t.clientSID[:], sSID[:])
	}

	dc, err := NewDataChannelCrypto(
		parsedPush.cipher,
		t.profile.AuthDigest,
		key256,
		parsedPush.hasPeerID,
		parsedPush.peerID,
		0,
		parsedPush.compFraming,
	)
	if err != nil {
		return err
	}
	t.dataCryptoPtr.Store(dc)

	if t.callbacks.OnNetworkSettings != nil {
		t.callbacks.OnNetworkSettings(DynamicTunnelSettings{
			RemoteHost:  ep.Host,
			IPv4Address: parsedPush.ifconfigLocal,
			IPv4Mask:    parsedPush.ifconfigMask,
			Gateway:     parsedPush.gateway,
			DNSServers:  parsedPush.dnsServers,
			MTU:         parsedPush.mtu,
		})
	}

	// Start utun <-> encrypted data channel pump & keepalive ping
	if t.tunFD >= 0 {
		go t.tunReadPump()
	}
	go t.dataPingLoop(parsedPush.pingSeconds)
	go t.controlMonitorLoop(tlsConn)

	return nil
}

type pushConfig struct {
	cipher        string
	hasPeerID     bool
	peerID        uint32
	useTLSEKM     bool
	compFraming   bool
	ifconfigLocal string
	ifconfigMask  string
	gateway       string
	dnsServers    []string
	mtu           int
	pingSeconds   int
}

func parsePushReply(reply string, prof *CompiledProfile) pushConfig {
	pc := pushConfig{
		cipher:        prof.Cipher,
		compFraming:   prof.CompFraming,
		ifconfigLocal: "10.8.0.2",
		ifconfigMask:  "255.255.255.0",
		dnsServers:    []string{"1.1.1.1", "8.8.8.8"},
		mtu:           prof.MTU,
		pingSeconds:   10,
	}
	var gotDNS []string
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
		case "route-gateway":
			if len(toks) >= 2 && toks[1] != "dhcp" {
				pc.gateway = toks[1]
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
		case "comp-lzo", "compress":
			if len(toks) == 1 || !strings.EqualFold(toks[1], "no") {
				pc.compFraming = true
			}
		case "ping":
			if len(toks) >= 2 {
				if n, err := strconv.Atoi(toks[1]); err == nil && n > 0 {
					pc.pingSeconds = n
				}
			}
		}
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

func (t *ActiveTunnel) controlMonitorLoop(tlsConn net.Conn) {
	buf := make([]byte, 2048)
	for {
		_, err := tlsConn.Read(buf)
		if err != nil {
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

func (t *ActiveTunnel) dataPingLoop(intervalSec int) {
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
			dc := t.dataCryptoPtr.Load()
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
		dc := t.dataCryptoPtr.Load()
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

func (t *ActiveTunnel) queueReliableControl(opcode byte, payload []byte) error {
	const maxCtrlChunk = 1000
	if len(payload) == 0 {
		t.ctrlMu.Lock()
		mid := t.nextSendMID
		t.nextSendMID++
		fr := unackedFrame{mid: mid, op: opcode, payload: nil, sentAt: time.Now()}
		t.unacked[mid] = fr
		pkt, err := t.encodeControlPacketLocked(fr)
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
		mid := t.nextSendMID
		t.nextSendMID++
		fr := unackedFrame{mid: mid, op: opcode, payload: cp, sentAt: time.Now()}
		t.unacked[mid] = fr
		pkt, err := t.encodeControlPacketLocked(fr)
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

func (t *ActiveTunnel) encodeControlPacketLocked(fr unackedFrame) ([]byte, error) {
	// Inner layout: [ack_len(1B)] + ([ack_id(4B)]... + [peer_sid(8B)]) + [msg_pkt_id(4B)] + [payload...]
	acks := t.pendingACKs
	if len(acks) > 4 {
		acks = acks[:4]
		t.pendingACKs = t.pendingACKs[4:]
	} else {
		t.pendingACKs = nil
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

	opKey := (fr.op << 3) | 0x00
	isResetV3 := fr.op == opControlHardResetClientV3
	return t.ctrlWrap.WrapControlPacket(opKey, t.clientSID, inner.Bytes(), uint32(time.Now().Unix()), isResetV3)
}

func (t *ActiveTunnel) sendStandaloneACK() {
	t.ctrlMu.Lock()
	if len(t.pendingACKs) == 0 || !t.hasPeerSID.Load() {
		t.ctrlMu.Unlock()
		return
	}
	acks := t.pendingACKs
	if len(acks) > 8 {
		acks = acks[:8]
		t.pendingACKs = t.pendingACKs[8:]
	} else {
		t.pendingACKs = nil
	}
	var inner bytes.Buffer
	inner.WriteByte(byte(len(acks)))
	for _, a := range acks {
		_ = binary.Write(&inner, binary.BigEndian, a)
	}
	inner.Write(t.serverSID[:])
	opKey := byte(opAckV1 << 3)
	pkt, err := t.ctrlWrap.WrapControlPacket(opKey, t.clientSID, inner.Bytes(), uint32(time.Now().Unix()), false)
	t.ctrlMu.Unlock()
	if err == nil {
		_ = t.writeRawSocketPacket(pkt)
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
			var resend [][]byte
			now := time.Now()
			t.ctrlMu.Lock()
			for mid, fr := range t.unacked {
				if now.Sub(fr.sentAt) >= 900*time.Millisecond {
					fr.sentAt = now
					t.unacked[mid] = fr
					if pkt, err := t.encodeControlPacketLocked(fr); err == nil {
						resend = append(resend, pkt)
					}
				}
			}
			t.ctrlMu.Unlock()
			for _, p := range resend {
				_ = t.writeRawSocketPacket(p)
			}
		}
	}
}

func (t *ActiveTunnel) socketReadLoop(onPeerReady func()) {
	buf := make([]byte, 65536)
	for {
		var pkt []byte
		if t.isTCP {
			var lenBuf [2]byte
			if _, err := io.ReadFull(t.netConn, lenBuf[:]); err != nil {
				return
			}
			l := int(binary.BigEndian.Uint16(lenBuf[:]))
			pkt = make([]byte, l)
			if _, err := io.ReadFull(t.netConn, pkt); err != nil {
				return
			}
		} else {
			n, err := t.netConn.Read(buf)
			if err != nil {
				return
			}
			pkt = append([]byte(nil), buf[:n]...)
		}

		if len(pkt) == 0 {
			continue
		}
		opcode := pkt[0] >> 3
		if opcode == opDataV1 || opcode == opDataV2 {
			dc := t.dataCryptoPtr.Load()
			if dc != nil {
				if ipPkt, err := dc.DecryptDataPacket(pkt); err == nil {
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
		ctrlOp := opKey >> 3
		r := bytes.NewReader(inner)
		ackCount, _ := r.ReadByte()

		t.ctrlMu.Lock()
		if !t.hasPeerSID.Load() {
			t.serverSID = peerSID
			t.hasPeerSID.Store(true)
		}
		if ackCount > 0 {
			for i := 0; i < int(ackCount); i++ {
				var ackedID uint32
				if err := binary.Read(r, binary.BigEndian, &ackedID); err == nil {
					delete(t.unacked, ackedID)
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

			t.pendingACKs = append(t.pendingACKs, msgID)
			needStandaloneACK = true

			if msgID == t.nextExpect {
				if len(payload) > 0 {
					deliverChunks = append(deliverChunks, payload)
				}
				t.nextExpect++
				for {
					nextP, exists := t.earlyCtrl[t.nextExpect]
					if !exists {
						break
					}
					delete(t.earlyCtrl, t.nextExpect)
					if len(nextP) > 0 {
						deliverChunks = append(deliverChunks, nextP)
					}
					t.nextExpect++
				}
			} else if msgID > t.nextExpect && msgID-t.nextExpect < 64 {
				t.earlyCtrl[msgID] = payload
			}
		}
		ready := t.hasPeerSID.Load() && (ctrlOp == opControlHardResetServerV2 || t.nextExpect > 0)
		t.ctrlMu.Unlock()

		if needStandaloneACK {
			t.sendStandaloneACK()
		}
		if ready {
			onPeerReady()
		}
		for _, ch := range deliverChunks {
			_, _ = t.tlsReadPipeW.Write(ch)
		}
	}
}

type controlTLSStream struct {
	tunnel *ActiveTunnel
}

func (c *controlTLSStream) Read(p []byte) (int, error) {
	return c.tunnel.tlsReadPipeR.Read(p)
}

func (c *controlTLSStream) Write(p []byte) (int, error) {
	if err := c.tunnel.queueReliableControl(opControlV1, p); err != nil {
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
