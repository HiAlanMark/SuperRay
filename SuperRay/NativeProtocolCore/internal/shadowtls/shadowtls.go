package shadowtls

import (
	"bytes"
	"context"
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha1"
	"crypto/sha256"
	"crypto/tls"
	"encoding"
	"encoding/binary"
	"errors"
	"fmt"
	"hash"
	"io"
	"net"
	"strconv"
	"strings"
	"sync"

	utls "github.com/refraction-networking/utls"
	"superray/nativecore/internal/common"
)

type Config struct {
	Type       string            `json:"type"`
	Tag        string            `json:"tag"`
	Server     string            `json:"server"`
	ServerPort int               `json:"server_port"`
	Version    int               `json:"version"`
	Password   string            `json:"password"`
	TLS        common.TLSOptions `json:"tls"`
}

type Outbound struct {
	cfg Config
}

func New(cfg Config) (*Outbound, error) {
	cfg.Server = strings.TrimSpace(cfg.Server)
	if cfg.Server == "" {
		return nil, errors.New("shadowtls: server address is empty")
	}
	if cfg.ServerPort <= 0 || cfg.ServerPort > 65535 {
		cfg.ServerPort = 443
	}
	if cfg.Version == 0 {
		cfg.Version = 3
	}
	if cfg.Version < 1 || cfg.Version > 3 {
		return nil, fmt.Errorf("shadowtls: unsupported version %d (must be 1..3)", cfg.Version)
	}
	if cfg.Version >= 2 && cfg.Password == "" {
		return nil, errors.New("shadowtls: password is required for v2/v3")
	}
	return &Outbound{cfg: cfg}, nil
}

func (o *Outbound) Tag() string {
	return o.cfg.Tag
}

func (o *Outbound) DialTCP(ctx context.Context, _ common.TargetAddr) (net.Conn, error) {
	addr := net.JoinHostPort(o.cfg.Server, strconv.Itoa(o.cfg.ServerPort))
	var d net.Dialer
	rawConn, err := d.DialContext(ctx, "tcp", addr)
	if err != nil {
		return nil, err
	}

	sni := strings.TrimSpace(o.cfg.TLS.ServerName)
	if sni == "" {
		sni = o.cfg.Server
	}

	switch o.cfg.Version {
	case 1:
		return o.handshakeV1(ctx, rawConn, sni)
	case 2:
		return o.handshakeV2(ctx, rawConn, sni)
	default:
		return o.handshakeV3(ctx, rawConn, sni)
	}
}

func (o *Outbound) performHandshakeOverTap(ctx context.Context, tap net.Conn, sni string, maxTLS12 bool) error {
	isIP := net.ParseIP(sni) != nil
	omitWireSNI := o.cfg.TLS.DisableSNI || isIP || sni == ""

	if o.cfg.TLS.UTLS != nil && o.cfg.TLS.UTLS.Enabled && strings.TrimSpace(o.cfg.TLS.UTLS.Fingerprint) != "" {
		uCfg := &utls.Config{
			InsecureSkipVerify: o.cfg.TLS.Insecure || omitWireSNI,
		}
		if !omitWireSNI {
			uCfg.ServerName = sni
		} else if !o.cfg.TLS.Insecure && sni != "" {
			uCfg.VerifyPeerCertificate = common.BuildPeerCertVerifier(sni)
		}
		if maxTLS12 {
			uCfg.MaxVersion = utls.VersionTLS12
		}
		if len(o.cfg.TLS.ALPN) > 0 {
			uCfg.NextProtos = o.cfg.TLS.ALPN
		}
		uConn := utls.UClient(tap, uCfg, common.ResolveClientHelloID(o.cfg.TLS.UTLS.Fingerprint))
		if omitWireSNI || len(o.cfg.TLS.ALPN) > 0 || maxTLS12 {
			if err := uConn.BuildHandshakeState(); err == nil {
				if omitWireSNI {
					common.RemoveUTLSSNIExtension(uConn)
				}
				if len(o.cfg.TLS.ALPN) > 0 {
					for _, ext := range uConn.Extensions {
						if alpnExt, ok := ext.(*utls.ALPNExtension); ok {
							alpnExt.AlpnProtocols = o.cfg.TLS.ALPN
						}
					}
				}
				if maxTLS12 {
					filtered := uConn.Extensions[:0]
					for _, ext := range uConn.Extensions {
						if sv, ok := ext.(*utls.SupportedVersionsExtension); ok {
							sv.Versions = []uint16{utls.VersionTLS12}
						}
						if _, isPSK := ext.(*utls.UtlsPreSharedKeyExtension); isPSK {
							continue
						}
						filtered = append(filtered, ext)
					}
					uConn.Extensions = filtered
				}
				_ = uConn.MarshalClientHello()
			}
		}
		return uConn.HandshakeContext(ctx)
	}

	tCfg := &tls.Config{
		InsecureSkipVerify: o.cfg.TLS.Insecure || (o.cfg.TLS.DisableSNI && sni != ""),
		MinVersion:         tls.VersionTLS12,
	}
	if !o.cfg.TLS.DisableSNI {
		tCfg.ServerName = sni
	} else if !o.cfg.TLS.Insecure && sni != "" {
		tCfg.VerifyPeerCertificate = common.BuildPeerCertVerifier(sni)
	}
	if maxTLS12 {
		tCfg.MaxVersion = tls.VersionTLS12
	}
	if len(o.cfg.TLS.ALPN) > 0 {
		tCfg.NextProtos = o.cfg.TLS.ALPN
	}
	tConn := tls.Client(tap, tCfg)
	return tConn.HandshakeContext(ctx)
}

func (o *Outbound) handshakeV1(ctx context.Context, rawConn net.Conn, sni string) (net.Conn, error) {
	// Per official ihciah/shadow-tls v1 spec, v1 servers inspect plaintext ChangeCipherSpec/Finished framing and require TLS 1.2.
	tap := &passthroughTapConn{Conn: rawConn}
	if err := o.performHandshakeOverTap(ctx, tap, sni, true); err != nil {
		_ = rawConn.Close()
		return nil, err
	}
	return tap.unwrap(), nil
}

func (o *Outbound) handshakeV2(ctx context.Context, rawConn net.Conn, sni string) (net.Conn, error) {
	// Per official ihciah/shadow-tls v2 spec (`HashedReadStream`), the 8-byte HMAC-SHA1 tag is computed
	// strictly over all TLS handshake bytes sent by the server (NEVER including the client's first payload `p`).
	mac := hmac.New(sha1.New, []byte(o.cfg.Password))
	tap := &v2TapConn{Conn: rawConn, mac: mac}
	if err := o.performHandshakeOverTap(ctx, tap, sni, false); err != nil {
		_ = rawConn.Close()
		return nil, err
	}
	return &v2DataConn{
		Conn: rawConn,
		rx:   &tap.rxRecordBuf,
		mac:  mac,
	}, nil
}

type passthroughTapConn struct {
	net.Conn
	rxRecordBuf bytes.Buffer
}

func (t *passthroughTapConn) Read(p []byte) (int, error) {
	if t.rxRecordBuf.Len() > 0 {
		return t.rxRecordBuf.Read(p)
	}
	var hdr [5]byte
	if _, err := io.ReadFull(t.Conn, hdr[:]); err != nil {
		return 0, err
	}
	recLen := int(binary.BigEndian.Uint16(hdr[3:5]))
	body := make([]byte, recLen)
	if _, err := io.ReadFull(t.Conn, body); err != nil {
		return 0, err
	}
	t.rxRecordBuf.Write(hdr[:])
	t.rxRecordBuf.Write(body)
	return t.rxRecordBuf.Read(p)
}

func (t *passthroughTapConn) unwrap() net.Conn {
	if t.rxRecordBuf.Len() == 0 {
		return t.Conn
	}
	return &prefixedConn{Conn: t.Conn, pre: append([]byte(nil), t.rxRecordBuf.Bytes()...)}
}

type prefixedConn struct {
	net.Conn
	pre []byte
}

func (p *prefixedConn) Read(b []byte) (int, error) {
	if len(p.pre) > 0 {
		n := copy(b, p.pre)
		p.pre = p.pre[n:]
		return n, nil
	}
	return p.Conn.Read(b)
}

type v2TapConn struct {
	net.Conn
	mac         hash.Hash
	rxRecordBuf bytes.Buffer
}

func (t *v2TapConn) Read(p []byte) (int, error) {
	if t.rxRecordBuf.Len() > 0 {
		return t.rxRecordBuf.Read(p)
	}
	var hdr [5]byte
	if _, err := io.ReadFull(t.Conn, hdr[:]); err != nil {
		return 0, err
	}
	recLen := int(binary.BigEndian.Uint16(hdr[3:5]))
	body := make([]byte, recLen)
	if _, err := io.ReadFull(t.Conn, body); err != nil {
		return 0, err
	}
	t.mac.Write(hdr[:])
	t.mac.Write(body)
	t.rxRecordBuf.Write(hdr[:])
	t.rxRecordBuf.Write(body)
	return t.rxRecordBuf.Read(p)
}

func (t *v2TapConn) Write(p []byte) (int, error) {
	return t.Conn.Write(p)
}

type v2DataConn struct {
	net.Conn
	rx      *bytes.Buffer
	mac     hash.Hash
	writeMu sync.Mutex
	tagged  bool
}

func (c *v2DataConn) Write(p []byte) (int, error) {
	c.writeMu.Lock()
	defer c.writeMu.Unlock()
	if !c.tagged {
		c.tagged = true
		sum := c.mac.Sum(nil)[:8]
		const maxFirstChunk = 16384 - 8
		first := p
		rest := []byte(nil)
		if len(first) > maxFirstChunk {
			first = p[:maxFirstChunk]
			rest = p[maxFirstChunk:]
		}
		frame := make([]byte, 5+8+len(first))
		frame[0] = 0x17
		frame[1] = 0x03
		frame[2] = 0x03
		binary.BigEndian.PutUint16(frame[3:5], uint16(8+len(first)))
		copy(frame[5:13], sum)
		copy(frame[13:], first)
		if _, err := c.Conn.Write(frame); err != nil {
			return 0, err
		}
		if len(rest) == 0 {
			return len(p), nil
		}
		p = rest
	}
	const maxRec = 16384
	sent := 0
	for len(p) > 0 {
		chunk := p
		if len(chunk) > maxRec {
			chunk = p[:maxRec]
		}
		p = p[len(chunk):]
		rec := make([]byte, 5+len(chunk))
		rec[0] = 0x17
		rec[1] = 0x03
		rec[2] = 0x03
		binary.BigEndian.PutUint16(rec[3:5], uint16(len(chunk)))
		copy(rec[5:], chunk)
		if _, err := c.Conn.Write(rec); err != nil {
			return sent, err
		}
		sent += len(chunk)
	}
	return sent, nil
}

func (c *v2DataConn) Read(p []byte) (int, error) {
	if c.rx.Len() > 0 {
		return c.rx.Read(p)
	}
	var hdr [5]byte
	if _, err := io.ReadFull(c.Conn, hdr[:]); err != nil {
		return 0, err
	}
	recLen := int(binary.BigEndian.Uint16(hdr[3:5]))
	body := make([]byte, recLen)
	if _, err := io.ReadFull(c.Conn, body); err != nil {
		return 0, err
	}
	if hdr[0] != 0x17 {
		return 0, errors.New("shadowtls v2: unexpected non-appdata record")
	}
	c.rx.Write(body)
	return c.rx.Read(p)
}

// ============================================================================
// ShadowTLS v3 Clean-Room Wire Implementation (ihciah/shadow-tls v3 spec)
// ============================================================================

func (o *Outbound) handshakeV3(ctx context.Context, rawConn net.Conn, sni string) (net.Conn, error) {
	tap := &v3HandshakeTap{
		Conn:     rawConn,
		password: []byte(o.cfg.Password),
	}

	helloID := utls.HelloChrome_Auto
	if o.cfg.TLS.UTLS != nil && o.cfg.TLS.UTLS.Enabled && strings.TrimSpace(o.cfg.TLS.UTLS.Fingerprint) != "" {
		helloID = common.ResolveClientHelloID(o.cfg.TLS.UTLS.Fingerprint)
	}

	isIP := net.ParseIP(sni) != nil
	omitWireSNI := o.cfg.TLS.DisableSNI || isIP || sni == ""
	uCfg := &utls.Config{
		InsecureSkipVerify: o.cfg.TLS.Insecure || omitWireSNI,
		MinVersion:         utls.VersionTLS13,
		MaxVersion:         utls.VersionTLS13,
	}
	if !omitWireSNI {
		uCfg.ServerName = sni
	} else if !o.cfg.TLS.Insecure && sni != "" {
		uCfg.VerifyPeerCertificate = common.BuildPeerCertVerifier(sni)
	}
	if len(o.cfg.TLS.ALPN) > 0 {
		uCfg.NextProtos = o.cfg.TLS.ALPN
	}

	uConn := utls.UClient(tap, uCfg, helloID)
	if err := uConn.BuildHandshakeState(); err != nil {
		_ = rawConn.Close()
		return nil, fmt.Errorf("shadowtls v3 build client hello: %w", err)
	}
	if omitWireSNI {
		common.RemoveUTLSSNIExtension(uConn)
	}
	if len(o.cfg.TLS.ALPN) > 0 {
		for _, ext := range uConn.Extensions {
			if alpnExt, ok := ext.(*utls.ALPNExtension); ok {
				alpnExt.AlpnProtocols = o.cfg.TLS.ALPN
			}
		}
	}

	// Construct 32-byte ClientHello SessionId: [28 random bytes || 4 zero bytes], marshal, sign ClientHello body with HMAC-SHA1(password), then re-marshal!
	sid := make([]byte, 32)
	_, _ = rand.Read(sid[:28])
	uConn.HandshakeState.Hello.SessionId = sid
	if err := uConn.MarshalClientHello(); err != nil {
		_ = rawConn.Close()
		return nil, fmt.Errorf("shadowtls v3 marshal client hello: %w", err)
	}

	mac := hmac.New(sha1.New, tap.password)
	// ShadowTLS v3 signs the ClientHello handshake message body (including 4-byte handshake header [0x01, len24], excluding 5-byte TLS record header)
	mac.Write(uConn.HandshakeState.Hello.Raw)
	copy(sid[28:32], mac.Sum(nil)[:4])
	uConn.HandshakeState.Hello.SessionId = sid
	if err := uConn.MarshalClientHello(); err != nil {
		_ = rawConn.Close()
		return nil, fmt.Errorf("shadowtls v3 remarshal signed client hello: %w", err)
	}

	if err := uConn.HandshakeContext(ctx); err != nil {
		_ = rawConn.Close()
		return nil, fmt.Errorf("shadowtls v3 handshake failed: %w", err)
	}
	if !tap.hasServerRandom {
		_ = rawConn.Close()
		return nil, errors.New("shadowtls v3: missing ServerRandom from ServerHello")
	}

	hmacC := newShadowHMAC(tap.password, tap.serverRandom[:], "C")
	hmacS := newShadowHMAC(tap.password, tap.serverRandom[:], "S")
	hmacSR := newShadowHMAC(tap.password, tap.serverRandom[:], "")
	xorKey := deriveV3XORKey(tap.password, tap.serverRandom[:])

	return &v3DataConn{
		Conn:         rawConn,
		hmacC:        hmacC,
		hmacS:        hmacS,
		hmacSR:       tap.hmacSRState(hmacSR),
		xorKey:       xorKey,
		rawLeftover:  &tap.rawReadLeftover,
		serverJoined: tap.serverSwitched,
	}, nil
}

// shadowHMAC implements an O(1)-memory cloneable RFC 2104 HMAC-SHA1 using stdlib `sha1.New()`'s
// `encoding.BinaryMarshaler` (96-byte state snapshot), eliminating any history buffer or 64 KB handshake size limit.
type shadowHMAC struct {
	inner hash.Hash
	opad  [64]byte
}

func newShadowHMAC(password, serverRandom []byte, suffix string) *shadowHMAC {
	var keyBlock [64]byte
	if len(password) > 64 {
		sum := sha1.Sum(password)
		copy(keyBlock[:], sum[:])
	} else {
		copy(keyBlock[:], password)
	}
	var ipad [64]byte
	var opad [64]byte
	for i := 0; i < 64; i++ {
		ipad[i] = keyBlock[i] ^ 0x36
		opad[i] = keyBlock[i] ^ 0x5c
	}
	in := sha1.New()
	in.Write(ipad[:])
	in.Write(serverRandom)
	if suffix != "" {
		in.Write([]byte(suffix))
	}
	return &shadowHMAC{
		inner: in,
		opad:  opad,
	}
}

func (s *shadowHMAC) update(b []byte) {
	s.inner.Write(b)
}

func (s *shadowHMAC) computeOuter4(innerDigest []byte) [4]byte {
	var outerInput [64 + 20]byte
	copy(outerInput[:64], s.opad[:])
	copy(outerInput[64:], innerDigest)
	sum := sha1.Sum(outerInput[:])
	var out [4]byte
	copy(out[:], sum[:4])
	return out
}

// peekDigest4 computes what digest4() would be if extra were appended, in O(1) state space without mutating s.
func (s *shadowHMAC) peekDigest4(extra []byte) ([4]byte, bool) {
	bm, ok := s.inner.(encoding.BinaryMarshaler)
	if !ok {
		return [4]byte{}, false
	}
	state, err := bm.MarshalBinary()
	if err != nil {
		return [4]byte{}, false
	}
	tmp := sha1.New()
	if err := tmp.(encoding.BinaryUnmarshaler).UnmarshalBinary(state); err != nil {
		return [4]byte{}, false
	}
	tmp.Write(extra)
	return s.computeOuter4(tmp.Sum(nil)), true
}

// digest4 returns the current 4-byte HMAC-SHA1 prefix WITHOUT resetting or mutating the running hash state.
func (s *shadowHMAC) digest4() [4]byte {
	return s.computeOuter4(s.inner.Sum(nil))
}

func deriveV3XORKey(password, serverRandom []byte) [32]byte {
	h := sha256.New()
	h.Write(password)
	h.Write(serverRandom)
	var out [32]byte
	copy(out[:], h.Sum(nil))
	return out
}

func xorSlice(buf []byte, key [32]byte) {
	for i := range buf {
		buf[i] ^= key[i&31]
	}
}

type v3HandshakeTap struct {
	net.Conn
	password        []byte
	signedHello     bool
	hasServerRandom bool
	serverRandom    [32]byte
	srHMAC          *shadowHMAC
	xorKey          [32]byte
	serverSwitched  bool

	txBuf           bytes.Buffer
	rxRecordBuf     bytes.Buffer
	rawReadLeftover bytes.Buffer
}

func (t *v3HandshakeTap) hmacSRState(fallback *shadowHMAC) *shadowHMAC {
	if t.srHMAC != nil {
		return t.srHMAC
	}
	return fallback
}

func (t *v3HandshakeTap) Write(p []byte) (int, error) {
	return t.Conn.Write(p)
}

func (t *v3HandshakeTap) Read(p []byte) (int, error) {
	if t.rxRecordBuf.Len() > 0 {
		return t.rxRecordBuf.Read(p)
	}

	var hdr [5]byte
	if _, err := io.ReadFull(t.Conn, hdr[:]); err != nil {
		return 0, err
	}
	recLen := int(binary.BigEndian.Uint16(hdr[3:5]))
	body := make([]byte, recLen)
	if _, err := io.ReadFull(t.Conn, body); err != nil {
		return 0, err
	}

	// Extract 32-byte ServerRandom from ServerHello (0x16, msg_type 0x02)
	if !t.hasServerRandom && hdr[0] == 0x16 && len(body) >= 4+2+32 && body[0] == 0x02 {
		copy(t.serverRandom[:], body[6:38])
		t.hasServerRandom = true
		t.srHMAC = newShadowHMAC(t.password, t.serverRandom[:], "")
		t.xorKey = deriveV3XORKey(t.password, t.serverRandom[:])
	}

	// In ShadowTLS v3, the ShadowTLS server wraps encrypted TLS 1.3 ServerHello extensions / Certificate / Finished (0x17)
	// by prepending 4-byte HMAC_ServerRandom and XORing the body with SHA256(password + ServerRandom)!
	if t.hasServerRandom && hdr[0] == 0x17 && len(body) >= 4 {
		var gotTag [4]byte
		copy(gotTag[:], body[:4])
		encPart := body[4:]
		if expected, ok := t.srHMAC.peekDigest4(encPart); ok && gotTag == expected {
			t.srHMAC.update(encPart)
			payload := append([]byte(nil), encPart...)
			xorSlice(payload, t.xorKey)

			unwrappedHdr := hdr
			binary.BigEndian.PutUint16(unwrappedHdr[3:5], uint16(len(payload)))
			t.rxRecordBuf.Write(unwrappedHdr[:])
			t.rxRecordBuf.Write(payload)
			return t.rxRecordBuf.Read(p)
		}
	}

	t.rxRecordBuf.Write(hdr[:])
	t.rxRecordBuf.Write(body)
	return t.rxRecordBuf.Read(p)
}

type v3DataConn struct {
	net.Conn
	writeMu      sync.Mutex
	hmacC        *shadowHMAC
	readMu       sync.Mutex
	hmacS        *shadowHMAC
	hmacSR       *shadowHMAC
	xorKey       [32]byte
	rawLeftover  *bytes.Buffer
	rxPlain      bytes.Buffer
	serverJoined bool
}

func (c *v3DataConn) Write(p []byte) (int, error) {
	c.writeMu.Lock()
	defer c.writeMu.Unlock()

	const maxChunk = 16380
	sent := 0
	for len(p) > 0 {
		chunk := p
		if len(chunk) > maxChunk {
			chunk = p[:maxChunk]
		}
		p = p[len(chunk):]

		c.hmacC.update(chunk)
		tag := c.hmacC.digest4()
		c.hmacC.update(tag[:])

		rec := make([]byte, 5+4+len(chunk))
		rec[0] = 0x17
		rec[1] = 0x03
		rec[2] = 0x03
		binary.BigEndian.PutUint16(rec[3:5], uint16(4+len(chunk)))
		copy(rec[5:9], tag[:])
		copy(rec[9:], chunk)

		if _, err := c.Conn.Write(rec); err != nil {
			return sent, err
		}
		sent += len(chunk)
	}
	return sent, nil
}

func (c *v3DataConn) readFullRaw(dst []byte) error {
	for len(dst) > 0 {
		if c.rawLeftover != nil && c.rawLeftover.Len() > 0 {
			n, _ := c.rawLeftover.Read(dst)
			dst = dst[n:]
			continue
		}
		n, err := c.Conn.Read(dst)
		if n > 0 {
			dst = dst[n:]
		}
		if err != nil {
			return err
		}
	}
	return nil
}

func (c *v3DataConn) Read(p []byte) (int, error) {
	c.readMu.Lock()
	defer c.readMu.Unlock()

	for c.rxPlain.Len() == 0 {
		var hdr [5]byte
		if err := c.readFullRaw(hdr[:]); err != nil {
			return 0, err
		}
		recLen := int(binary.BigEndian.Uint16(hdr[3:5]))
		body := make([]byte, recLen)
		if err := c.readFullRaw(body); err != nil {
			return 0, err
		}

		if hdr[0] != 0x17 {
			continue
		}
		if len(body) < 4 {
			return 0, errors.New("shadowtls v3: short application data record")
		}
		var gotTag [4]byte
		copy(gotTag[:], body[:4])
		encData := body[4:]

		if !c.serverJoined && c.hmacSR != nil {
			// Ignore residual TLS 1.3 NewSessionTicket handshake records wrapped with HMAC_ServerRandom
			if expSR, ok := c.hmacSR.peekDigest4(encData); ok && gotTag == expSR {
				c.hmacSR.update(encData)
				continue
			}
		}

		c.hmacS.update(encData)
		expTag := c.hmacS.digest4()
		if gotTag != expTag {
			return 0, fmt.Errorf("shadowtls v3: server application data HMAC mismatch (got=%x want=%x)", gotTag, expTag)
		}
		c.hmacS.update(gotTag[:])
		c.serverJoined = true
		c.rxPlain.Write(encData)
	}
	return c.rxPlain.Read(p)
}

func cloneHash(h hash.Hash) hash.Hash { return h }

func (o *Outbound) DialUDP(_ context.Context) (common.UDPSession, error) {
	return nil, common.ErrUDPNotSupported
}

func (o *Outbound) Close() error {
	return nil
}
