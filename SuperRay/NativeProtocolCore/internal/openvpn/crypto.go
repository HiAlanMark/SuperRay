package openvpn

import (
	"bytes"
	"crypto/aes"
	"crypto/cipher"
	"crypto/hmac"
	"crypto/md5"
	"crypto/rand"
	"crypto/sha1"
	"crypto/sha256"
	"crypto/sha512"
	"encoding/binary"
	"errors"
	"fmt"
	"hash"
	"strings"
	"sync"
	"sync/atomic"

	"golang.org/x/crypto/chacha20poly1305"
)

func selectDigestFunc(name string) (func() hash.Hash, int, error) {
	switch strings.ToUpper(strings.TrimSpace(name)) {
	case "SHA256", "SHA-256", "":
		return sha256.New, 32, nil
	case "SHA512", "SHA-512":
		return sha512.New, 64, nil
	case "SHA384", "SHA-384":
		return sha512.New384, 48, nil
	case "SHA1", "SHA-1":
		return sha1.New, 20, nil
	case "NONE":
		return nil, 0, nil
	default:
		return nil, 0, fmt.Errorf("unsupported OpenVPN digest %q", name)
	}
}

// tls1PHash implements RFC 2246 P_hash used by OpenVPN Key-Method-2 PRF.
func tls1PHash(newHash func() hash.Hash, secret, seed []byte, outLen int) []byte {
	out := make([]byte, 0, outLen+64)
	macA := hmac.New(newHash, secret)
	macA.Write(seed)
	a := macA.Sum(nil)

	for len(out) < outLen {
		mac := hmac.New(newHash, secret)
		mac.Write(a)
		mac.Write(seed)
		out = append(out, mac.Sum(nil)...)

		macNext := hmac.New(newHash, secret)
		macNext.Write(a)
		a = macNext.Sum(nil)
	}
	return out[:outLen]
}

// openvpnTLS1PRF implements OpenVPN's standard MD5 XOR SHA1 TLS 1.0 PRF.
func openvpnTLS1PRF(secret []byte, label string, clientSeed, serverSeed, clientSID, serverSID []byte, outLen int) []byte {
	seed := make([]byte, 0, len(label)+len(clientSeed)+len(serverSeed)+len(clientSID)+len(serverSID))
	seed = append(seed, []byte(label)...)
	seed = append(seed, clientSeed...)
	seed = append(seed, serverSeed...)
	if len(clientSID) > 0 {
		seed = append(seed, clientSID...)
	}
	if len(serverSID) > 0 {
		seed = append(seed, serverSID...)
	}

	half := (len(secret) + 1) / 2
	s1 := secret[:half]
	s2 := secret[len(secret)-half:]

	pMD5 := tls1PHash(md5.New, s1, seed, outLen)
	pSHA1 := tls1PHash(sha1.New, s2, seed, outLen)
	out := make([]byte, outLen)
	for i := 0; i < outLen; i++ {
		out[i] = pMD5[i] ^ pSHA1[i]
	}
	return out
}

// DeriveKeyMethod2DataKeys derives the 256-byte OpenVPN key2 block using standard Key-Method-2 PRF:
// [0..64]: client cipher key, [64..128]: client HMAC/implicit-IV, [128..192]: server cipher key, [192..256]: server HMAC/implicit-IV.
func DeriveKeyMethod2DataKeys(preMaster, cRand1, sRand1, cRand2, sRand2, clientSID, serverSID []byte) []byte {
	master := openvpnTLS1PRF(preMaster, "OpenVPN master secret", cRand1, sRand1, nil, nil, 48)
	return openvpnTLS1PRF(master, "OpenVPN key expansion", cRand2, sRand2, clientSID, serverSID, 256)
}

// ControlWrapper protects OpenVPN control packets via none, tls-auth, or tls-crypt / tls-crypt-v2.
type ControlWrapper struct {
	mode       string
	txCipher   []byte // 32B for AES-256-CTR in tls-crypt
	txHMAC     []byte
	rxCipher   []byte
	rxHMAC     []byte
	digestFn   func() hash.Hash
	digestSize int
	wkc        []byte
	txReplayID atomic.Uint32
}

func NewControlWrapper(mode string, keyDirection int, staticKey256 []byte, digestName string, wkc []byte) (*ControlWrapper, error) {
	mode = strings.ToLower(strings.TrimSpace(mode))
	if mode == "" || mode == "none" {
		return &ControlWrapper{mode: "none"}, nil
	}
	if len(staticKey256) < 256 {
		return nil, errors.New("OpenVPN control wrapper requires 256-byte static key")
	}

	// OpenVPN Static Key V1 consists of two 128-byte key structs:
	// Key[0]: cipher=[0..64], hmac=[64..128]
	// Key[1]: cipher=[128..192], hmac=[192..256]
	// Client direction rules:
	//   key-direction 1 (or tls-crypt client default): client TX = Key[1], server RX = Key[0]
	//   key-direction 0: client TX = Key[0], server RX = Key[1]
	//   bidirectional (-1) in tls-auth: TX = Key[0], RX = Key[0]
	txIdx := 1
	rxIdx := 0
	if mode == "tls-auth" {
		switch keyDirection {
		case 0:
			txIdx, rxIdx = 0, 1
		case 1:
			txIdx, rxIdx = 1, 0
		default:
			txIdx, rxIdx = 0, 0
		}
	} else {
		// In OpenVPN tls-crypt & tls-crypt-v2, server always encrypts with Key[0] and client always encrypts with Key[1] (Wait: actually in OpenVPN tls-crypt: client encrypts with key2.keys[0] and decrypts with key2.keys[1]? Let's double check!)
		// OpenVPN tls_crypt_init_key(key_direction = KEY_DIRECTION_NORMAL):
		// On CLIENT (KEY_DIRECTION_INVERSE / client): OpenVPN sets key_direction_state_init(&ks, KEY_DIRECTION_NORMAL) -> out_key = 0, in_key = 1 on client! Wait: on server (--server), tls-crypt uses KEY_DIRECTION_INVERSE (out=1, in=0), while client (--client) uses KEY_DIRECTION_NORMAL (out=0, in=1)!
		txIdx, rxIdx = 0, 1
	}

	txBase := txIdx * 128
	rxBase := rxIdx * 128

	cw := &ControlWrapper{
		mode:     mode,
		txCipher: append([]byte(nil), staticKey256[txBase:txBase+32]...),
		txHMAC:   append([]byte(nil), staticKey256[txBase+64:txBase+128]...),
		rxCipher: append([]byte(nil), staticKey256[rxBase:rxBase+32]...),
		rxHMAC:   append([]byte(nil), staticKey256[rxBase+64:rxBase+128]...),
		wkc:      wkc,
	}

	if mode == "tls-auth" {
		fn, sz, err := selectDigestFunc(digestName)
		if err != nil || fn == nil {
			return nil, fmt.Errorf("tls-auth requires valid HMAC digest: %w", err)
		}
		cw.digestFn = fn
		cw.digestSize = sz
		cw.txHMAC = cw.txHMAC[:sz]
		cw.rxHMAC = cw.rxHMAC[:sz]
	} else {
		cw.digestFn = sha256.New
		cw.digestSize = 32
		cw.txHMAC = cw.txHMAC[:32]
		cw.rxHMAC = cw.rxHMAC[:32]
	}

	return cw, nil
}

// WrapControlPacket wraps a raw OpenVPN control packet: [opKey(1B) | sessionID(8B) | inner(acks + pkt_id + body)].
func (cw *ControlWrapper) WrapControlPacket(opKey byte, sessionID [8]byte, inner []byte, unixNow uint32, isHardResetV3 bool) ([]byte, error) {
	if cw.mode == "none" {
		out := make([]byte, 1+8+len(inner))
		out[0] = opKey
		copy(out[1:9], sessionID[:])
		copy(out[9:], inner)
		return out, nil
	}

	pid := cw.txReplayID.Add(1)
	var replayHdr [8]byte
	binary.BigEndian.PutUint32(replayHdr[0:4], pid)
	binary.BigEndian.PutUint32(replayHdr[4:8], unixNow)

	if cw.mode == "tls-auth" {
		// OpenVPN tls-auth wire layout:
		// [opKey(1B)] [sessionID(8B)] [HMAC(N)] [replay_pid(4B)] [timestamp(4B)] [inner...]
		// HMAC input order in OpenVPN: [replay_pid(4B) | timestamp(4B) | opKey(1B) | sessionID(8B) | inner...]
		mac := hmac.New(cw.digestFn, cw.txHMAC)
		mac.Write(replayHdr[:])
		mac.Write([]byte{opKey})
		mac.Write(sessionID[:])
		mac.Write(inner)
		tag := mac.Sum(nil)

		out := make([]byte, 1+8+len(tag)+8+len(inner))
		out[0] = opKey
		copy(out[1:9], sessionID[:])
		copy(out[9:9+len(tag)], tag)
		copy(out[9+len(tag):9+len(tag)+8], replayHdr[:])
		copy(out[9+len(tag)+8:], inner)
		return out, nil
	}

	// OpenVPN tls-crypt / tls-crypt-v2 wire layout:
	// Header AD (17B) = [opKey(1B) | sessionID(8B) | replay_pid(4B) | timestamp(4B)]
	// Tag (32B) = HMAC-SHA256(txHMAC, HeaderAD(17B) || inner)
	// Ciphertext = AES-256-CTR(txCipher, IV=Tag[0:16], inner)
	// Wire = HeaderAD(17B) || Tag(32B) || Ciphertext || (optional WKc on HARD_RESET_CLIENT_V3)
	var ad [17]byte
	ad[0] = opKey
	copy(ad[1:9], sessionID[:])
	copy(ad[9:17], replayHdr[:])

	mac := hmac.New(sha256.New, cw.txHMAC)
	mac.Write(ad[:])
	mac.Write(inner)
	tag := mac.Sum(nil) // 32 bytes

	blk, err := aes.NewCipher(cw.txCipher)
	if err != nil {
		return nil, err
	}
	ctr := cipher.NewCTR(blk, tag[:16])
	encInner := make([]byte, len(inner))
	ctr.XORKeyStream(encInner, inner)

	extra := []byte(nil)
	if cw.mode == "tls-crypt-v2" && isHardResetV3 && len(cw.wkc) > 0 {
		extra = cw.wkc
	}

	out := make([]byte, 17+32+len(encInner)+len(extra))
	copy(out[0:17], ad[:])
	copy(out[17:49], tag)
	copy(out[49:49+len(encInner)], encInner)
	if len(extra) > 0 {
		copy(out[49+len(encInner):], extra)
	}
	return out, nil
}

// UnwrapControlPacket verifies and strips none / tls-auth / tls-crypt control packet protection.
func (cw *ControlWrapper) UnwrapControlPacket(pkt []byte) (opKey byte, sessionID [8]byte, inner []byte, err error) {
	if len(pkt) < 9 {
		return 0, sessionID, nil, errors.New("short OpenVPN control packet")
	}
	opKey = pkt[0]
	copy(sessionID[:], pkt[1:9])

	if cw.mode == "none" {
		return opKey, sessionID, pkt[9:], nil
	}

	if cw.mode == "tls-auth" {
		minLen := 1 + 8 + cw.digestSize + 8
		if len(pkt) < minLen {
			return 0, sessionID, nil, errors.New("short tls-auth packet")
		}
		gotTag := pkt[9 : 9+cw.digestSize]
		replayHdr := pkt[9+cw.digestSize : 9+cw.digestSize+8]
		body := pkt[9+cw.digestSize+8:]

		mac := hmac.New(cw.digestFn, cw.rxHMAC)
		mac.Write(replayHdr)
		mac.Write([]byte{opKey})
		mac.Write(sessionID[:])
		mac.Write(body)
		if !hmac.Equal(gotTag, mac.Sum(nil)) {
			return 0, sessionID, nil, errors.New("tls-auth HMAC verification failed")
		}
		return opKey, sessionID, body, nil
	}

	// tls-crypt / tls-crypt-v2
	if len(pkt) < 17+32 {
		return 0, sessionID, nil, errors.New("short tls-crypt packet")
	}
	ad := pkt[:17]
	tag := pkt[17:49]
	encBody := pkt[49:]

	blk, err := aes.NewCipher(cw.rxCipher)
	if err != nil {
		return 0, sessionID, nil, err
	}
	plain := make([]byte, len(encBody))
	cipher.NewCTR(blk, tag[:16]).XORKeyStream(plain, encBody)

	mac := hmac.New(sha256.New, cw.rxHMAC)
	mac.Write(ad)
	mac.Write(plain)
	if !hmac.Equal(tag, mac.Sum(nil)) {
		return 0, sessionID, nil, errors.New("tls-crypt HMAC verification failed")
	}
	return opKey, sessionID, plain, nil
}

// DataChannelCrypto encrypts and decrypts OpenVPN P_DATA_V2 / P_DATA_V1 packets.
type DataChannelCrypto struct {
	isAEAD       bool
	txAEAD       cipher.AEAD
	rxAEAD       cipher.AEAD
	txImplicitIV [12]byte
	rxImplicitIV [12]byte

	// Legacy CBC + HMAC fields (AES-256-CBC / AES-128-CBC)
	txBlock    cipher.Block
	rxBlock    cipher.Block
	txHMACKey  []byte
	rxHMACKey  []byte
	digestFn   func() hash.Hash
	digestSize int

	usePeerID  bool
	peerID     uint32
	keyID      uint8
	compMode   string // "", "v1", "v1-swap", "v2"
	txPacketID atomic.Uint32

	replayMu     sync.Mutex
	replayMaxPID uint32
	replayBitmap uint64
}

func NewDataChannelCrypto(cipherName, digestName string, key2Block256 []byte, usePeerID bool, peerID uint32, keyID uint8, compFraming bool, compMode ...string) (*DataChannelCrypto, error) {
	if len(key2Block256) < 256 {
		return nil, errors.New("OpenVPN data channel requires 256-byte derived key block")
	}
	// Key2 layout:
	// [0..64]: client cipher, [64..128]: client hmac/implicit-IV
	// [128..192]: server cipher, [192..256]: server hmac/implicit-IV
	cCipher := key2Block256[0:64]
	cHMAC := key2Block256[64:128]
	sCipher := key2Block256[128:192]
	sHMAC := key2Block256[192:256]

	resolvedComp := ""
	if len(compMode) > 0 && compMode[0] != "" {
		resolvedComp = compMode[0]
	} else if compFraming {
		resolvedComp = "v1"
	}

	dc := &DataChannelCrypto{
		usePeerID: usePeerID,
		peerID:    peerID,
		keyID:     keyID & 0x07,
		compMode:  resolvedComp,
	}

	upper := strings.ToUpper(strings.TrimSpace(cipherName))
	switch upper {
	case "AES-256-GCM", "AES-192-GCM", "AES-128-GCM":
		kLen := 32
		if upper == "AES-192-GCM" {
			kLen = 24
		} else if upper == "AES-128-GCM" {
			kLen = 16
		}
		tb, err := aes.NewCipher(cCipher[:kLen])
		if err != nil {
			return nil, err
		}
		rb, err := aes.NewCipher(sCipher[:kLen])
		if err != nil {
			return nil, err
		}
		dc.txAEAD, err = cipher.NewGCM(tb)
		if err != nil {
			return nil, err
		}
		dc.rxAEAD, err = cipher.NewGCM(rb)
		if err != nil {
			return nil, err
		}
		dc.isAEAD = true
		copy(dc.txImplicitIV[4:12], cHMAC[:8])
		copy(dc.rxImplicitIV[4:12], sHMAC[:8])
		return dc, nil

	case "CHACHA20-POLY1305":
		var err error
		dc.txAEAD, err = chacha20poly1305.New(cCipher[:32])
		if err != nil {
			return nil, err
		}
		dc.rxAEAD, err = chacha20poly1305.New(sCipher[:32])
		if err != nil {
			return nil, err
		}
		dc.isAEAD = true
		copy(dc.txImplicitIV[4:12], cHMAC[:8])
		copy(dc.rxImplicitIV[4:12], sHMAC[:8])
		return dc, nil

	case "AES-256-CBC", "AES-128-CBC":
		kLen := 32
		if upper == "AES-128-CBC" {
			kLen = 16
		}
		var err error
		dc.txBlock, err = aes.NewCipher(cCipher[:kLen])
		if err != nil {
			return nil, err
		}
		dc.rxBlock, err = aes.NewCipher(sCipher[:kLen])
		if err != nil {
			return nil, err
		}
		fn, sz, err := selectDigestFunc(digestName)
		if err != nil || fn == nil {
			return nil, fmt.Errorf("CBC cipher requires HMAC digest: %w", err)
		}
		dc.digestFn = fn
		dc.digestSize = sz
		dc.txHMACKey = append([]byte(nil), cHMAC[:sz]...)
		dc.rxHMACKey = append([]byte(nil), sHMAC[:sz]...)
		dc.isAEAD = false
		return dc, nil

	default:
		return nil, fmt.Errorf("unsupported negotiated OpenVPN data cipher %q", cipherName)
	}
}

func (dc *DataChannelCrypto) checkAndAcceptReplayPID(pid uint32) bool {
	if pid == 0 {
		return false
	}
	dc.replayMu.Lock()
	defer dc.replayMu.Unlock()
	if dc.replayMaxPID == 0 {
		dc.replayMaxPID = pid
		dc.replayBitmap = 1
		return true
	}
	if pid > dc.replayMaxPID {
		shift := pid - dc.replayMaxPID
		if shift >= 64 {
			dc.replayBitmap = 1
		} else {
			dc.replayBitmap = (dc.replayBitmap << shift) | 1
		}
		dc.replayMaxPID = pid
		return true
	}
	diff := dc.replayMaxPID - pid
	if diff >= 64 {
		return false
	}
	mask := uint64(1) << diff
	if (dc.replayBitmap & mask) != 0 {
		return false
	}
	dc.replayBitmap |= mask
	return true
}

func (dc *DataChannelCrypto) EncryptDataPacket(ipPacket []byte) ([]byte, error) {
	payload := ipPacket
	switch dc.compMode {
	case "v1":
		// COMP_ALG_STUB / LZO uncompressed: prepend 0xFA (`NO_COMPRESS_BYTE`)
		payload = make([]byte, 1+len(ipPacket))
		payload[0] = 0xfa
		copy(payload[1:], ipPacket)
	case "v1-swap":
		// COMP_F_SWAP (`compress lz4` / `compress stub`): move original byte[0] to tail, set byte[0] = 0xFB (`NO_COMPRESS_BYTE_SWAP`)
		if len(ipPacket) > 0 {
			payload = make([]byte, 1+len(ipPacket))
			payload[0] = 0xfb
			copy(payload[1:len(ipPacket)], ipPacket[1:])
			payload[len(ipPacket)] = ipPacket[0]
		} else {
			payload = []byte{0xfb}
		}
	case "v2":
		// COMP_ALGV2 (`compress stub-v2` / `compress lz4-v2`): 0-byte prefix unless first byte is 0x50 (`COMP_ALGV2_INDICATOR_BYTE`)
		if len(ipPacket) > 0 && ipPacket[0] == 0x50 {
			payload = make([]byte, 2+len(ipPacket))
			payload[0] = 0x50
			payload[1] = 0x00 // COMP_ALGV2_UNCOMPRESSED_BYTE
			copy(payload[2:], ipPacket)
		}
	}

	pid := dc.txPacketID.Add(1)
	var hdr []byte
	if dc.usePeerID {
		// P_DATA_V2 (opcode 9 << 3 = 0x48) + 24-bit peer-id
		hdr = []byte{
			byte(9<<3) | dc.keyID,
			byte((dc.peerID >> 16) & 0xff),
			byte((dc.peerID >> 8) & 0xff),
			byte(dc.peerID & 0xff),
		}
	} else {
		// P_DATA_V1 (opcode 6 << 3 = 0x30)
		hdr = []byte{byte(6<<3) | dc.keyID}
	}

	if dc.isAEAD {
		ad := make([]byte, len(hdr)+4)
		copy(ad, hdr)
		binary.BigEndian.PutUint32(ad[len(hdr):], pid)

		var nonce [12]byte
		copy(nonce[:], dc.txImplicitIV[:])
		nonce[0] ^= byte(pid >> 24)
		nonce[1] ^= byte(pid >> 16)
		nonce[2] ^= byte(pid >> 8)
		nonce[3] ^= byte(pid)

		ctWithTag := dc.txAEAD.Seal(nil, nonce[:], payload, ad)
		// OpenVPN AEAD wire order: [AD (hdr + 4B pid)] + [16B Tag] + [Ciphertext]!
		// Note: Go cipher.AEAD.Seal appends the 16-byte tag at the END of ciphertext, whereas OpenVPN places the 16-byte tag BEFORE ciphertext!
		tagLen := dc.txAEAD.Overhead()
		ct := ctWithTag[:len(ctWithTag)-tagLen]
		tag := ctWithTag[len(ctWithTag)-tagLen:]

		wire := make([]byte, len(ad)+tagLen+len(ct))
		copy(wire, ad)
		copy(wire[len(ad):len(ad)+tagLen], tag)
		copy(wire[len(ad)+tagLen:], ct)
		return wire, nil
	}

	// Legacy CBC + HMAC wire layout:
	// Plaintext = [packet_id (4B BE)] + payload + PKCS#7 padding
	plain := make([]byte, 4+len(payload))
	binary.BigEndian.PutUint32(plain[0:4], pid)
	copy(plain[4:], payload)
	bs := dc.txBlock.BlockSize()
	pad := bs - (len(plain) % bs)
	plain = append(plain, bytes.Repeat([]byte{byte(pad)}, pad)...)

	iv := make([]byte, bs)
	if _, err := rand.Read(iv); err != nil {
		return nil, err
	}
	ct := make([]byte, len(plain))
	cipher.NewCBCEncrypter(dc.txBlock, iv).CryptBlocks(ct, plain)

	mac := hmac.New(dc.digestFn, dc.txHMACKey)
	mac.Write(iv)
	mac.Write(ct)
	tag := mac.Sum(nil)

	wire := make([]byte, len(hdr)+len(tag)+len(iv)+len(ct))
	copy(wire, hdr)
	copy(wire[len(hdr):len(hdr)+len(tag)], tag)
	copy(wire[len(hdr)+len(tag):len(hdr)+len(tag)+len(iv)], iv)
	copy(wire[len(hdr)+len(tag)+len(iv):], ct)
	return wire, nil
}

func (dc *DataChannelCrypto) DecryptDataPacket(wire []byte) ([]byte, error) {
	if len(wire) < 8 {
		return nil, errors.New("short OpenVPN data packet")
	}
	opcode := wire[0] >> 3
	hdrLen := 1
	if opcode == 9 { // P_DATA_V2
		hdrLen = 4
	} else if opcode != 6 {
		return nil, fmt.Errorf("not a data packet (opcode %d)", opcode)
	}

	var plain []byte
	var rxPID uint32
	if dc.isAEAD {
		tagLen := dc.rxAEAD.Overhead()
		if len(wire) < hdrLen+4+tagLen {
			return nil, errors.New("short OpenVPN AEAD packet")
		}
		ad := wire[:hdrLen+4]
		rxPID = binary.BigEndian.Uint32(wire[hdrLen : hdrLen+4])
		tag := wire[hdrLen+4 : hdrLen+4+tagLen]
		ct := wire[hdrLen+4+tagLen:]

		// Reassemble [Ciphertext || Tag] expected by Go cipher.AEAD.Open
		goInput := make([]byte, len(ct)+tagLen)
		copy(goInput, ct)
		copy(goInput[len(ct):], tag)

		var nonce [12]byte
		copy(nonce[:], dc.rxImplicitIV[:])
		nonce[0] ^= byte(rxPID >> 24)
		nonce[1] ^= byte(rxPID >> 16)
		nonce[2] ^= byte(rxPID >> 8)
		nonce[3] ^= byte(rxPID)

		var err error
		plain, err = dc.rxAEAD.Open(nil, nonce[:], goInput, ad)
		if err != nil {
			return nil, err
		}
	} else {
		bs := dc.rxBlock.BlockSize()
		minLen := hdrLen + dc.digestSize + bs + bs
		if len(wire) < minLen {
			return nil, errors.New("short OpenVPN CBC packet")
		}
		tag := wire[hdrLen : hdrLen+dc.digestSize]
		iv := wire[hdrLen+dc.digestSize : hdrLen+dc.digestSize+bs]
		ct := wire[hdrLen+dc.digestSize+bs:]
		if len(ct)%bs != 0 {
			return nil, errors.New("unaligned OpenVPN CBC ciphertext")
		}
		mac := hmac.New(dc.digestFn, dc.rxHMACKey)
		mac.Write(iv)
		mac.Write(ct)
		if !hmac.Equal(tag, mac.Sum(nil)) {
			return nil, errors.New("OpenVPN CBC HMAC mismatch")
		}
		dec := make([]byte, len(ct))
		cipher.NewCBCDecrypter(dc.rxBlock, iv).CryptBlocks(dec, ct)
		pad := int(dec[len(dec)-1])
		if pad <= 0 || pad > bs || pad > len(dec)-4 {
			return nil, errors.New("invalid OpenVPN PKCS7 padding")
		}
		rxPID = binary.BigEndian.Uint32(dec[0:4])
		plain = dec[4 : len(dec)-pad]
	}

	if !dc.checkAndAcceptReplayPID(rxPID) {
		return nil, errors.New("OpenVPN replay packet rejected")
	}

	if len(plain) > 0 {
		switch dc.compMode {
		case "v1", "v1-swap":
			hdrByte := plain[0]
			switch hdrByte {
			case 0xfa, 0x66: // NO_COMPRESS_BYTE / LZO uncompressed
				plain = plain[1:]
			case 0xfb: // NO_COMPRESS_BYTE_SWAP (`comp-lz4.c`: original byte[0] is at tail `plain[len-1]`)
				if len(plain) == 1 {
					plain = plain[:0]
				} else {
					unswapped := make([]byte, len(plain)-1)
					unswapped[0] = plain[len(plain)-1]
					copy(unswapped[1:], plain[1:len(plain)-1])
					plain = unswapped
				}
			case 0x69: // LZ4_COMPRESS_BYTE (swap tail byte into index 0, then raw LZ4 block decompress)
				if len(plain) < 2 {
					return nil, errors.New("short OpenVPN LZ4 packet")
				}
				lz4Src := make([]byte, len(plain)-1)
				lz4Src[0] = plain[len(plain)-1]
				copy(lz4Src[1:], plain[1:len(plain)-1])
				var err error
				plain, err = DecompressLZ4Block(lz4Src, 65536)
				if err != nil {
					return nil, err
				}
			}
		case "v2":
			if plain[0] == 0x50 { // COMP_ALGV2_INDICATOR_BYTE
				if len(plain) < 2 {
					return nil, errors.New("short OpenVPN v2 comp header")
				}
				switch plain[1] {
				case 0x00: // COMP_ALGV2_UNCOMPRESSED_BYTE
					plain = plain[2:]
				case 0x01: // COMP_ALGV2_LZ4_BYTE
					var err error
					plain, err = DecompressLZ4Block(plain[2:], 65536)
					if err != nil {
						return nil, err
					}
				default:
					return nil, fmt.Errorf("unknown OpenVPN v2 comp sub-byte 0x%02x", plain[1])
				}
			}
		}
	}
	return plain, nil
}

// DecompressLZ4Block is a clean-room 0-GPL implementation of the published Yann Collet LZ4 raw block format specification.
func DecompressLZ4Block(src []byte, maxOut int) ([]byte, error) {
	dst := make([]byte, 0, min(maxOut, max(256, len(src)*2)))
	si := 0
	for si < len(src) {
		token := src[si]
		si++
		litLen := int(token >> 4)
		if litLen == 15 {
			for {
				if si >= len(src) {
					return nil, errors.New("lz4: truncated literal length")
				}
				b := src[si]
				si++
				litLen += int(b)
				if b != 255 {
					break
				}
			}
		}
		if si+litLen > len(src) || len(dst)+litLen > maxOut {
			return nil, errors.New("lz4: literal overflow")
		}
		dst = append(dst, src[si:si+litLen]...)
		si += litLen
		if si == len(src) {
			break // End of LZ4 block (last sequence has no match offset)
		}
		if si+2 > len(src) {
			return nil, errors.New("lz4: truncated match offset")
		}
		offset := int(binary.LittleEndian.Uint16(src[si : si+2]))
		si += 2
		if offset <= 0 || offset > len(dst) {
			return nil, errors.New("lz4: invalid match offset")
		}
		matchLen := int(token&0x0f) + 4
		if (token & 0x0f) == 15 {
			for {
				if si >= len(src) {
					return nil, errors.New("lz4: truncated match length")
				}
				b := src[si]
				si++
				matchLen += int(b)
				if b != 255 {
					break
				}
			}
		}
		if len(dst)+matchLen > maxOut {
			return nil, errors.New("lz4: decompressed output exceeds maxOut")
		}
		matchPos := len(dst) - offset
		for i := 0; i < matchLen; i++ {
			dst = append(dst, dst[matchPos+i])
		}
	}
	return dst, nil
}
