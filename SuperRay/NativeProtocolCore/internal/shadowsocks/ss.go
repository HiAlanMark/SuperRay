package shadowsocks

import (
	"bytes"
	"context"
	"crypto/aes"
	"crypto/cipher"
	"crypto/md5"
	"crypto/rand"
	"crypto/sha1"
	"encoding/base64"
	"encoding/binary"
	"errors"
	"fmt"
	"io"
	"math"
	mrand "math/rand/v2"
	"net"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"golang.org/x/crypto/chacha20poly1305"
	"golang.org/x/crypto/hkdf"
	"lukechampine.com/blake3"
	"superray/nativecore/internal/common"
)

type Config struct {
	Type       string `json:"type"`
	Tag        string `json:"tag"`
	Server     string `json:"server"`
	ServerPort int    `json:"server_port"`
	Method     string `json:"method"`
	Password   string `json:"password"`
	Detour     string `json:"detour"`
	UDPOverTCP bool   `json:"udp_over_tcp"`
}

type cipherKind int

const (
	cipherClassicAEAD cipherKind = iota
	cipher2022BLAKE3
)

type cipherSpec struct {
	kind     cipherKind
	isChaCha bool
	keySize  int
	saltLen  int
	newAEAD  func(key []byte) (cipher.AEAD, error)
}

func resolveCipher(method string) (cipherSpec, error) {
	switch strings.ToLower(strings.TrimSpace(method)) {
	case "aes-128-gcm", "aead_aes_128_gcm":
		return cipherSpec{kind: cipherClassicAEAD, keySize: 16, saltLen: 16, newAEAD: newAESGCM}, nil
	case "aes-256-gcm", "aead_aes_256_gcm":
		return cipherSpec{kind: cipherClassicAEAD, keySize: 32, saltLen: 32, newAEAD: newAESGCM}, nil
	case "chacha20-ietf-poly1305", "chacha20-poly1305", "aead_chacha20_poly1305":
		return cipherSpec{kind: cipherClassicAEAD, isChaCha: true, keySize: 32, saltLen: 32, newAEAD: chacha20poly1305.New}, nil
	case "xchacha20-ietf-poly1305", "xchacha20-poly1305", "aead_xchacha20_poly1305":
		return cipherSpec{kind: cipherClassicAEAD, isChaCha: true, keySize: 32, saltLen: 32, newAEAD: chacha20poly1305.NewX}, nil
	case "2022-blake3-aes-128-gcm":
		return cipherSpec{kind: cipher2022BLAKE3, keySize: 16, saltLen: 16, newAEAD: newAESGCM}, nil
	case "2022-blake3-aes-256-gcm":
		return cipherSpec{kind: cipher2022BLAKE3, keySize: 32, saltLen: 32, newAEAD: newAESGCM}, nil
	case "2022-blake3-chacha20-poly1305":
		return cipherSpec{kind: cipher2022BLAKE3, isChaCha: true, keySize: 32, saltLen: 32, newAEAD: chacha20poly1305.New}, nil
	default:
		return cipherSpec{}, fmt.Errorf("shadowsocks: unsupported cipher %q", method)
	}
}

func newAESGCM(key []byte) (cipher.AEAD, error) {
	blk, err := aes.NewCipher(key)
	if err != nil {
		return nil, err
	}
	return cipher.NewGCM(blk)
}

func evpBytesToKey(password string, keyLen int) []byte {
	var out []byte
	var prev []byte
	pw := []byte(password)
	for len(out) < keyLen {
		h := md5.New()
		if len(prev) > 0 {
			h.Write(prev)
		}
		h.Write(pw)
		prev = h.Sum(nil)
		out = append(out, prev...)
	}
	return out[:keyLen]
}

func parse2022PSKList(password string, keySize int, isChaCha bool) ([][]byte, error) {
	trimmed := strings.TrimSpace(password)
	if trimmed == "" {
		return nil, errors.New("shadowsocks-2022: PSK is empty")
	}
	parts := strings.Split(trimmed, ":")
	if isChaCha && len(parts) > 1 {
		return nil, errors.New("shadowsocks-2022: multi-user EIH (iPSK:uPSK) is not supported for chacha20-poly1305")
	}
	pskList := make([][]byte, 0, len(parts))
	for idx, rawPart := range parts {
		part := strings.TrimSpace(rawPart)
		decoded, err := base64.StdEncoding.DecodeString(part)
		if err != nil {
			decoded, err = base64.RawStdEncoding.DecodeString(part)
		}
		if err != nil {
			if len(part) == keySize {
				decoded = []byte(part)
			} else {
				return nil, fmt.Errorf("shadowsocks-2022: PSK[%d] must be base64 of %d bytes: %w", idx, keySize, err)
			}
		}
		if len(decoded) != keySize {
			return nil, fmt.Errorf("shadowsocks-2022: PSK[%d] expected %d bytes, got %d bytes", idx, keySize, len(decoded))
		}
		pskList = append(pskList, decoded)
	}
	return pskList, nil
}

func deriveIdentitySubkey(currPSK, salt []byte, keySize int) []byte {
	mat := make([]byte, len(currPSK)+len(salt))
	copy(mat, currPSK)
	copy(mat[len(currPSK):], salt)
	sub := make([]byte, keySize)
	blake3.DeriveKey(sub, "shadowsocks 2022 identity subkey", mat)
	return sub
}

func deriveUserPSKHash16(psk []byte) [16]byte {
	sum := blake3.Sum512(psk)
	var out [16]byte
	copy(out[:], sum[:16])
	return out
}

func buildSIP023TCPIdentityHeaders(pskList [][]byte, clientSalt []byte, keySize int) ([]byte, error) {
	if len(pskList) <= 1 {
		return nil, nil
	}
	eihBuf := make([]byte, 0, (len(pskList)-1)*16)
	for i := 0; i < len(pskList)-1; i++ {
		idSubkey := deriveIdentitySubkey(pskList[i], clientSalt, keySize)
		blk, err := aes.NewCipher(idSubkey)
		if err != nil {
			return nil, err
		}
		pskHash := deriveUserPSKHash16(pskList[i+1])
		var enc [16]byte
		blk.Encrypt(enc[:], pskHash[:])
		eihBuf = append(eihBuf, enc[:]...)
	}
	return eihBuf, nil
}

func deriveSubkey(spec cipherSpec, masterKey, salt []byte) ([]byte, error) {
	subkey := make([]byte, spec.keySize)
	if spec.kind == cipher2022BLAKE3 {
		mat := make([]byte, len(masterKey)+len(salt))
		copy(mat, masterKey)
		copy(mat[len(masterKey):], salt)
		blake3.DeriveKey(subkey, "shadowsocks 2022 session subkey", mat)
		return subkey, nil
	}
	r := hkdf.New(sha1.New, masterKey, salt, []byte("ss-subkey"))
	if _, err := io.ReadFull(r, subkey); err != nil {
		return nil, err
	}
	return subkey, nil
}

type Outbound struct {
	cfg       Config
	spec      cipherSpec
	pskList   [][]byte
	masterKey []byte
	detour    common.OutboundDialer
}

func New(cfg Config, detour common.OutboundDialer) (*Outbound, error) {
	if strings.TrimSpace(cfg.Method) == "" {
		cfg.Method = "2022-blake3-aes-128-gcm"
	}
	spec, err := resolveCipher(cfg.Method)
	if err != nil {
		return nil, err
	}
	var pskList [][]byte
	var mk []byte
	if spec.kind == cipher2022BLAKE3 {
		pskList, err = parse2022PSKList(cfg.Password, spec.keySize, spec.isChaCha)
		if err != nil {
			return nil, err
		}
		mk = pskList[len(pskList)-1]
	} else {
		if cfg.Password == "" {
			return nil, errors.New("shadowsocks: password is empty")
		}
		mk = evpBytesToKey(cfg.Password, spec.keySize)
	}
	if detour == nil && strings.TrimSpace(cfg.Server) == "" {
		return nil, errors.New("shadowsocks: server or detour is required")
	}
	return &Outbound{
		cfg:       cfg,
		spec:      spec,
		pskList:   pskList,
		masterKey: mk,
		detour:    detour,
	}, nil
}

func (o *Outbound) Tag() string {
	return o.cfg.Tag
}

func (o *Outbound) DialTCP(ctx context.Context, dst common.TargetAddr) (net.Conn, error) {
	addrBytes, err := dst.EncodeSOCKS5Addr()
	if err != nil {
		return nil, err
	}

	var rawConn net.Conn
	if o.detour != nil {
		// When wrapped over ShadowTLS detour, target is already fixed inside detour
		rawConn, err = o.detour.DialTCP(ctx, dst)
	} else {
		port := o.cfg.ServerPort
		if port <= 0 {
			port = 8388
		}
		var d net.Dialer
		rawConn, err = d.DialContext(ctx, "tcp", net.JoinHostPort(o.cfg.Server, strconv.Itoa(port)))
	}
	if err != nil {
		return nil, err
	}

	txSalt := make([]byte, o.spec.saltLen)
	if _, err := io.ReadFull(rand.Reader, txSalt); err != nil {
		_ = rawConn.Close()
		return nil, err
	}
	txKey, err := deriveSubkey(o.spec, o.masterKey, txSalt)
	if err != nil {
		_ = rawConn.Close()
		return nil, err
	}
	txAEAD, err := o.spec.newAEAD(txKey)
	if err != nil {
		_ = rawConn.Close()
		return nil, err
	}

	sc := &ssStreamConn{
		Conn:         rawConn,
		spec:         o.spec,
		pskList:      o.pskList,
		masterKey:    o.masterKey,
		txSalt:       txSalt,
		txAEAD:       txAEAD,
		txNonce:      make([]byte, txAEAD.NonceSize()),
		pendingDst:   addrBytes,
		headerSentCh: make(chan struct{}),
	}
	return sc, nil
}

type ssStreamConn struct {
	net.Conn
	spec         cipherSpec
	pskList      [][]byte
	masterKey    []byte
	writeMu      sync.Mutex
	txSalt       []byte
	txAEAD       cipher.AEAD
	txNonce      []byte
	sentHeader   bool
	headerOnce   sync.Once
	headerSentCh chan struct{}
	pendingDst   []byte

	readMu  sync.Mutex
	rxAEAD  cipher.AEAD
	rxNonce []byte
	rxPlain bytes.Buffer
}

func incNonceLE(nonce []byte) {
	for i := 0; i < len(nonce); i++ {
		nonce[i]++
		if nonce[i] != 0 {
			return
		}
	}
}

func (c *ssStreamConn) sealChunk(plain []byte) []byte {
	ct := c.txAEAD.Seal(nil, c.txNonce, plain, nil)
	incNonceLE(c.txNonce)
	return ct
}

func (c *ssStreamConn) openChunk(ciphertext []byte) ([]byte, error) {
	pt, err := c.rxAEAD.Open(nil, c.rxNonce, ciphertext, nil)
	if err != nil {
		return nil, err
	}
	incNonceLE(c.rxNonce)
	return pt, nil
}

func (c *ssStreamConn) Write(p []byte) (int, error) {
	c.writeMu.Lock()
	defer c.writeMu.Unlock()

	if !c.sentHeader {
		if err := c.writeInitialStreamFrame(p); err != nil {
			return 0, err
		}
		return len(p), nil
	}

	const maxChunk = 0x3fff
	total := 0
	for len(p) > 0 {
		chunk := p
		if len(chunk) > maxChunk {
			chunk = p[:maxChunk]
		}
		p = p[len(chunk):]

		var lenBuf [2]byte
		binary.BigEndian.PutUint16(lenBuf[:], uint16(len(chunk)))
		encLen := c.sealChunk(lenBuf[:])
		encData := c.sealChunk(chunk)

		frame := make([]byte, len(encLen)+len(encData))
		copy(frame, encLen)
		copy(frame[len(encLen):], encData)
		if _, err := c.Conn.Write(frame); err != nil {
			return total, err
		}
		total += len(chunk)
	}
	return total, nil
}

func (c *ssStreamConn) markHeaderSent() {
	c.headerOnce.Do(func() {
		close(c.headerSentCh)
	})
}

func (c *ssStreamConn) writeInitialStreamFrame(initialPayload []byte) error {
	c.sentHeader = true
	defer c.markHeaderSent()
	if c.spec.kind == cipher2022BLAKE3 {
		// SIP022 Fixed-Length Header: [Type=0 (1B) | UnixSeconds (8B BE) | VarHeaderLen (2B BE)]
		const maxFirstPayload = 8192
		firstData := initialPayload
		restData := []byte(nil)
		if len(firstData) > maxFirstPayload {
			firstData = initialPayload[:maxFirstPayload]
			restData = initialPayload[maxFirstPayload:]
		}

		// Variable-Length Header: [Addr | PaddingLen (2B BE) | Padding | InitialPayload]
		const maxPaddingLen = 900
		padLen := 0
		if len(firstData) < maxPaddingLen {
			padLen = mrand.IntN(maxPaddingLen) + 1
		}
		varHdr := make([]byte, len(c.pendingDst)+2+padLen+len(firstData))
		copy(varHdr, c.pendingDst)
		binary.BigEndian.PutUint16(varHdr[len(c.pendingDst):len(c.pendingDst)+2], uint16(padLen))
		copy(varHdr[len(c.pendingDst)+2+padLen:], firstData)

		var fixedHdr [11]byte
		fixedHdr[0] = 0x00 // HeaderTypeClientStream
		binary.BigEndian.PutUint64(fixedHdr[1:9], uint64(time.Now().Unix()))
		binary.BigEndian.PutUint16(fixedHdr[9:11], uint16(len(varHdr)))

		eihBytes, err := buildSIP023TCPIdentityHeaders(c.pskList, c.txSalt, c.spec.keySize)
		if err != nil {
			return err
		}

		encFixed := c.sealChunk(fixedHdr[:])
		encVar := c.sealChunk(varHdr)

		wire := make([]byte, len(c.txSalt)+len(eihBytes)+len(encFixed)+len(encVar))
		off := 0
		copy(wire[off:], c.txSalt)
		off += len(c.txSalt)
		if len(eihBytes) > 0 {
			copy(wire[off:], eihBytes)
			off += len(eihBytes)
		}
		copy(wire[off:], encFixed)
		off += len(encFixed)
		copy(wire[off:], encVar)
		if _, err := c.Conn.Write(wire); err != nil {
			return err
		}

		for len(restData) > 0 {
			chunk := restData
			if len(chunk) > 0x3fff {
				chunk = restData[:0x3fff]
			}
			restData = restData[len(chunk):]
			var lenBuf [2]byte
			binary.BigEndian.PutUint16(lenBuf[:], uint16(len(chunk)))
			encLen := c.sealChunk(lenBuf[:])
			encChunk := c.sealChunk(chunk)
			frame := append(encLen, encChunk...)
			if _, err := c.Conn.Write(frame); err != nil {
				return err
			}
		}
		return nil
	}

	// Classic AEAD Shadowsocks: first encrypted chunk contains [TargetAddr || initialPayload]
	combined := make([]byte, len(c.pendingDst)+len(initialPayload))
	copy(combined, c.pendingDst)
	copy(combined[len(c.pendingDst):], initialPayload)

	var out bytes.Buffer
	out.Write(c.txSalt)
	for len(combined) > 0 {
		chunk := combined
		if len(chunk) > 0x3fff {
			chunk = combined[:0x3fff]
		}
		combined = combined[len(chunk):]
		var lenBuf [2]byte
		binary.BigEndian.PutUint16(lenBuf[:], uint16(len(chunk)))
		out.Write(c.sealChunk(lenBuf[:]))
		out.Write(c.sealChunk(chunk))
	}
	_, err := c.Conn.Write(out.Bytes())
	return err
}

func (c *ssStreamConn) Read(p []byte) (int, error) {
	// Wait briefly for the sibling SOCKS5 uplink goroutine's initial Write() so 0-RTT payload bundling
	// always wins; fall back to an empty padded header after 50ms for server-speaks-first protocols (SSH/SMTP).
	select {
	case <-c.headerSentCh:
	default:
		timer := time.NewTimer(50 * time.Millisecond)
		select {
		case <-c.headerSentCh:
			timer.Stop()
		case <-timer.C:
			c.writeMu.Lock()
			if !c.sentHeader {
				err := c.writeInitialStreamFrame(nil)
				c.writeMu.Unlock()
				if err != nil {
					return 0, err
				}
			} else {
				c.writeMu.Unlock()
			}
		}
	}

	c.readMu.Lock()
	defer c.readMu.Unlock()

	if c.rxPlain.Len() > 0 {
		return c.rxPlain.Read(p)
	}

	if c.rxAEAD == nil {
		rxSalt := make([]byte, c.spec.saltLen)
		if _, err := io.ReadFull(c.Conn, rxSalt); err != nil {
			return 0, err
		}
		if bytes.Equal(rxSalt, c.txSalt) {
			return 0, errors.New("shadowsocks: reflection replay salt detected")
		}
		rxKey, err := deriveSubkey(c.spec, c.masterKey, rxSalt)
		if err != nil {
			return 0, err
		}
		aead, err := c.spec.newAEAD(rxKey)
		if err != nil {
			return 0, err
		}
		c.rxAEAD = aead
		c.rxNonce = make([]byte, aead.NonceSize())

		if c.spec.kind == cipher2022BLAKE3 {
			// SIP022 Server Fixed-Length Response Header: [Type=1 (1B) | UnixSeconds (8B) | RequestSalt (saltLen) | FirstChunkLen (2B)]
			fixedLen := 1 + 8 + c.spec.saltLen + 2
			encFixed := make([]byte, fixedLen+aead.Overhead())
			if _, err := io.ReadFull(c.Conn, encFixed); err != nil {
				return 0, err
			}
			fixed, err := c.openChunk(encFixed)
			if err != nil {
				return 0, fmt.Errorf("shadowsocks-2022 server header auth failed: %w", err)
			}
			if fixed[0] != 0x01 {
				return 0, fmt.Errorf("shadowsocks-2022 unexpected response header type %d", fixed[0])
			}
			srvTime := int64(binary.BigEndian.Uint64(fixed[1:9]))
			if math.Abs(float64(time.Now().Unix()-srvTime)) > 30 {
				return 0, errors.New("shadowsocks-2022 server clock skew exceeds 30s")
			}
			if !bytes.Equal(fixed[9:9+c.spec.saltLen], c.txSalt) {
				return 0, errors.New("shadowsocks-2022 request salt mismatch in response")
			}
			firstLen := int(binary.BigEndian.Uint16(fixed[9+c.spec.saltLen:]))
			if firstLen > 0 {
				encChunk := make([]byte, firstLen+aead.Overhead())
				if _, err := io.ReadFull(c.Conn, encChunk); err != nil {
					return 0, err
				}
				pt, err := c.openChunk(encChunk)
				if err != nil {
					return 0, err
				}
				c.rxPlain.Write(pt)
				return c.rxPlain.Read(p)
			}
		}
	}

	tagLen := c.rxAEAD.Overhead()
	encLen := make([]byte, 2+tagLen)
	if _, err := io.ReadFull(c.Conn, encLen); err != nil {
		return 0, err
	}
	lenBytes, err := c.openChunk(encLen)
	if err != nil {
		return 0, err
	}
	chunkLen := int(binary.BigEndian.Uint16(lenBytes))
	if c.spec.kind == cipherClassicAEAD {
		chunkLen &= 0x3fff
	}
	encData := make([]byte, chunkLen+tagLen)
	if _, err := io.ReadFull(c.Conn, encData); err != nil {
		return 0, err
	}
	plain, err := c.openChunk(encData)
	if err != nil {
		return 0, err
	}
	c.rxPlain.Write(plain)
	return c.rxPlain.Read(p)
}

// DialUDP supports:
// 1. Official `sing-uot` v2 (`sp.v2.udp-over-tcp.arpa:0`) when tunneled over a TCP detour (e.g. ShadowTLS v1/v2/v3) or `udp_over_tcp: true`.
// 2. Native Shadowsocks AEAD & SIP022/SIP023 (AES & ChaCha20) UDP sockets when dialing directly without TCP detour.
func (o *Outbound) DialUDP(ctx context.Context) (common.UDPSession, error) {
	if o.detour != nil || o.cfg.UDPOverTCP {
		st, err := o.DialTCP(ctx, common.TargetAddr{
			Host: common.UoTV2MagicHost,
			Port: 0,
		})
		if err != nil {
			return nil, err
		}
		return common.NewUoTV2Session(st)
	}

	port := o.cfg.ServerPort
	if port <= 0 {
		port = 8388
	}
	var d net.Dialer
	uConn, err := d.DialContext(ctx, "udp", net.JoinHostPort(o.cfg.Server, strconv.Itoa(port)))
	if err != nil {
		return nil, err
	}
	sess := &ssNativeUDPSession{
		conn:      uConn,
		spec:      o.spec,
		pskList:   o.pskList,
		masterKey: o.masterKey,
	}
	if o.spec.kind == cipher2022BLAKE3 {
		var sidBuf [8]byte
		_, _ = rand.Read(sidBuf[:])
		sess.clientSessionID = binary.BigEndian.Uint64(sidBuf[:])
	}
	return sess, nil
}

type ssNativeUDPSession struct {
	conn            net.Conn
	spec            cipherSpec
	pskList         [][]byte
	masterKey       []byte
	clientSessionID uint64
	txPacketID      atomic.Uint64
	serverSessionID atomic.Uint64
	serverAEADMu    sync.Mutex
	serverAEAD      cipher.AEAD
}

func (u *ssNativeUDPSession) WriteTo(payload []byte, dst common.TargetAddr) error {
	addrBytes, err := dst.EncodeSOCKS5Addr()
	if err != nil {
		return err
	}
	if u.spec.kind == cipherClassicAEAD {
		salt := make([]byte, u.spec.saltLen)
		if _, err := io.ReadFull(rand.Reader, salt); err != nil {
			return err
		}
		subkey, err := deriveSubkey(u.spec, u.masterKey, salt)
		if err != nil {
			return err
		}
		aead, err := u.spec.newAEAD(subkey)
		if err != nil {
			return err
		}
		plain := make([]byte, len(addrBytes)+len(payload))
		copy(plain, addrBytes)
		copy(plain[len(addrBytes):], payload)
		nonce := make([]byte, aead.NonceSize())
		ct := aead.Seal(nil, nonce, plain, nil)
		pkt := make([]byte, len(salt)+len(ct))
		copy(pkt, salt)
		copy(pkt[len(salt):], ct)
		_, err = u.conn.Write(pkt)
		return err
	}

	// SIP022 / SIP023 UDP packet framing
	pid := u.txPacketID.Add(1) - 1
	body := make([]byte, 1+8+2+len(addrBytes)+len(payload))
	body[0] = 0x00 // HeaderTypeClient
	binary.BigEndian.PutUint64(body[1:9], uint64(time.Now().Unix()))
	binary.BigEndian.PutUint16(body[9:11], 0) // PaddingLen = 0
	copy(body[11:], addrBytes)
	copy(body[11+len(addrBytes):], payload)

	if u.spec.isChaCha {
		aead, err := chacha20poly1305.NewX(u.masterKey)
		if err != nil {
			return err
		}
		var nonce [24]byte
		_, _ = rand.Read(nonce[:])
		plain := make([]byte, 16+len(body))
		binary.BigEndian.PutUint64(plain[0:8], u.clientSessionID)
		binary.BigEndian.PutUint64(plain[8:16], pid)
		copy(plain[16:], body)
		ct := aead.Seal(nil, nonce[:], plain, nil)
		pkt := append(nonce[:], ct...)
		_, err = u.conn.Write(pkt)
		return err
	}

	// SIP022 AES-128/256-GCM separate header + EIH + session AEAD
	var sepHdr [16]byte
	binary.BigEndian.PutUint64(sepHdr[0:8], u.clientSessionID)
	binary.BigEndian.PutUint64(sepHdr[8:16], pid)

	firstBlock, err := aes.NewCipher(u.pskList[0])
	if err != nil {
		return err
	}
	var encHdr [16]byte
	firstBlock.Encrypt(encHdr[:], sepHdr[:])

	var eihOut []byte
	if len(u.pskList) > 1 {
		eihOut = make([]byte, 0, (len(u.pskList)-1)*16)
		for i := 0; i < len(u.pskList)-1; i++ {
			blk, err := aes.NewCipher(u.pskList[i])
			if err != nil {
				return err
			}
			hNext := deriveUserPSKHash16(u.pskList[i+1])
			var xored [16]byte
			for j := 0; j < 16; j++ {
				xored[j] = hNext[j] ^ encHdr[j]
			}
			var encEIH [16]byte
			blk.Encrypt(encEIH[:], xored[:])
			eihOut = append(eihOut, encEIH[:]...)
		}
	}

	subkey, err := deriveSubkey(u.spec, u.masterKey, sepHdr[0:8])
	if err != nil {
		return err
	}
	aead, err := u.spec.newAEAD(subkey)
	if err != nil {
		return err
	}
	ct := aead.Seal(nil, sepHdr[4:16], body, nil)

	pkt := make([]byte, 16+len(eihOut)+len(ct))
	copy(pkt[0:16], encHdr[:])
	if len(eihOut) > 0 {
		copy(pkt[16:16+len(eihOut)], eihOut)
	}
	copy(pkt[16+len(eihOut):], ct)
	_, err = u.conn.Write(pkt)
	return err
}

func (u *ssNativeUDPSession) ReadFrom() ([]byte, common.TargetAddr, error) {
	buf := make([]byte, 65535)
	for {
		n, err := u.conn.Read(buf)
		if err != nil {
			return nil, common.TargetAddr{}, err
		}
		pkt := buf[:n]
		if u.spec.kind == cipherClassicAEAD {
			if len(pkt) < u.spec.saltLen+16+7 {
				continue
			}
			salt := pkt[:u.spec.saltLen]
			subkey, err := deriveSubkey(u.spec, u.masterKey, salt)
			if err != nil {
				continue
			}
			aead, err := u.spec.newAEAD(subkey)
			if err != nil {
				continue
			}
			plain, err := aead.Open(nil, make([]byte, aead.NonceSize()), pkt[u.spec.saltLen:], nil)
			if err != nil {
				continue
			}
			r := bytes.NewReader(plain)
			src, _, err := common.ReadSOCKS5Addr(r)
			if err != nil {
				continue
			}
			out := make([]byte, r.Len())
			_, _ = io.ReadFull(r, out)
			return out, src, nil
		}

		// SIP022 UDP response
		var body []byte
		if u.spec.isChaCha {
			if len(pkt) < 24+16+19 {
				continue
			}
			aead, err := chacha20poly1305.NewX(u.masterKey)
			if err != nil {
				continue
			}
			plain, err := aead.Open(nil, pkt[:24], pkt[24:], nil)
			if err != nil || len(plain) < 16+19 {
				continue
			}
			body = plain[16:]
		} else {
			if len(pkt) < 16+16+19 {
				continue
			}
			blk, err := aes.NewCipher(u.masterKey)
			if err != nil {
				continue
			}
			var sepHdr [16]byte
			blk.Decrypt(sepHdr[:], pkt[:16])
			srvSID := binary.BigEndian.Uint64(sepHdr[0:8])

			u.serverAEADMu.Lock()
			if u.serverAEAD == nil || u.serverSessionID.Load() != srvSID {
				if subkey, sErr := deriveSubkey(u.spec, u.masterKey, sepHdr[0:8]); sErr == nil {
					if aead, aErr := u.spec.newAEAD(subkey); aErr == nil {
						u.serverAEAD = aead
						u.serverSessionID.Store(srvSID)
					}
				}
			}
			aead := u.serverAEAD
			u.serverAEADMu.Unlock()
			if aead == nil {
				continue
			}
			var oErr error
			body, oErr = aead.Open(nil, sepHdr[4:16], pkt[16:], nil)
			if oErr != nil || len(body) < 19 {
				continue
			}
		}

		if body[0] != 0x01 { // HeaderTypeServer
			continue
		}
		srvEpoch := int64(binary.BigEndian.Uint64(body[1:9]))
		if math.Abs(float64(time.Now().Unix()-srvEpoch)) > 30 {
			continue
		}
		if binary.BigEndian.Uint64(body[9:17]) != u.clientSessionID {
			continue
		}
		padLen := int(binary.BigEndian.Uint16(body[17:19]))
		if len(body) < 19+padLen {
			continue
		}
		r := bytes.NewReader(body[19+padLen:])
		src, _, err := common.ReadSOCKS5Addr(r)
		if err != nil {
			continue
		}
		out := make([]byte, r.Len())
		_, _ = io.ReadFull(r, out)
		return out, src, nil
	}
}

func (u *ssNativeUDPSession) Close() error {
	return u.conn.Close()
}

func (o *Outbound) Close() error {
	if o.detour != nil {
		return o.detour.Close()
	}
	return nil
}
