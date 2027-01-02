package inbound

import (
	"bufio"
	"bytes"
	"context"
	"encoding/binary"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"strconv"
	"strings"
	"sync"
	"time"

	"superray/nativecore/internal/common"
)

// MixedServer accepts both SOCKS5 (CONNECT + UDP ASSOCIATE) and HTTP/HTTPS proxy requests on a single TCP port.
type MixedServer struct {
	listenAddr string
	outbound   common.OutboundDialer
	ln         net.Listener
	ctx        context.Context
	cancel     context.CancelFunc
	connsMu    sync.Mutex
	conns      map[net.Conn]struct{}
	wg         sync.WaitGroup
}

func NewMixedServer(listenAddr string, outbound common.OutboundDialer) *MixedServer {
	ctx, cancel := context.WithCancel(context.Background())
	return &MixedServer{
		listenAddr: listenAddr,
		outbound:   outbound,
		ctx:        ctx,
		cancel:     cancel,
		conns:      make(map[net.Conn]struct{}),
	}
}

func (s *MixedServer) Start() error {
	ln, err := net.Listen("tcp", s.listenAddr)
	if err != nil {
		return err
	}
	s.ln = ln
	s.wg.Add(1)
	go s.acceptLoop()
	return nil
}

func (s *MixedServer) Addr() net.Addr {
	if s.ln == nil {
		return nil
	}
	return s.ln.Addr()
}

func (s *MixedServer) Close() error {
	s.cancel()
	var err error
	if s.ln != nil {
		err = s.ln.Close()
	}
	s.connsMu.Lock()
	for c := range s.conns {
		_ = c.Close()
	}
	s.connsMu.Unlock()
	s.wg.Wait()
	return err
}

func (s *MixedServer) acceptLoop() {
	defer s.wg.Done()
	for {
		conn, err := s.ln.Accept()
		if err != nil {
			select {
			case <-s.ctx.Done():
				return
			default:
			}
			continue
		}
		s.connsMu.Lock()
		s.conns[conn] = struct{}{}
		s.connsMu.Unlock()
		s.wg.Add(1)
		go s.handleConn(conn)
	}
}

func (s *MixedServer) handleConn(conn net.Conn) {
	defer func() {
		s.connsMu.Lock()
		delete(s.conns, conn)
		s.connsMu.Unlock()
		_ = conn.Close()
		s.wg.Done()
	}()
	br := bufio.NewReaderSize(conn, 8192)
	first, err := br.Peek(1)
	if err != nil {
		return
	}
	bc := &bufferedConn{Conn: conn, r: br}
	if first[0] == 0x05 {
		s.handleSOCKS5(bc)
	} else {
		s.handleHTTP(bc, br)
	}
}

func (s *MixedServer) handleSOCKS5(conn net.Conn) {
	var hdr [2]byte
	if _, err := io.ReadFull(conn, hdr[:]); err != nil {
		return
	}
	if hdr[0] != 0x05 {
		return
	}
	methods := make([]byte, int(hdr[1]))
	if _, err := io.ReadFull(conn, methods); err != nil {
		return
	}
	// Reply No-Authentication Required (0x00)
	if _, err := conn.Write([]byte{0x05, 0x00}); err != nil {
		return
	}

	var reqHdr [3]byte
	if _, err := io.ReadFull(conn, reqHdr[:]); err != nil {
		return
	}
	if reqHdr[0] != 0x05 {
		return
	}
	cmd := reqHdr[1]
	dst, _, err := common.ReadSOCKS5Addr(conn)
	if err != nil {
		_, _ = conn.Write([]byte{0x05, 0x08, 0x00, 0x01, 0, 0, 0, 0, 0, 0})
		return
	}

	switch cmd {
	case 0x01: // CONNECT
		dialCtx, cancel := context.WithTimeout(s.ctx, 15*time.Second)
		remote, err := s.outbound.DialTCP(dialCtx, dst)
		cancel()
		if err != nil {
			_, _ = conn.Write([]byte{0x05, 0x05, 0x00, 0x01, 0, 0, 0, 0, 0, 0})
			return
		}
		defer remote.Close()
		if _, err := conn.Write([]byte{0x05, 0x00, 0x00, 0x01, 0, 0, 0, 0, 0, 0}); err != nil {
			return
		}
		relayBidirectional(s.ctx, conn, remote)

	case 0x03: // UDP ASSOCIATE
		s.handleSOCKS5UDP(conn)

	default:
		_, _ = conn.Write([]byte{0x05, 0x07, 0x00, 0x01, 0, 0, 0, 0, 0, 0})
	}
}

func (s *MixedServer) handleSOCKS5UDP(tcpConn net.Conn) {
	udpSession, err := s.outbound.DialUDP(s.ctx)
	if err != nil {
		_, _ = tcpConn.Write([]byte{0x05, 0x07, 0x00, 0x01, 0, 0, 0, 0, 0, 0})
		return
	}
	defer udpSession.Close()

	udpLn, err := net.ListenUDP("udp", &net.UDPAddr{IP: net.ParseIP("127.0.0.1"), Port: 0})
	if err != nil {
		_, _ = tcpConn.Write([]byte{0x05, 0x01, 0x00, 0x01, 0, 0, 0, 0, 0, 0})
		return
	}
	defer udpLn.Close()

	boundAddr := udpLn.LocalAddr().(*net.UDPAddr)
	reply := make([]byte, 10)
	reply[0] = 0x05
	reply[1] = 0x00
	reply[2] = 0x00
	reply[3] = 0x01
	copy(reply[4:8], boundAddr.IP.To4())
	binary.BigEndian.PutUint16(reply[8:10], uint16(boundAddr.Port))
	if _, err := tcpConn.Write(reply); err != nil {
		return
	}

	var clientAddrMu sync.RWMutex
	var clientUDPAddr *net.UDPAddr

	done := make(chan struct{})
	var once sync.Once
	closeDone := func() { once.Do(func() { close(done) }) }

	// Downlink: remote UDP session -> local SOCKS5 UDP client
	go func() {
		defer closeDone()
		for {
			payload, src, err := udpSession.ReadFrom()
			if err != nil {
				return
			}
			clientAddrMu.RLock()
			cAddr := clientUDPAddr
			clientAddrMu.RUnlock()
			if cAddr == nil {
				continue
			}
			addrBytes, err := src.EncodeSOCKS5Addr()
			if err != nil {
				addrBytes = []byte{0x01, 0, 0, 0, 0, 0, 0}
			}
			pkt := make([]byte, 3+len(addrBytes)+len(payload))
			copy(pkt[3:], addrBytes)
			copy(pkt[3+len(addrBytes):], payload)
			_, _ = udpLn.WriteToUDP(pkt, cAddr)
		}
	}()

	// Uplink: local SOCKS5 UDP client -> remote UDP session
	go func() {
		defer closeDone()
		buf := make([]byte, 65535)
		for {
			n, cAddr, err := udpLn.ReadFromUDP(buf)
			if err != nil {
				return
			}
			if n < 10 || buf[2] != 0x00 { // Ignore fragmented SOCKS5 UDP frames
				continue
			}
			clientAddrMu.Lock()
			clientUDPAddr = cAddr
			clientAddrMu.Unlock()

			r := bytes.NewReader(buf[3:n])
			dst, _, err := common.ReadSOCKS5Addr(r)
			if err != nil {
				continue
			}
			payload := make([]byte, r.Len())
			_, _ = io.ReadFull(r, payload)
			_ = udpSession.WriteTo(payload, dst)
		}
	}()

	// Keep alive while control TCP connection stays open OR until UDP session terminates
	go func() {
		select {
		case <-done:
			_ = tcpConn.Close()
			_ = udpLn.Close()
		case <-s.ctx.Done():
			closeDone()
			_ = tcpConn.Close()
			_ = udpLn.Close()
		}
	}()

	var drain [64]byte
	for {
		if _, err := tcpConn.Read(drain[:]); err != nil {
			closeDone()
			return
		}
	}
}

func (s *MixedServer) handleHTTP(conn net.Conn, br *bufio.Reader) {
	req, err := http.ReadRequest(br)
	if err != nil {
		return
	}

	if strings.EqualFold(req.Method, http.MethodConnect) {
		hostPort := req.Host
		if !strings.Contains(hostPort, ":") {
			hostPort = net.JoinHostPort(hostPort, "443")
		}
		dst, err := common.ParseHostPort(hostPort)
		if err != nil {
			_, _ = io.WriteString(conn, "HTTP/1.1 400 Bad Request\r\n\r\n")
			return
		}
		dialCtx, cancel := context.WithTimeout(s.ctx, 15*time.Second)
		remote, err := s.outbound.DialTCP(dialCtx, dst)
		cancel()
		if err != nil {
			_, _ = io.WriteString(conn, "HTTP/1.1 502 Bad Gateway\r\n\r\n")
			return
		}
		defer remote.Close()
		if _, err := io.WriteString(conn, "HTTP/1.1 200 Connection Established\r\n\r\n"); err != nil {
			return
		}
		relayBidirectional(s.ctx, conn, remote)
		return
	}

	// Plain HTTP proxy request (e.g. GET http://www.gstatic.com/generate_204 HTTP/1.1)
	hostPort := req.URL.Host
	if hostPort == "" {
		hostPort = req.Host
	}
	if hostPort == "" {
		_, _ = io.WriteString(conn, "HTTP/1.1 400 Bad Request\r\n\r\n")
		return
	}
	if _, _, splitErr := net.SplitHostPort(hostPort); splitErr != nil {
		port := "80"
		if strings.EqualFold(req.URL.Scheme, "https") {
			port = "443"
		}
		hostPort = net.JoinHostPort(hostPort, port)
	}
	dst, err := common.ParseHostPort(hostPort)
	if err != nil {
		_, _ = io.WriteString(conn, "HTTP/1.1 400 Bad Request\r\n\r\n")
		return
	}
	dialCtx, cancel := context.WithTimeout(s.ctx, 15*time.Second)
	remote, err := s.outbound.DialTCP(dialCtx, dst)
	cancel()
	if err != nil {
		_, _ = io.WriteString(conn, fmt.Sprintf("HTTP/1.1 502 Bad Gateway\r\nContent-Length: %d\r\n\r\n%s", len(err.Error()), err.Error()))
		return
	}
	defer remote.Close()

	req.RequestURI = ""
	req.Header.Del("Proxy-Connection")
	req.Header.Del("Proxy-Authorization")
	if err := req.Write(remote); err != nil {
		return
	}
	relayBidirectional(s.ctx, conn, remote)
}

type bufferedConn struct {
	net.Conn
	r *bufio.Reader
}

func (b *bufferedConn) Read(p []byte) (int, error) {
	return b.r.Read(p)
}

type halfCloser interface {
	CloseWrite() error
}

func relayBidirectional(ctx context.Context, a, b net.Conn) {
	done := make(chan struct{})
	go func() {
		select {
		case <-ctx.Done():
			_ = a.Close()
			_ = b.Close()
		case <-done:
		}
	}()

	var wg sync.WaitGroup
	wg.Add(2)
	copySide := func(dst, src net.Conn) {
		defer wg.Done()
		buf := make([]byte, 32*1024)
		_, _ = io.CopyBuffer(dst, src, buf)
		if ctx.Err() != nil {
			_ = dst.Close()
			return
		}
		if hc, ok := dst.(halfCloser); ok {
			_ = hc.CloseWrite()
		} else {
			_ = dst.SetReadDeadline(time.Now().Add(250 * time.Millisecond))
		}
	}
	go copySide(b, a)
	go copySide(a, b)
	wg.Wait()
	close(done)
}

func ParseListenAddr(host string, port int) (string, error) {
	if port <= 0 || port > 65535 {
		return "", errors.New("invalid listen_port")
	}
	if strings.TrimSpace(host) == "" {
		host = "127.0.0.1"
	}
	return net.JoinHostPort(host, strconv.Itoa(port)), nil
}
