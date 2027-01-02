package common

import (
	"encoding/binary"
	"fmt"
	"io"
	"net"
	"sync"
)

const UoTV2MagicHost = "sp.v2.udp-over-tcp.arpa"

// NewUoTV2Session wraps a dialed stream targeting `sp.v2.udp-over-tcp.arpa:0` with the official
// `sing-uot` v2 request header: `[IsConnect=0 (1B) | Destination=0.0.0.0:0 in RFC 1928 SOCKS5 format (7B)]` (8 bytes total).
func NewUoTV2Session(stream net.Conn) (UDPSession, error) {
	// Official sing-uot v2 non-connect Request header:
	// Byte 0: IsConnect = 0x00 (false)
	// Bytes 1..7: SocksaddrSerializer(0.0.0.0:0) = [ATYP_IPv4(0x01), 0, 0, 0, 0, PortHi(0), PortLo(0)]
	reqHdr := [8]byte{0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00}
	if _, err := stream.Write(reqHdr[:]); err != nil {
		_ = stream.Close()
		return nil, err
	}
	return &uotV2Session{conn: stream}, nil
}

// ReadUoTV2Request parses the initial 8+ byte `sing-uot` v2 Request header (`[IsConnect (1B) | RFC1928 SOCKS5 Addr]`).
func ReadUoTV2Request(r io.Reader) (bool, TargetAddr, error) {
	var flag [1]byte
	if _, err := io.ReadFull(r, flag[:]); err != nil {
		return false, TargetAddr{}, err
	}
	dst, _, err := ReadSOCKS5Addr(r)
	if err != nil {
		return false, TargetAddr{}, err
	}
	return flag[0] != 0, dst, nil
}

// EncodeUoTAddr encodes TargetAddr using `sing-uot` AddrParser layout (`0x00`=IPv4, `0x01`=IPv6, `0x02`=Domain).
func EncodeUoTAddr(a TargetAddr) ([]byte, error) {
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
		return nil, fmt.Errorf("uot v2: invalid domain %q", a.Host)
	}
	b := make([]byte, 1+1+len(a.Host)+2)
	b[0] = 0x02
	b[1] = byte(len(a.Host))
	copy(b[2:2+len(a.Host)], a.Host)
	binary.BigEndian.PutUint16(b[2+len(a.Host):], a.Port)
	return b, nil
}

// DecodeUoTAddr decodes a `sing-uot` AddrParser address (`0x00`=IPv4, `0x01`=IPv6, `0x02`=Domain).
func DecodeUoTAddr(r io.Reader) (TargetAddr, error) {
	var atyp [1]byte
	if _, err := io.ReadFull(r, atyp[:]); err != nil {
		return TargetAddr{}, err
	}
	switch atyp[0] {
	case 0x00: // IPv4
		var b [6]byte
		if _, err := io.ReadFull(r, b[:]); err != nil {
			return TargetAddr{}, err
		}
		ip := net.IP(append([]byte(nil), b[0:4]...))
		return TargetAddr{Host: ip.String(), IP: ip, Port: binary.BigEndian.Uint16(b[4:6])}, nil
	case 0x01: // IPv6
		var b [18]byte
		if _, err := io.ReadFull(r, b[:]); err != nil {
			return TargetAddr{}, err
		}
		ip := net.IP(append([]byte(nil), b[0:16]...))
		return TargetAddr{Host: ip.String(), IP: ip, Port: binary.BigEndian.Uint16(b[16:18])}, nil
	case 0x02: // Domain
		var lb [1]byte
		if _, err := io.ReadFull(r, lb[:]); err != nil {
			return TargetAddr{}, err
		}
		n := int(lb[0])
		b := make([]byte, n+2)
		if _, err := io.ReadFull(r, b); err != nil {
			return TargetAddr{}, err
		}
		h := string(b[:n])
		return TargetAddr{Host: h, IP: net.ParseIP(h), Port: binary.BigEndian.Uint16(b[n : n+2])}, nil
	default:
		return TargetAddr{}, fmt.Errorf("uot v2: unknown atyp 0x%02x", atyp[0])
	}
}

func WriteUoTV2Packet(w io.Writer, payload []byte, addr TargetAddr) error {
	ab, err := EncodeUoTAddr(addr)
	if err != nil {
		return err
	}
	frame := make([]byte, len(ab)+2+len(payload))
	copy(frame, ab)
	binary.BigEndian.PutUint16(frame[len(ab):len(ab)+2], uint16(len(payload)))
	copy(frame[len(ab)+2:], payload)
	_, err = w.Write(frame)
	return err
}

func ReadUoTV2Packet(r io.Reader) ([]byte, TargetAddr, error) {
	addr, err := DecodeUoTAddr(r)
	if err != nil {
		return nil, TargetAddr{}, err
	}
	var lb [2]byte
	if _, err := io.ReadFull(r, lb[:]); err != nil {
		return nil, TargetAddr{}, err
	}
	data := make([]byte, int(binary.BigEndian.Uint16(lb[:])))
	if _, err := io.ReadFull(r, data); err != nil {
		return nil, TargetAddr{}, err
	}
	return data, addr, nil
}

type uotV2Session struct {
	conn    net.Conn
	writeMu sync.Mutex
	readMu  sync.Mutex
}

func (u *uotV2Session) WriteTo(payload []byte, dst TargetAddr) error {
	u.writeMu.Lock()
	defer u.writeMu.Unlock()
	return WriteUoTV2Packet(u.conn, payload, dst)
}

func (u *uotV2Session) ReadFrom() ([]byte, TargetAddr, error) {
	u.readMu.Lock()
	defer u.readMu.Unlock()
	return ReadUoTV2Packet(u.conn)
}

func (u *uotV2Session) Close() error {
	return u.conn.Close()
}
