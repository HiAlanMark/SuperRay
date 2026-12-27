package common

import (
	"context"
	"encoding/binary"
	"errors"
	"fmt"
	"io"
	"net"
	"strconv"
)

// TargetAddr represents a proxy destination (IPv4, IPv6, or FQDN + Port).
type TargetAddr struct {
	Host string
	IP   net.IP // optional parsed IP; if nil, Host is treated as FQDN
	Port uint16
}

func ParseHostPort(addr string) (TargetAddr, error) {
	host, portStr, err := net.SplitHostPort(addr)
	if err != nil {
		return TargetAddr{}, err
	}
	p, err := strconv.Atoi(portStr)
	if err != nil || p < 0 || p > 65535 {
		return TargetAddr{}, fmt.Errorf("invalid port: %s", portStr)
	}
	ip := net.ParseIP(host)
	return TargetAddr{
		Host: host,
		IP:   ip,
		Port: uint16(p),
	}, nil
}

func (a TargetAddr) String() string {
	h := a.Host
	if h == "" && a.IP != nil {
		h = a.IP.String()
	}
	return net.JoinHostPort(h, strconv.Itoa(int(a.Port)))
}

// EncodeSOCKS5Addr encodes TargetAddr in RFC 1928 format: [ATYP | ADDR | PORT(2B BE)].
func (a TargetAddr) EncodeSOCKS5Addr() ([]byte, error) {
	ip := a.IP
	if ip == nil && a.Host != "" {
		ip = net.ParseIP(a.Host)
	}
	if ip != nil {
		if ip4 := ip.To4(); ip4 != nil {
			buf := make([]byte, 1+4+2)
			buf[0] = 0x01
			copy(buf[1:5], ip4)
			binary.BigEndian.PutUint16(buf[5:7], a.Port)
			return buf, nil
		}
		if ip6 := ip.To16(); ip6 != nil {
			buf := make([]byte, 1+16+2)
			buf[0] = 0x04
			copy(buf[1:17], ip6)
			binary.BigEndian.PutUint16(buf[17:19], a.Port)
			return buf, nil
		}
	}
	if len(a.Host) == 0 || len(a.Host) > 255 {
		return nil, fmt.Errorf("invalid domain length: %d", len(a.Host))
	}
	buf := make([]byte, 1+1+len(a.Host)+2)
	buf[0] = 0x03
	buf[1] = byte(len(a.Host))
	copy(buf[2:2+len(a.Host)], a.Host)
	binary.BigEndian.PutUint16(buf[2+len(a.Host):], a.Port)
	return buf, nil
}

// ReadSOCKS5Addr reads an RFC 1928 [ATYP | ADDR | PORT(2B BE)] from r.
func ReadSOCKS5Addr(r io.Reader) (TargetAddr, []byte, error) {
	var hdr [1]byte
	if _, err := io.ReadFull(r, hdr[:]); err != nil {
		return TargetAddr{}, nil, err
	}
	raw := []byte{hdr[0]}
	var out TargetAddr
	switch hdr[0] {
	case 0x01:
		var b [6]byte
		if _, err := io.ReadFull(r, b[:]); err != nil {
			return TargetAddr{}, nil, err
		}
		raw = append(raw, b[:]...)
		ip := net.IP(append([]byte(nil), b[0:4]...))
		out = TargetAddr{Host: ip.String(), IP: ip, Port: binary.BigEndian.Uint16(b[4:6])}
	case 0x03:
		var lb [1]byte
		if _, err := io.ReadFull(r, lb[:]); err != nil {
			return TargetAddr{}, nil, err
		}
		n := int(lb[0])
		buf := make([]byte, n+2)
		if _, err := io.ReadFull(r, buf); err != nil {
			return TargetAddr{}, nil, err
		}
		raw = append(raw, lb[0])
		raw = append(raw, buf...)
		host := string(buf[:n])
		out = TargetAddr{Host: host, IP: net.ParseIP(host), Port: binary.BigEndian.Uint16(buf[n : n+2])}
	case 0x04:
		var b [18]byte
		if _, err := io.ReadFull(r, b[:]); err != nil {
			return TargetAddr{}, nil, err
		}
		raw = append(raw, b[:]...)
		ip := net.IP(append([]byte(nil), b[0:16]...))
		out = TargetAddr{Host: ip.String(), IP: ip, Port: binary.BigEndian.Uint16(b[16:18])}
	default:
		return TargetAddr{}, nil, fmt.Errorf("unsupported SOCKS5 ATYP: 0x%02x", hdr[0])
	}
	return out, raw, nil
}

// UDPSession relays arbitrary UDP datagrams through a proxy outbound.
type UDPSession interface {
	WriteTo(payload []byte, dst TargetAddr) error
	ReadFrom() (payload []byte, src TargetAddr, err error)
	Close() error
}

// OutboundDialer is implemented by every protocol outbound in SuperRay NativeProtocolCore.
type OutboundDialer interface {
	Tag() string
	DialTCP(ctx context.Context, dst TargetAddr) (net.Conn, error)
	DialUDP(ctx context.Context) (UDPSession, error)
	Close() error
}

var ErrUDPNotSupported = errors.New("UDP relay not supported by this outbound protocol")
