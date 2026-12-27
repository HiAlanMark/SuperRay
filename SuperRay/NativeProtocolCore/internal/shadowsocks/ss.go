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
	"net"
	"strconv"
	"strings"
	"sync"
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
}

type cipherKind int

const (
	cipherClassicAEAD cipherKind = iota
	cipher2022BLAKE3
)

type cipherSpec struct {
	kind    cipherKind
	keySize int
	saltLen int
	newAEAD func(key []byte) (cipher.AEAD, error)
}

func resolveCipher(method string) (cipherSpec, error) {
	switch strings.ToLower(strings.TrimSpace(method)) {
	case "aes-128-gcm", "aead_aes_128_gcm":
		return cipherSpec{kind: cipherClassicAEAD, keySize: 16, saltLen: 16, newAEAD: newAESGCM}, nil
	case "aes-256-gcm", "aead_aes_256_gcm":
		return cipherSpec{kind: cipherClassicAEAD, keySize: 32, saltLen: 32, newAEAD: newAESGCM}, nil
	case "chacha20-ietf-poly1305", "chacha20-poly1305", "aead_chacha20_poly1305":
		return cipherSpec{kind: cipherClassicAEAD, keySize: 32, saltLen: 32, newAEAD: chacha20poly1305.New}, nil
	case "xchacha20-ietf-poly1305", "xchacha20-poly1305", "aead_xchacha20_poly1305":
		return cipherSpec{kind: cipherClassicAEAD, keySize: 32, saltLen: 32, newAEAD: chacha20poly1305.NewX}, nil
	case "2022-blake3-aes-128-gcm":
		return cipherSpec{kind: cipher2022BLAKE3, keySize: 16, saltLen: 16, newAEAD: newAESGCM}, nil
	case "2022-blake3-aes-256-gcm":
		return cipherSpec{kind: cipher2022BLAKE3, keySize: 32, saltLen: 32, newAEAD: newAESGCM}, nil
	case "2022-blake3-chacha20-poly1305":
		return cipherSpec{kind: cipher2022BLAKE3, keySize: 32, saltLen: 32, newAEAD: chacha20poly1305.New}, nil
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

func parse2022PSK(password string, keySize int) ([]byte, error) {
	parts := strings.Split(strings.TrimSpace(password), ":")
	last := strings.TrimSpace(parts[len(parts)-1])
	decoded, err := base64.StdEncoding.DecodeString(last)
	if err != nil {
		decoded, err = base64.RawStdEncoding.DecodeString(last)
	}
	if err != nil {
		if len(last) == keySize {
			return []byte(last), nil
		}
		return nil, fmt.Errorf("shadowsocks-2022: password must be base64 PSK of %d bytes: %w", keySize, err)
	}
	if len(decoded) != keySize {
		return nil, fmt.Errorf("shadowsocks-2022: expected %d-byte PSK, got %d bytes", keySize, len(decoded))
	}
	return decoded, nil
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
	var mk []byte
	if spec.kind == cipher2022BLAKE3 {
		mk, err = parse2022PSK(cfg.Password, spec.keySize)
		if err != nil {
			return nil, err
		}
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
		padLen := 0
		if len(firstData) == 0 {
			padLen = 64
		}
		varHdr := make([]byte, len(c.pendingDst)+2+padLen+len(firstData))
		copy(varHdr, c.pendingDst)
		binary.BigEndian.PutUint16(varHdr[len(c.pendingDst):len(c.pendingDst)+2], uint16(padLen))
		copy(varHdr[len(c.pendingDst)+2+padLen:], firstData)

		var fixedHdr [11]byte
		fixedHdr[0] = 0x00 // HeaderTypeClientStream
		binary.BigEndian.PutUint64(fixedHdr[1:9], uint64(time.Now().Unix()))
		binary.BigEndian.PutUint16(fixedHdr[9:11], uint16(len(varHdr)))

		encFixed := c.sealChunk(fixedHdr[:])
		encVar := c.sealChunk(varHdr)

		wire := make([]byte, len(c.txSalt)+len(encFixed)+len(encVar))
		copy(wire, c.txSalt)
		copy(wire[len(c.txSalt):], encFixed)
		copy(wire[len(c.txSalt)+len(encFixed):], encVar)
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

func (o *Outbound) DialUDP(_ context.Context) (common.UDPSession, error) {
	return nil, common.ErrUDPNotSupported
}

func (o *Outbound) Close() error {
	if o.detour != nil {
		return o.detour.Close()
	}
	return nil
}
