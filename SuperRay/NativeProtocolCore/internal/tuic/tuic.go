package tuic

import (
	"bytes"
	"context"
	"crypto/tls"
	"encoding/binary"
	"errors"
	"fmt"
	"io"
	"net"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"github.com/google/uuid"
	"github.com/quic-go/quic-go"
	"superray/nativecore/internal/common"
)

const (
	tuicVersion = 0x05

	cmdAuthenticate = 0x00
	cmdConnect      = 0x01
	cmdPacket       = 0x02
	cmdDissociate   = 0x03
	cmdHeartbeat    = 0x04

	addrNone   = 0xff
	addrDomain = 0x00
	addrIPv4   = 0x01
	addrIPv6   = 0x02
)

type Config struct {
	Type              string            `json:"type"`
	Tag               string            `json:"tag"`
	Server            string            `json:"server"`
	ServerPort        int               `json:"server_port"`
	UUID              string            `json:"uuid"`
	Password          string            `json:"password"`
	CongestionControl string            `json:"congestion_control"`
	UDPRelayMode      string            `json:"udp_relay_mode"`
	UDPOverStream     bool              `json:"udp_over_stream"`
	ZeroRTTHandshake  bool              `json:"zero_rtt_handshake"`
	Heartbeat         string            `json:"heartbeat"`
	TLS               common.TLSOptions `json:"tls"`
}

type Outbound struct {
	cfg          Config
	rawUUID      [16]byte
	heartbeat    time.Duration
	sessionCache tls.ClientSessionCache
	mu           sync.Mutex
	sess         *tuicClientSession
	closed       bool
}

func New(cfg Config) (*Outbound, error) {
	cfg.Server = strings.TrimSpace(cfg.Server)
	if cfg.Server == "" {
		return nil, errors.New("tuic: server address is empty")
	}
	if cfg.ServerPort <= 0 || cfg.ServerPort > 65535 {
		cfg.ServerPort = 443
	}
	u, err := uuid.Parse(strings.TrimSpace(cfg.UUID))
	if err != nil {
		return nil, fmt.Errorf("tuic: invalid uuid %q: %w", cfg.UUID, err)
	}
	cc := strings.ToLower(strings.TrimSpace(cfg.CongestionControl))
	switch cc {
	case "", "bbr":
		cc = "bbr"
	case "cubic":
		cc = "cubic"
	case "new_reno", "newreno", "reno":
		cc = "new_reno"
	default:
		return nil, fmt.Errorf("tuic: unsupported congestion_control %q", cfg.CongestionControl)
	}
	cfg.CongestionControl = cc

	mode := strings.ToLower(strings.TrimSpace(cfg.UDPRelayMode))
	if mode == "uos" {
		cfg.UDPOverStream = true
		mode = "native"
	}
	if mode == "" {
		mode = "native"
	}
	if mode != "native" && mode != "quic" {
		return nil, fmt.Errorf("tuic: unsupported udp_relay_mode %q", cfg.UDPRelayMode)
	}
	cfg.UDPRelayMode = mode

	hb := 10 * time.Second
	if rawHB := strings.TrimSpace(cfg.Heartbeat); rawHB != "" {
		parsedHB, err := time.ParseDuration(rawHB)
		if err != nil || parsedHB <= 0 {
			return nil, fmt.Errorf("tuic: invalid heartbeat duration %q", cfg.Heartbeat)
		}
		hb = parsedHB
	}

	var cache tls.ClientSessionCache
	if cfg.ZeroRTTHandshake {
		cache = tls.NewLRUClientSessionCache(64)
	}

	return &Outbound{
		cfg:          cfg,
		rawUUID:      [16]byte(u),
		heartbeat:    hb,
		sessionCache: cache,
	}, nil
}

func (o *Outbound) Tag() string {
	return o.cfg.Tag
}

func encodeTUICAddr(a common.TargetAddr) ([]byte, error) {
	ip := a.IP
	if ip == nil && a.Host != "" {
		ip = net.ParseIP(a.Host)
	}
	if ip != nil {
		if ip4 := ip.To4(); ip4 != nil {
			b := make([]byte, 1+4+2)
			b[0] = addrIPv4
			copy(b[1:5], ip4)
			binary.BigEndian.PutUint16(b[5:7], a.Port)
			return b, nil
		}
		if ip6 := ip.To16(); ip6 != nil {
			b := make([]byte, 1+16+2)
			b[0] = addrIPv6
			copy(b[1:17], ip6)
			binary.BigEndian.PutUint16(b[17:19], a.Port)
			return b, nil
		}
	}
	if len(a.Host) == 0 || len(a.Host) > 255 {
		return nil, fmt.Errorf("tuic: invalid domain length %d", len(a.Host))
	}
	b := make([]byte, 1+1+len(a.Host)+2)
	b[0] = addrDomain
	b[1] = byte(len(a.Host))
	copy(b[2:2+len(a.Host)], a.Host)
	binary.BigEndian.PutUint16(b[2+len(a.Host):], a.Port)
	return b, nil
}

func decodeTUICAddr(r io.Reader) (common.TargetAddr, error) {
	var tb [1]byte
	if _, err := io.ReadFull(r, tb[:]); err != nil {
		return common.TargetAddr{}, err
	}
	switch tb[0] {
	case addrNone:
		return common.TargetAddr{}, nil
	case addrDomain:
		var lb [1]byte
		if _, err := io.ReadFull(r, lb[:]); err != nil {
			return common.TargetAddr{}, err
		}
		n := int(lb[0])
		buf := make([]byte, n+2)
		if _, err := io.ReadFull(r, buf); err != nil {
			return common.TargetAddr{}, err
		}
		h := string(buf[:n])
		return common.TargetAddr{Host: h, IP: net.ParseIP(h), Port: binary.BigEndian.Uint16(buf[n : n+2])}, nil
	case addrIPv4:
		var buf [6]byte
		if _, err := io.ReadFull(r, buf[:]); err != nil {
			return common.TargetAddr{}, err
		}
		ip := net.IP(append([]byte(nil), buf[0:4]...))
		return common.TargetAddr{Host: ip.String(), IP: ip, Port: binary.BigEndian.Uint16(buf[4:6])}, nil
	case addrIPv6:
		var buf [18]byte
		if _, err := io.ReadFull(r, buf[:]); err != nil {
			return common.TargetAddr{}, err
		}
		ip := net.IP(append([]byte(nil), buf[0:16]...))
		return common.TargetAddr{Host: ip.String(), IP: ip, Port: binary.BigEndian.Uint16(buf[16:18])}, nil
	default:
		return common.TargetAddr{}, fmt.Errorf("tuic: unknown address type 0x%02x", tb[0])
	}
}

type tuicClientSession struct {
	qconn         *quic.Conn
	udpMode       string
	heartbeat     time.Duration
	nextAssocID   atomic.Uint32
	nextPktID     atomic.Uint32
	assocMu       sync.RWMutex
	assocs        map[uint16]*tuicUDPSession
	reassembleMu  sync.Mutex
	fragments     map[uint32]*fragBucket // key: uint32(assocID)<<16 | uint32(pktID)
	closeOnce     sync.Once
	closedCh      chan struct{}
}

type fragBucket struct {
	total     uint8
	received  uint8
	srcAddr   common.TargetAddr
	pieces    [][]byte
	createdAt time.Time
}

func (o *Outbound) getOrDialSession(ctx context.Context) (*tuicClientSession, error) {
	o.mu.Lock()
	if o.closed {
		o.mu.Unlock()
		return nil, errors.New("tuic outbound closed")
	}
	cur := o.sess
	if cur != nil {
		select {
		case <-cur.qconn.Context().Done():
			o.sess = nil
			cur = nil
		case <-cur.closedCh:
			o.sess = nil
			cur = nil
		default:
		}
	}
	o.mu.Unlock()

	if cur != nil {
		return cur, nil
	}

	sni := strings.TrimSpace(o.cfg.TLS.ServerName)
	if sni == "" {
		sni = o.cfg.Server
	}
	alpn := o.cfg.TLS.ALPN
	if len(alpn) == 0 {
		alpn = []string{"h3"}
	}
	tlsCfg := &tls.Config{
		InsecureSkipVerify: o.cfg.TLS.Insecure || (o.cfg.TLS.DisableSNI && sni != ""),
		NextProtos:         alpn,
		MinVersion:         tls.VersionTLS13,
	}
	if !o.cfg.TLS.DisableSNI {
		tlsCfg.ServerName = sni
	} else if !o.cfg.TLS.Insecure && sni != "" {
		tlsCfg.VerifyPeerCertificate = common.BuildPeerCertVerifier(sni)
	}
	if o.cfg.ZeroRTTHandshake && o.sessionCache != nil {
		tlsCfg.ClientSessionCache = o.sessionCache
	}

	initStreamWin := uint64(2 * 1024 * 1024)
	maxStreamWin := uint64(8 * 1024 * 1024)
	initConnWin := uint64(4 * 1024 * 1024)
	maxConnWin := uint64(16 * 1024 * 1024)
	if o.cfg.CongestionControl == "bbr" {
		initStreamWin = 4 * 1024 * 1024
		maxStreamWin = 16 * 1024 * 1024
		initConnWin = 8 * 1024 * 1024
		maxConnWin = 32 * 1024 * 1024
	} else if o.cfg.CongestionControl == "new_reno" {
		initStreamWin = 1 * 1024 * 1024
		maxStreamWin = 4 * 1024 * 1024
		initConnWin = 2 * 1024 * 1024
		maxConnWin = 8 * 1024 * 1024
	}

	qCfg := &quic.Config{
		MaxIdleTimeout:                 max(45*time.Second, o.heartbeat*3),
		KeepAlivePeriod:                o.heartbeat,
		EnableDatagrams:                true,
		MaxIncomingStreams:             256,
		MaxIncomingUniStreams:          256,
		InitialStreamReceiveWindow:     initStreamWin,
		MaxStreamReceiveWindow:         maxStreamWin,
		InitialConnectionReceiveWindow: initConnWin,
		MaxConnectionReceiveWindow:     maxConnWin,
	}

	target := net.JoinHostPort(o.cfg.Server, strconv.Itoa(o.cfg.ServerPort))
	var qconn *quic.Conn
	var err error
	if o.cfg.ZeroRTTHandshake {
		earlyConn, eErr := quic.DialAddrEarly(ctx, target, tlsCfg, qCfg)
		if eErr != nil {
			return nil, eErr
		}
		qconn = earlyConn
	} else {
		qconn, err = quic.DialAddr(ctx, target, tlsCfg, qCfg)
		if err != nil {
			return nil, err
		}
	}

	cs := &tuicClientSession{
		qconn:     qconn,
		udpMode:   o.cfg.UDPRelayMode,
		heartbeat: o.heartbeat,
		assocs:    make(map[uint16]*tuicUDPSession),
		fragments: make(map[uint32]*fragBucket),
		closedCh:  make(chan struct{}),
	}

	// Per TUIC v5 §Authenticate: on 0-RTT early connections where 1-RTT handshake hasn't finished yet,
	// dispatch Authenticate asynchronously as soon as HandshakeComplete fires so 0-RTT Connect/Packet streams send immediately!
	isHandshakeDone := false
	select {
	case <-qconn.HandshakeComplete():
		isHandshakeDone = true
	default:
	}
	if o.cfg.ZeroRTTHandshake && !isHandshakeDone {
		rawU := o.rawUUID
		pw := o.cfg.Password
		go func() {
			authCtx, cancel := context.WithTimeout(qconn.Context(), 10*time.Second)
			defer cancel()
			if err := cs.sendAuthenticate(authCtx, rawU, pw); err != nil {
				cs.close()
			}
		}()
	} else {
		if err := cs.sendAuthenticate(ctx, o.rawUUID, o.cfg.Password); err != nil {
			_ = qconn.CloseWithError(0, "auth failed")
			return nil, err
		}
	}

	go cs.readDatagramLoop()
	go cs.readUniStreamLoop()
	go cs.heartbeatLoop()

	o.mu.Lock()
	if o.closed {
		o.mu.Unlock()
		cs.close()
		return nil, errors.New("tuic outbound closed")
	}
	if o.sess != nil {
		winner := o.sess
		o.mu.Unlock()
		cs.close()
		return winner, nil
	}
	o.sess = cs
	o.mu.Unlock()
	return cs, nil
}

func (cs *tuicClientSession) sendAuthenticate(ctx context.Context, rawUUID [16]byte, password string) error {
	// Wait until handshake completes if using 0-RTT early connection before calling ExportKeyingMaterial
	select {
	case <-cs.qconn.HandshakeComplete():
	case <-cs.qconn.Context().Done():
		return cs.qconn.Context().Err()
	case <-ctx.Done():
		return ctx.Err()
	}

	tlsState := cs.qconn.ConnectionState().TLS
	// TUIC v5 specification: label = 16 raw UUID bytes, context = raw password bytes, length = 32
	token, err := tlsState.ExportKeyingMaterial(string(rawUUID[:]), []byte(password), 32)
	if err != nil {
		return fmt.Errorf("tuic export keying material: %w", err)
	}

	uni, err := cs.qconn.OpenUniStreamSync(ctx)
	if err != nil {
		return err
	}
	var frame [2 + 16 + 32]byte
	frame[0] = tuicVersion
	frame[1] = cmdAuthenticate
	copy(frame[2:18], rawUUID[:])
	copy(frame[18:50], token)

	if _, err := uni.Write(frame[:]); err != nil {
		_ = uni.Close()
		return err
	}
	return uni.Close()
}

func (cs *tuicClientSession) heartbeatLoop() {
	iv := cs.heartbeat
	if iv <= 0 {
		iv = 10 * time.Second
	}
	ticker := time.NewTicker(iv)
	defer ticker.Stop()
	for {
		select {
		case <-cs.closedCh:
			return
		case <-cs.qconn.Context().Done():
			cs.close()
			return
		case <-ticker.C:
			// Official TUIC v5 specification: Heartbeat [0x05, 0x04] is transmitted over a unidirectional QUIC stream.
			hbCtx, cancel := context.WithTimeout(cs.qconn.Context(), 3*time.Second)
			if uni, err := cs.qconn.OpenUniStreamSync(hbCtx); err == nil {
				_, _ = uni.Write([]byte{tuicVersion, cmdHeartbeat})
				_ = uni.Close()
			}
			cancel()
		}
	}
}

func (cs *tuicClientSession) readDatagramLoop() {
	for {
		dgram, err := cs.qconn.ReceiveDatagram(cs.qconn.Context())
		if err != nil {
			cs.close()
			return
		}
		if len(dgram) < 2 || dgram[0] != tuicVersion {
			continue
		}
		if dgram[1] == cmdPacket {
			cs.handleIncomingPacketFrame(bytes.NewReader(dgram[2:]))
		}
	}
}

func (cs *tuicClientSession) readUniStreamLoop() {
	for {
		uni, err := cs.qconn.AcceptUniStream(cs.qconn.Context())
		if err != nil {
			cs.close()
			return
		}
		go func(s *quic.ReceiveStream) {
			var hdr [2]byte
			if _, err := io.ReadFull(s, hdr[:]); err != nil {
				return
			}
			if hdr[0] == tuicVersion && hdr[1] == cmdPacket {
				cs.handleIncomingPacketFrame(s)
			}
		}(uni)
	}
}

func (cs *tuicClientSession) handleIncomingPacketFrame(r io.Reader) {
	var meta [8]byte
	if _, err := io.ReadFull(r, meta[:]); err != nil {
		return
	}
	assocID := binary.BigEndian.Uint16(meta[0:2])
	pktID := binary.BigEndian.Uint16(meta[2:4])
	fragTotal := meta[4]
	fragID := meta[5]
	fragSize := binary.BigEndian.Uint16(meta[6:8])

	srcAddr, err := decodeTUICAddr(r)
	if err != nil || fragTotal == 0 || fragID >= fragTotal {
		return
	}
	data := make([]byte, int(fragSize))
	if _, err := io.ReadFull(r, data); err != nil {
		return
	}

	var completePayload []byte
	var completeAddr common.TargetAddr

	if fragTotal == 1 {
		completePayload = data
		completeAddr = srcAddr
	} else {
		key := (uint32(assocID) << 16) | uint32(pktID)
		cs.reassembleMu.Lock()
		now := time.Now()
		if len(cs.fragments) > 128 {
			for k, b := range cs.fragments {
				if now.Sub(b.createdAt) > 10*time.Second {
					delete(cs.fragments, k)
				}
			}
		}
		b, ok := cs.fragments[key]
		if !ok || b.total != fragTotal {
			b = &fragBucket{
				total:     fragTotal,
				pieces:    make([][]byte, int(fragTotal)),
				createdAt: now,
			}
			cs.fragments[key] = b
		}
		if fragID == 0 {
			b.srcAddr = srcAddr
		}
		if b.pieces[fragID] == nil {
			b.pieces[fragID] = data
			b.received++
		}
		if b.received == b.total {
			delete(cs.fragments, key)
			completePayload = bytes.Join(b.pieces, nil)
			completeAddr = b.srcAddr
		}
		cs.reassembleMu.Unlock()
	}

	if completePayload == nil {
		return
	}

	cs.assocMu.RLock()
	us := cs.assocs[assocID]
	cs.assocMu.RUnlock()
	if us != nil {
		select {
		case us.rxCh <- udpItem{payload: completePayload, addr: completeAddr}:
		default:
		}
	}
}

func (cs *tuicClientSession) close() {
	cs.closeOnce.Do(func() {
		close(cs.closedCh)
		_ = cs.qconn.CloseWithError(0, "closed")
		cs.assocMu.Lock()
		for id, a := range cs.assocs {
			delete(cs.assocs, id)
			a.markClosed()
		}
		cs.assocMu.Unlock()
	})
}

func (o *Outbound) DialTCP(ctx context.Context, dst common.TargetAddr) (net.Conn, error) {
	addrBytes, err := encodeTUICAddr(dst)
	if err != nil {
		return nil, err
	}
	cs, err := o.getOrDialSession(ctx)
	if err != nil {
		return nil, err
	}
	st, err := cs.qconn.OpenStreamSync(ctx)
	if err != nil {
		// Reconnect once if QUIC session died
		cs.close()
		cs, err = o.getOrDialSession(ctx)
		if err != nil {
			return nil, err
		}
		st, err = cs.qconn.OpenStreamSync(ctx)
		if err != nil {
			return nil, err
		}
	}

	hdr := make([]byte, 2+len(addrBytes))
	hdr[0] = tuicVersion
	hdr[1] = cmdConnect
	copy(hdr[2:], addrBytes)

	return &tuicStreamConn{
		Stream:     st,
		localAddr:  cs.qconn.LocalAddr(),
		remoteAddr: cs.qconn.RemoteAddr(),
		pendingHdr: hdr,
	}, nil
}

type tuicStreamConn struct {
	*quic.Stream
	localAddr  net.Addr
	remoteAddr net.Addr
	mu         sync.Mutex
	pendingHdr []byte
}

func (c *tuicStreamConn) Write(p []byte) (int, error) {
	c.mu.Lock()
	hdr := c.pendingHdr
	c.pendingHdr = nil
	c.mu.Unlock()

	if len(hdr) > 0 {
		combined := make([]byte, len(hdr)+len(p))
		copy(combined, hdr)
		copy(combined[len(hdr):], p)
		n, err := c.Stream.Write(combined)
		if err != nil {
			if n <= len(hdr) {
				return 0, err
			}
			return n - len(hdr), err
		}
		return len(p), nil
	}
	return c.Stream.Write(p)
}

func (c *tuicStreamConn) flushHeaderIfNeeded() error {
	c.mu.Lock()
	hdr := c.pendingHdr
	c.pendingHdr = nil
	c.mu.Unlock()
	if len(hdr) > 0 {
		_, err := c.Stream.Write(hdr)
		return err
	}
	return nil
}

func (c *tuicStreamConn) Read(p []byte) (int, error) {
	if err := c.flushHeaderIfNeeded(); err != nil {
		return 0, err
	}
	return c.Stream.Read(p)
}

func (c *tuicStreamConn) CloseWrite() error {
	_ = c.flushHeaderIfNeeded()
	return c.Stream.Close()
}

func (c *tuicStreamConn) Close() error {
	c.Stream.CancelRead(0)
	return c.Stream.Close()
}

func (c *tuicStreamConn) LocalAddr() net.Addr  { return c.localAddr }
func (c *tuicStreamConn) RemoteAddr() net.Addr { return c.remoteAddr }

type udpItem struct {
	payload []byte
	addr    common.TargetAddr
}

type tuicUDPSession struct {
	owner     *Outbound
	parentMu  sync.Mutex
	parent    *tuicClientSession
	assocID   uint16
	rxCh      chan udpItem
	closedCh  chan struct{}
	closeOnce sync.Once
}

func (o *Outbound) DialUDP(ctx context.Context) (common.UDPSession, error) {
	if o.cfg.UDPOverStream {
		stream, err := o.DialTCP(ctx, common.TargetAddr{Host: common.UoTV2MagicHost, Port: 0})
		if err != nil {
			return nil, err
		}
		return common.NewUoTV2Session(stream)
	}
	cs, err := o.getOrDialSession(ctx)
	if err != nil {
		return nil, err
	}
	id := uint16(cs.nextAssocID.Add(1))
	if id == 0 {
		id = uint16(cs.nextAssocID.Add(1))
	}
	us := &tuicUDPSession{
		owner:    o,
		parent:   cs,
		assocID:  id,
		rxCh:     make(chan udpItem, 128),
		closedCh: make(chan struct{}),
	}
	cs.assocMu.Lock()
	cs.assocs[id] = us
	cs.assocMu.Unlock()
	return us, nil
}

func (u *tuicUDPSession) activeParent() (*tuicClientSession, error) {
	u.parentMu.Lock()
	cur := u.parent
	u.parentMu.Unlock()
	if cur != nil {
		select {
		case <-cur.closedCh:
		case <-cur.qconn.Context().Done():
		default:
			return cur, nil
		}
	}
	if u.owner == nil {
		return nil, io.ErrClosedPipe
	}
	ctx, cancel := context.WithTimeout(context.Background(), 8*time.Second)
	defer cancel()
	fresh, err := u.owner.getOrDialSession(ctx)
	if err != nil {
		return nil, err
	}
	fresh.assocMu.Lock()
	fresh.assocs[u.assocID] = u
	fresh.assocMu.Unlock()
	u.parentMu.Lock()
	u.parent = fresh
	u.parentMu.Unlock()
	return fresh, nil
}

func (u *tuicUDPSession) WriteTo(payload []byte, dst common.TargetAddr) error {
	select {
	case <-u.closedCh:
		return io.ErrClosedPipe
	default:
	}
	addrBytes, err := encodeTUICAddr(dst)
	if err != nil {
		return err
	}
	cs, err := u.activeParent()
	if err != nil {
		return err
	}
	pktID := uint16(cs.nextPktID.Add(1))

	if cs.udpMode == "quic" {
		uni, err := cs.qconn.OpenUniStreamSync(cs.qconn.Context())
		if err != nil {
			return err
		}
		frame := buildTUICPacketFrame(u.assocID, pktID, 1, 0, addrBytes, payload)
		_, wErr := uni.Write(frame)
		_ = uni.Close()
		return wErr
	}

	// Native QUIC datagram mode (fragment safely if > 1100 bytes)
	const maxChunk = 1100
	if len(payload) <= maxChunk {
		frame := buildTUICPacketFrame(u.assocID, pktID, 1, 0, addrBytes, payload)
		return cs.qconn.SendDatagram(frame)
	}

	total := (len(payload) + maxChunk - 1) / maxChunk
	if total > 255 {
		return errors.New("tuic: UDP datagram exceeds max fragments")
	}
	for idx := 0; idx < total; idx++ {
		start := idx * maxChunk
		end := start + maxChunk
		if end > len(payload) {
			end = len(payload)
		}
		ab := []byte{addrNone}
		if idx == 0 {
			ab = addrBytes
		}
		frame := buildTUICPacketFrame(u.assocID, pktID, uint8(total), uint8(idx), ab, payload[start:end])
		if err := cs.qconn.SendDatagram(frame); err != nil {
			return err
		}
	}
	return nil
}

func buildTUICPacketFrame(assocID, pktID uint16, fragTotal, fragID uint8, addrBytes, chunk []byte) []byte {
	out := make([]byte, 2+8+len(addrBytes)+len(chunk))
	out[0] = tuicVersion
	out[1] = cmdPacket
	binary.BigEndian.PutUint16(out[2:4], assocID)
	binary.BigEndian.PutUint16(out[4:6], pktID)
	out[6] = fragTotal
	out[7] = fragID
	binary.BigEndian.PutUint16(out[8:10], uint16(len(chunk)))
	copy(out[10:10+len(addrBytes)], addrBytes)
	copy(out[10+len(addrBytes):], chunk)
	return out
}

func (u *tuicUDPSession) ReadFrom() ([]byte, common.TargetAddr, error) {
	select {
	case item := <-u.rxCh:
		return item.payload, item.addr, nil
	case <-u.closedCh:
		return nil, common.TargetAddr{}, io.EOF
	}
}

func (u *tuicUDPSession) markClosed() {
	u.closeOnce.Do(func() {
		close(u.closedCh)
	})
}

func (u *tuicUDPSession) Close() error {
	u.markClosed()
	u.parentMu.Lock()
	cs := u.parent
	u.parentMu.Unlock()
	if cs != nil {
		cs.assocMu.Lock()
		delete(cs.assocs, u.assocID)
		cs.assocMu.Unlock()

		disCtx, cancel := context.WithTimeout(cs.qconn.Context(), 400*time.Millisecond)
		if uni, err := cs.qconn.OpenUniStreamSync(disCtx); err == nil {
			var dis [4]byte
			dis[0] = tuicVersion
			dis[1] = cmdDissociate
			binary.BigEndian.PutUint16(dis[2:4], u.assocID)
			_, _ = uni.Write(dis[:])
			_ = uni.Close()
		}
		cancel()
	}
	return nil
}

func (o *Outbound) Close() error {
	o.mu.Lock()
	o.closed = true
	s := o.sess
	o.sess = nil
	o.mu.Unlock()
	if s != nil {
		s.close()
	}
	return nil
}
