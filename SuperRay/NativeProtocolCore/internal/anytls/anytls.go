package anytls

import (
	"bytes"
	"context"
	"crypto/md5"
	"crypto/rand"
	"crypto/sha256"
	"encoding/binary"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"math/big"
	"net"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"superray/nativecore/internal/common"
)

const (
	cmdWaste               uint8 = 0
	cmdSYN                 uint8 = 1
	cmdPSH                 uint8 = 2
	cmdFIN                 uint8 = 3
	cmdSettings            uint8 = 4
	cmdAlert               uint8 = 5
	cmdUpdatePaddingScheme uint8 = 6
	cmdSYNACK              uint8 = 7
	cmdHeartRequest        uint8 = 8
	cmdHeartResponse       uint8 = 9
	cmdServerSettings      uint8 = 10

	checkMark = -1
)

var defaultPaddingSchemeText = strings.Join([]string{
	"stop=8",
	"0=30-30",
	"1=100-400",
	"2=400-500,c,500-1000,c,500-1000,c,500-1000,c,500-1000",
	"3=9-9,500-1000",
	"4=500-1000",
	"5=500-1000",
	"6=500-1000",
	"7=500-1000",
}, "\n")

type paddingScheme struct {
	rawText string
	md5Hex  string
	stop    uint32
	rules   map[uint32][]paddingSegment
}

type paddingSegment struct {
	isCheckMark bool
	minLen      int
	maxLen      int
}

func parsePaddingScheme(raw string) *paddingScheme {
	sum := md5.Sum([]byte(raw))
	ps := &paddingScheme{
		rawText: raw,
		md5Hex:  hex.EncodeToString(sum[:]),
		stop:    8,
		rules:   make(map[uint32][]paddingSegment),
	}
	for _, line := range strings.Split(raw, "\n") {
		line = strings.TrimSpace(line)
		if line == "" {
			continue
		}
		kv := strings.SplitN(line, "=", 2)
		if len(kv) != 2 {
			continue
		}
		k := strings.TrimSpace(kv[0])
		v := strings.TrimSpace(kv[1])
		if k == "stop" {
			if n, err := strconv.Atoi(v); err == nil && n >= 0 {
				ps.stop = uint32(n)
			}
			continue
		}
		idx, err := strconv.Atoi(k)
		if err != nil || idx < 0 {
			continue
		}
		var segs []paddingSegment
		for _, tok := range strings.Split(v, ",") {
			tok = strings.TrimSpace(tok)
			if tok == "c" {
				segs = append(segs, paddingSegment{isCheckMark: true})
				continue
			}
			rng := strings.SplitN(tok, "-", 2)
			if len(rng) == 2 {
				lo, e1 := strconv.Atoi(strings.TrimSpace(rng[0]))
				hi, e2 := strconv.Atoi(strings.TrimSpace(rng[1]))
				if e1 == nil && e2 == nil && lo >= 0 && hi >= lo {
					segs = append(segs, paddingSegment{minLen: lo, maxLen: hi})
				}
			}
		}
		if len(segs) > 0 {
			ps.rules[uint32(idx)] = segs
		}
	}
	return ps
}

func (ps *paddingScheme) pickSizes(pktIdx uint32) []int {
	segs, ok := ps.rules[pktIdx]
	if !ok {
		return nil
	}
	out := make([]int, 0, len(segs))
	for _, sg := range segs {
		if sg.isCheckMark {
			out = append(out, checkMark)
			continue
		}
		sz := sg.minLen
		if sg.maxLen > sg.minLen {
			diff := sg.maxLen - sg.minLen + 1
			if r, err := rand.Int(rand.Reader, big.NewInt(int64(diff))); err == nil {
				sz = sg.minLen + int(r.Int64())
			}
		}
		out = append(out, sz)
	}
	return out
}

type Config struct {
	Type           string            `json:"type"`
	Tag            string            `json:"tag"`
	Server         string            `json:"server"`
	ServerPort     int               `json:"server_port"`
	Password       string            `json:"password"`
	MinIdleSession int               `json:"min_idle_session"`
	TLS            common.TLSOptions `json:"tls"`
}

type Outbound struct {
	cfg        Config
	pwHash     [32]byte
	schemePtr  atomic.Pointer[paddingScheme]
	poolMu     sync.Mutex
	sessions   []*session
	closed     bool
	closeOnce  sync.Once
	closedChan chan struct{}
}

func New(cfg Config) (*Outbound, error) {
	cfg.Server = strings.TrimSpace(cfg.Server)
	if cfg.Server == "" {
		return nil, errors.New("anytls: server address is empty")
	}
	if cfg.ServerPort <= 0 || cfg.ServerPort > 65535 {
		cfg.ServerPort = 443
	}
	o := &Outbound{
		cfg:        cfg,
		pwHash:     sha256.Sum256([]byte(cfg.Password)),
		closedChan: make(chan struct{}),
	}
	o.schemePtr.Store(parsePaddingScheme(defaultPaddingSchemeText))
	if cfg.MinIdleSession > 0 {
		go o.idleSessionKeeper()
	}
	return o, nil
}

func (o *Outbound) Tag() string {
	return o.cfg.Tag
}

func (o *Outbound) idleSessionKeeper() {
	ticker := time.NewTicker(15 * time.Second)
	defer ticker.Stop()
	o.ensureIdlePool()
	for {
		select {
		case <-o.closedChan:
			return
		case <-ticker.C:
			o.ensureIdlePool()
		}
	}
}

func (o *Outbound) ensureIdlePool() {
	target := o.cfg.MinIdleSession
	if target <= 0 {
		return
	}
	o.poolMu.Lock()
	if o.closed {
		o.poolMu.Unlock()
		return
	}
	idleCount := 0
	alive := o.sessions[:0]
	for _, s := range o.sessions {
		if !s.isClosed() {
			alive = append(alive, s)
			if s.activeStreamCount() == 0 {
				idleCount++
			}
		}
	}
	o.sessions = alive
	o.poolMu.Unlock()

	for i := idleCount; i < target; i++ {
		ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
		s, err := o.dialNewSession(ctx)
		cancel()
		if err != nil {
			return
		}
		o.poolMu.Lock()
		if o.closed {
			o.poolMu.Unlock()
			s.closeWithErr(errors.New("closed"))
			return
		}
		o.sessions = append(o.sessions, s)
		o.poolMu.Unlock()
	}
}

type session struct {
	owner        *Outbound
	conn         net.Conn
	writeMu      sync.Mutex
	pktCounter   atomic.Uint32
	buffering    bool
	initBuf      bytes.Buffer
	peerVersion  atomic.Uint32
	nextStreamID atomic.Uint32
	streamsMu    sync.RWMutex
	streams      map[uint32]*anyStream
	closedFlag   atomic.Bool
	closeOnce    sync.Once
	closedCh     chan struct{}
}

func (o *Outbound) acquireSession(ctx context.Context) (*session, error) {
	o.poolMu.Lock()
	if o.closed {
		o.poolMu.Unlock()
		return nil, errors.New("anytls outbound closed")
	}
	var chosen *session
	alive := o.sessions[:0]
	for _, s := range o.sessions {
		if s.isClosed() {
			continue
		}
		alive = append(alive, s)
		// Prefer an idle or lightly loaded multiplexed session (< 16 streams)
		if chosen == nil && s.activeStreamCount() < 16 {
			chosen = s
		}
	}
	o.sessions = alive
	o.poolMu.Unlock()

	if chosen != nil {
		return chosen, nil
	}

	s, err := o.dialNewSession(ctx)
	if err != nil {
		return nil, err
	}

	o.poolMu.Lock()
	if o.closed {
		o.poolMu.Unlock()
		s.closeWithErr(errors.New("closed"))
		return nil, errors.New("anytls outbound closed")
	}
	o.sessions = append(o.sessions, s)
	o.poolMu.Unlock()
	return s, nil
}

func (o *Outbound) dialNewSession(ctx context.Context) (*session, error) {
	addr := net.JoinHostPort(o.cfg.Server, strconv.Itoa(o.cfg.ServerPort))
	var d net.Dialer
	rawConn, err := d.DialContext(ctx, "tcp", addr)
	if err != nil {
		return nil, err
	}

	tlsOpt := o.cfg.TLS
	tlsOpt.Enabled = true
	tlsConn, err := common.WrapTLSClient(ctx, rawConn, o.cfg.Server, tlsOpt)
	if err != nil {
		return nil, err
	}

	scheme := o.schemePtr.Load()
	pad0Len := 30
	if sizes := scheme.pickSizes(0); len(sizes) > 0 && sizes[0] >= 0 {
		pad0Len = sizes[0]
	}
	authPkt := make([]byte, 32+2+pad0Len)
	copy(authPkt[0:32], o.pwHash[:])
	binary.BigEndian.PutUint16(authPkt[32:34], uint16(pad0Len))
	if _, err := tlsConn.Write(authPkt); err != nil {
		_ = tlsConn.Close()
		return nil, err
	}

	s := &session{
		owner:     o,
		conn:      tlsConn,
		buffering: true,
		streams:   make(map[uint32]*anyStream),
		closedCh:  make(chan struct{}),
	}
	s.pktCounter.Store(0) // Packet 0 was authPkt; next write batch becomes Packet 1

	// Queue cmdSettings into initial buffer so it coalesces with first stream's cmdSYN + cmdPSH in Packet 1!
	settingsText := fmt.Sprintf("v=2\nclient=SuperRay/1.0.0\npadding-md5=%s", scheme.md5Hex)
	_ = s.writeControlFrame(cmdSettings, 0, []byte(settingsText))

	go s.readLoop()
	go s.keepaliveLoop()
	return s, nil
}

func (s *session) isClosed() bool {
	return s.closedFlag.Load()
}

func (s *session) activeStreamCount() int {
	s.streamsMu.RLock()
	defer s.streamsMu.RUnlock()
	return len(s.streams)
}

func encodeFrame(cmd uint8, sid uint32, data []byte) []byte {
	f := make([]byte, 7+len(data))
	f[0] = cmd
	binary.BigEndian.PutUint32(f[1:5], sid)
	binary.BigEndian.PutUint16(f[5:7], uint16(len(data)))
	copy(f[7:], data)
	return f
}

func (s *session) writeControlFrame(cmd uint8, sid uint32, payload []byte) error {
	frame := encodeFrame(cmd, sid, payload)
	return s.writeRawBytes(frame)
}

func (s *session) writeDataFrames(sid uint32, data []byte) (int, error) {
	total := len(data)
	offset := 0
	for offset < total {
		chunk := total - offset
		if chunk > 32768 {
			chunk = 32768
		}
		frame := encodeFrame(cmdPSH, sid, data[offset:offset+chunk])
		if err := s.writeRawBytes(frame); err != nil {
			return offset, err
		}
		offset += chunk
	}
	return total, nil
}

// writeRawBytes applies AnyTLS packet-level padding & splitting rules for packets 1..(stop-1).
func (s *session) writeRawBytes(frame []byte) error {
	s.writeMu.Lock()
	defer s.writeMu.Unlock()

	if s.isClosed() {
		return io.ErrClosedPipe
	}

	if s.buffering {
		s.initBuf.Write(frame)
		return nil
	}

	var combined []byte
	if s.initBuf.Len() > 0 {
		combined = make([]byte, s.initBuf.Len()+len(frame))
		copy(combined, s.initBuf.Bytes())
		copy(combined[s.initBuf.Len():], frame)
		s.initBuf.Reset()
	} else {
		combined = frame
	}

	scheme := s.owner.schemePtr.Load()
	pktNum := s.pktCounter.Add(1)
	if pktNum >= scheme.stop {
		_, err := s.conn.Write(combined)
		return err
	}

	pktSizes := scheme.pickSizes(pktNum)
	if len(pktSizes) == 0 {
		_, err := s.conn.Write(combined)
		return err
	}

	remain := combined
	for _, targetSize := range pktSizes {
		if targetSize == checkMark {
			if len(remain) == 0 {
				break
			}
			continue
		}
		if len(remain) > targetSize {
			if targetSize <= 0 {
				continue
			}
			if _, err := s.conn.Write(remain[:targetSize]); err != nil {
				return err
			}
			remain = remain[targetSize:]
		} else if len(remain) > 0 {
			padNeeded := targetSize - len(remain) - 7
			if padNeeded > 0 {
				if padNeeded > 65535 {
					padNeeded = 65535
				}
				out := make([]byte, len(remain)+7+padNeeded)
				copy(out, remain)
				out[len(remain)] = cmdWaste
				binary.BigEndian.PutUint32(out[len(remain)+1:len(remain)+5], 0)
				binary.BigEndian.PutUint16(out[len(remain)+5:len(remain)+7], uint16(padNeeded))
				remain = nil
				if _, err := s.conn.Write(out); err != nil {
					return err
				}
			} else {
				toSend := remain
				remain = nil
				if _, err := s.conn.Write(toSend); err != nil {
					return err
				}
			}
		} else {
			// Pure padding packet if before checkMark
			padNeeded := targetSize - 7
			if padNeeded > 0 {
				if padNeeded > 65535 {
					padNeeded = 65535
				}
				waste := encodeFrame(cmdWaste, 0, make([]byte, padNeeded))
				if _, err := s.conn.Write(waste); err != nil {
					return err
				}
			}
		}
	}

	if len(remain) > 0 {
		if _, err := s.conn.Write(remain); err != nil {
			return err
		}
	}
	return nil
}

func (s *session) keepaliveLoop() {
	ticker := time.NewTicker(30 * time.Second)
	defer ticker.Stop()
	for {
		select {
		case <-s.closedCh:
			return
		case <-ticker.C:
			s.writeMu.Lock()
			stillBuffering := s.buffering
			s.writeMu.Unlock()
			if !stillBuffering {
				if err := s.writeControlFrame(cmdHeartRequest, 0, nil); err != nil {
					s.closeWithErr(err)
					return
				}
			}
		}
	}
}

func (s *session) readLoop() {
	var hdr [7]byte
	for {
		if _, err := io.ReadFull(s.conn, hdr[:]); err != nil {
			s.closeWithErr(err)
			return
		}
		cmd := hdr[0]
		sid := binary.BigEndian.Uint32(hdr[1:5])
		dlen := int(binary.BigEndian.Uint16(hdr[5:7]))
		var payload []byte
		if dlen > 0 {
			payload = make([]byte, dlen)
			if _, err := io.ReadFull(s.conn, payload); err != nil {
				s.closeWithErr(err)
				return
			}
		}

		switch cmd {
		case cmdWaste:
			continue
		case cmdHeartRequest:
			_ = s.writeControlFrame(cmdHeartResponse, sid, nil)
		case cmdHeartResponse:
			continue
		case cmdServerSettings:
			for _, line := range strings.Split(string(payload), "\n") {
				if strings.HasPrefix(line, "v=") {
					if v, err := strconv.Atoi(strings.TrimPrefix(line, "v=")); err == nil && v >= 2 {
						s.peerVersion.Store(uint32(v))
					}
				}
			}
		case cmdUpdatePaddingScheme:
			if len(payload) > 0 {
				s.owner.schemePtr.Store(parsePaddingScheme(string(payload)))
			}
		case cmdAlert:
			msg := string(payload)
			if msg == "" {
				msg = "anytls server alert"
			}
			s.closeWithErr(errors.New(msg))
			return
		case cmdSYNACK:
			st := s.getStream(sid)
			if st != nil {
				if len(payload) > 0 {
					st.notifyHandshake(errors.New(string(payload)))
				} else {
					st.notifyHandshake(nil)
				}
			}
		case cmdPSH:
			st := s.getStream(sid)
			if st != nil {
				st.notifyHandshake(nil)
				st.pushRx(payload)
			}
		case cmdFIN:
			st := s.removeStream(sid)
			if st != nil {
				st.notifyHandshake(nil)
				st.markRemoteEOF()
			}
		}
	}
}

func (s *session) getStream(sid uint32) *anyStream {
	s.streamsMu.RLock()
	defer s.streamsMu.RUnlock()
	return s.streams[sid]
}

func (s *session) removeStream(sid uint32) *anyStream {
	s.streamsMu.Lock()
	st := s.streams[sid]
	delete(s.streams, sid)
	s.streamsMu.Unlock()
	return st
}

func (s *session) closeWithErr(err error) {
	s.closeOnce.Do(func() {
		s.closedFlag.Store(true)
		close(s.closedCh)
		_ = s.conn.Close()
		s.streamsMu.Lock()
		all := make([]*anyStream, 0, len(s.streams))
		for id, st := range s.streams {
			all = append(all, st)
			delete(s.streams, id)
		}
		s.streamsMu.Unlock()
		for _, st := range all {
			st.abort(err)
		}
	})
}

func (s *session) openStream(ctx context.Context, dst common.TargetAddr) (net.Conn, error) {
	addrBytes, err := dst.EncodeSOCKS5Addr()
	if err != nil {
		return nil, err
	}
	sid := s.nextStreamID.Add(1)
	st := newAnyStream(s, sid)

	s.streamsMu.Lock()
	if s.isClosed() {
		s.streamsMu.Unlock()
		return nil, io.ErrClosedPipe
	}
	s.streams[sid] = st
	s.streamsMu.Unlock()

	// Atomically bundle cmdSYN + initial destination address cmdPSH (and buffered cmdSettings on first stream) in one flush!
	s.writeMu.Lock()
	s.initBuf.Write(encodeFrame(cmdSYN, sid, nil))
	s.buffering = false
	s.writeMu.Unlock()
	if _, err := s.writeDataFrames(sid, addrBytes); err != nil {
		s.removeStream(sid)
		return nil, err
	}

	// If peer already negotiated AnyTLS v2+, wait briefly for SYNACK if server fails early
	if s.peerVersion.Load() >= 2 {
		select {
		case err := <-st.handshakeCh:
			if err != nil {
				s.removeStream(sid)
				return nil, err
			}
		case <-ctx.Done():
			_ = st.Close()
			return nil, ctx.Err()
		case <-time.After(120 * time.Millisecond):
			// Stream proceeds asynchronously so client-first protocols (HTTP/TLS) write immediately without extra RTT
		}
	}

	return st, nil
}

type anyStream struct {
	sess          *session
	id            uint32
	rxMu          sync.Mutex
	rxCond        *sync.Cond
	rxBuf         bytes.Buffer
	remoteEOF     bool
	localClosed   atomic.Bool
	abortErr      error
	readDeadline  time.Time
	handshakeOnce sync.Once
	handshakeCh   chan error
}

func newAnyStream(sess *session, id uint32) *anyStream {
	st := &anyStream{
		sess:        sess,
		id:          id,
		handshakeCh: make(chan error, 1),
	}
	st.rxCond = sync.NewCond(&st.rxMu)
	return st
}

func (st *anyStream) notifyHandshake(err error) {
	st.handshakeOnce.Do(func() {
		if err != nil {
			st.abort(err)
		}
		st.handshakeCh <- err
	})
}

func (st *anyStream) pushRx(data []byte) {
	if len(data) == 0 {
		return
	}
	st.rxMu.Lock()
	if !st.remoteEOF && st.abortErr == nil {
		st.rxBuf.Write(data)
		st.rxCond.Broadcast()
	}
	st.rxMu.Unlock()
}

func (st *anyStream) markRemoteEOF() {
	st.rxMu.Lock()
	st.remoteEOF = true
	st.rxCond.Broadcast()
	st.rxMu.Unlock()
}

func (st *anyStream) abort(err error) {
	if err == nil {
		err = io.EOF
	}
	st.rxMu.Lock()
	if st.abortErr == nil {
		st.abortErr = err
	}
	st.rxCond.Broadcast()
	st.rxMu.Unlock()
}

func (st *anyStream) Read(p []byte) (int, error) {
	st.rxMu.Lock()
	defer st.rxMu.Unlock()

	for st.rxBuf.Len() == 0 {
		if st.abortErr != nil {
			return 0, st.abortErr
		}
		if st.remoteEOF {
			return 0, io.EOF
		}
		if !st.readDeadline.IsZero() {
			rem := time.Until(st.readDeadline)
			if rem <= 0 {
				return 0, context.DeadlineExceeded
			}
			timer := time.AfterFunc(rem, func() { st.rxCond.Broadcast() })
			st.rxCond.Wait()
			timer.Stop()
			if st.rxBuf.Len() == 0 && time.Now().After(st.readDeadline) {
				return 0, context.DeadlineExceeded
			}
			continue
		}
		st.rxCond.Wait()
	}
	return st.rxBuf.Read(p)
}

func (st *anyStream) Write(p []byte) (int, error) {
	if st.localClosed.Load() {
		return 0, io.ErrClosedPipe
	}
	st.rxMu.Lock()
	aErr := st.abortErr
	st.rxMu.Unlock()
	if aErr != nil {
		return 0, aErr
	}
	return st.sess.writeDataFrames(st.id, p)
}

func (st *anyStream) CloseWrite() error {
	if st.localClosed.Swap(true) {
		return nil
	}
	return st.sess.writeControlFrame(cmdFIN, st.id, nil)
}

func (st *anyStream) Close() error {
	st.sess.removeStream(st.id)
	err := st.CloseWrite()
	st.abort(io.ErrClosedPipe)
	return err
}

func (st *anyStream) LocalAddr() net.Addr  { return st.sess.conn.LocalAddr() }
func (st *anyStream) RemoteAddr() net.Addr { return st.sess.conn.RemoteAddr() }

func (st *anyStream) SetDeadline(t time.Time) error {
	_ = st.SetReadDeadline(t)
	return nil
}

func (st *anyStream) SetReadDeadline(t time.Time) error {
	st.rxMu.Lock()
	st.readDeadline = t
	st.rxCond.Broadcast()
	st.rxMu.Unlock()
	return nil
}

func (st *anyStream) SetWriteDeadline(_ time.Time) error { return nil }

func (o *Outbound) DialTCP(ctx context.Context, dst common.TargetAddr) (net.Conn, error) {
	s, err := o.acquireSession(ctx)
	if err != nil {
		return nil, err
	}
	conn, err := s.openStream(ctx, dst)
	if err != nil {
		// Retry on a fresh session once if pooled session went stale
		s.closeWithErr(err)
		s2, err2 := o.dialNewSession(ctx)
		if err2 != nil {
			return nil, err2
		}
		o.poolMu.Lock()
		if !o.closed {
			o.sessions = append(o.sessions, s2)
		}
		o.poolMu.Unlock()
		return s2.openStream(ctx, dst)
	}
	return conn, nil
}

// Official AnyTLS v2 UDP-over-TCP (`sp.v2.udp-over-tcp.arpa` / `sing-uot` v2 protocol):
// Request header sent as target of stream: destination = `sp.v2.udp-over-tcp.arpa:0`,
// followed by UoT v2 request `[isConnect=0 (1B)]` and packets `[ATYP_UOT | Host/IP | Port(2B BE) | Len(2B BE) | Payload]`.
func (o *Outbound) DialUDP(ctx context.Context) (common.UDPSession, error) {
	st, err := o.DialTCP(ctx, common.TargetAddr{
		Host: "sp.v2.udp-over-tcp.arpa",
		Port: 0,
	})
	if err != nil {
		return nil, err
	}
	// Write UoT v2 non-connect multiplex request byte (isConnect = 0)
	if _, err := st.Write([]byte{0x00}); err != nil {
		_ = st.Close()
		return nil, err
	}
	return &anytlsUoTSession{conn: st}, nil
}

type anytlsUoTSession struct {
	conn    net.Conn
	writeMu sync.Mutex
	readMu  sync.Mutex
}

// sing-uot AddrParser address types: 0x00 = IPv4, 0x01 = IPv6, 0x02 = Domain
func encodeUoTAddr(a common.TargetAddr) ([]byte, error) {
	ip := a.IP
	if ip == nil && a.Host != "" {
		ip = net.ParseIP(a.Host)
	}
	if ip != nil {
		if ip4 := ip.To4(); ip4 != nil {
			b := make([]byte, 1+4+2)
			b[0] = 0x00
			copy(b[1:5], ip4)
			binary.BigEndian.PutUint16(b[5:7], a.Port)
			return b, nil
		}
		if ip6 := ip.To16(); ip6 != nil {
			b := make([]byte, 1+16+2)
			b[0] = 0x01
			copy(b[1:17], ip6)
			binary.BigEndian.PutUint16(b[17:19], a.Port)
			return b, nil
		}
	}
	if len(a.Host) == 0 || len(a.Host) > 255 {
		return nil, fmt.Errorf("anytls uot: invalid domain %q", a.Host)
	}
	b := make([]byte, 1+1+len(a.Host)+2)
	b[0] = 0x02
	b[1] = byte(len(a.Host))
	copy(b[2:2+len(a.Host)], a.Host)
	binary.BigEndian.PutUint16(b[2+len(a.Host):], a.Port)
	return b, nil
}

func decodeUoTAddr(r io.Reader) (common.TargetAddr, error) {
	var atyp [1]byte
	if _, err := io.ReadFull(r, atyp[:]); err != nil {
		return common.TargetAddr{}, err
	}
	switch atyp[0] {
	case 0x00: // IPv4
		var b [6]byte
		if _, err := io.ReadFull(r, b[:]); err != nil {
			return common.TargetAddr{}, err
		}
		ip := net.IP(append([]byte(nil), b[0:4]...))
		return common.TargetAddr{Host: ip.String(), IP: ip, Port: binary.BigEndian.Uint16(b[4:6])}, nil
	case 0x01: // IPv6
		var b [18]byte
		if _, err := io.ReadFull(r, b[:]); err != nil {
			return common.TargetAddr{}, err
		}
		ip := net.IP(append([]byte(nil), b[0:16]...))
		return common.TargetAddr{Host: ip.String(), IP: ip, Port: binary.BigEndian.Uint16(b[16:18])}, nil
	case 0x02: // Domain
		var lb [1]byte
		if _, err := io.ReadFull(r, lb[:]); err != nil {
			return common.TargetAddr{}, err
		}
		n := int(lb[0])
		b := make([]byte, n+2)
		if _, err := io.ReadFull(r, b); err != nil {
			return common.TargetAddr{}, err
		}
		h := string(b[:n])
		return common.TargetAddr{Host: h, IP: net.ParseIP(h), Port: binary.BigEndian.Uint16(b[n : n+2])}, nil
	default:
		return common.TargetAddr{}, fmt.Errorf("anytls uot: unknown atyp 0x%02x", atyp[0])
	}
}

func (u *anytlsUoTSession) WriteTo(payload []byte, dst common.TargetAddr) error {
	ab, err := encodeUoTAddr(dst)
	if err != nil {
		return err
	}
	frame := make([]byte, len(ab)+2+len(payload))
	copy(frame, ab)
	binary.BigEndian.PutUint16(frame[len(ab):len(ab)+2], uint16(len(payload)))
	copy(frame[len(ab)+2:], payload)

	u.writeMu.Lock()
	defer u.writeMu.Unlock()
	_, err = u.conn.Write(frame)
	return err
}

func (u *anytlsUoTSession) ReadFrom() ([]byte, common.TargetAddr, error) {
	u.readMu.Lock()
	defer u.readMu.Unlock()

	src, err := decodeUoTAddr(u.conn)
	if err != nil {
		return nil, common.TargetAddr{}, err
	}
	var lb [2]byte
	if _, err := io.ReadFull(u.conn, lb[:]); err != nil {
		return nil, common.TargetAddr{}, err
	}
	data := make([]byte, int(binary.BigEndian.Uint16(lb[:])))
	if _, err := io.ReadFull(u.conn, data); err != nil {
		return nil, common.TargetAddr{}, err
	}
	return data, src, nil
}

func (u *anytlsUoTSession) Close() error {
	return u.conn.Close()
}

func (o *Outbound) Close() error {
	o.closeOnce.Do(func() {
		close(o.closedChan)
	})
	o.poolMu.Lock()
	o.closed = true
	all := o.sessions
	o.sessions = nil
	o.poolMu.Unlock()
	for _, s := range all {
		s.closeWithErr(errors.New("outbound closed"))
	}
	return nil
}
