package main

// UDP through SSH using the badvpn-udpgw protocol (the "UDPGW" option of
// HTTP Custom / HTTP Injector). Each SOCKS5 UDP association gets one udpgw
// stream over an SSH direct-tcpip channel.
//
// Wire format (badvpn): every packet is prefixed with a little-endian uint16
// length, followed by { flags u8, conid u16le, addr (4|16 bytes), port u16be, data }.

import (
	"bufio"
	"encoding/binary"
	"errors"
	"io"
	"net"
	"strconv"
	"sync"
	"time"
)

const (
	udpgwKeepalive = 0x01
	udpgwIPv6      = 0x08
)

type udpgwSession struct {
	stream net.Conn
	wmu    sync.Mutex
	mu     sync.Mutex
	conids map[string]uint16
	addrs  map[uint16]*net.UDPAddr
	next   uint16
}

func (s *udpgwSession) conid(dst *net.UDPAddr) uint16 {
	s.mu.Lock()
	defer s.mu.Unlock()
	k := dst.String()
	if id, ok := s.conids[k]; ok {
		return id
	}
	s.next++
	id := s.next
	s.conids[k] = id
	s.addrs[id] = dst
	return id
}

func (s *udpgwSession) send(flags byte, id uint16, dst *net.UDPAddr, data []byte) error {
	ip := dst.IP.To4()
	if ip == nil {
		ip = dst.IP.To16()
		flags |= udpgwIPv6
	}
	body := make([]byte, 0, 3+len(ip)+2+len(data))
	body = append(body, flags, byte(id), byte(id>>8))
	body = append(body, ip...)
	body = binary.BigEndian.AppendUint16(body, uint16(dst.Port))
	body = append(body, data...)
	pkt := make([]byte, 2, 2+len(body))
	binary.LittleEndian.PutUint16(pkt, uint16(len(body)))
	pkt = append(pkt, body...)
	s.wmu.Lock()
	defer s.wmu.Unlock()
	_, err := s.stream.Write(pkt)
	return err
}

func (s *udpgwSession) recv(r *bufio.Reader) (*net.UDPAddr, []byte, error) {
	lb := make([]byte, 2)
	if _, err := io.ReadFull(r, lb); err != nil {
		return nil, nil, err
	}
	n := int(binary.LittleEndian.Uint16(lb))
	body := make([]byte, n)
	if _, err := io.ReadFull(r, body); err != nil {
		return nil, nil, err
	}
	if n < 3 {
		return nil, nil, errors.New("short udpgw packet")
	}
	flags := body[0]
	rest := body[3:]
	var ip net.IP
	if flags&udpgwIPv6 != 0 {
		if len(rest) < 18 {
			return nil, nil, errors.New("short udpgw v6 packet")
		}
		ip = net.IP(rest[:16])
		rest = rest[16:]
	} else {
		if len(rest) < 6 {
			return nil, nil, errors.New("short udpgw v4 packet")
		}
		ip = net.IP(rest[:4])
		rest = rest[4:]
	}
	port := int(binary.BigEndian.Uint16(rest[:2]))
	return &net.UDPAddr{IP: ip, Port: port}, rest[2:], nil
}

// handleUDPAssociate implements SOCKS5 UDP ASSOCIATE on top of udpgw.
func handleUDPAssociate(ctrl net.Conn, t *Tunnel) {
	if t.cfg.SSH.UDPGW == "" {
		socksReply(ctrl, 7, nil)
		return
	}
	stream, err := t.Dial(t.cfg.SSH.UDPGW)
	if err != nil {
		logf("udpgw'ye bağlanılamadı (%s): %v", t.cfg.SSH.UDPGW, err)
		socksReply(ctrl, 1, nil)
		return
	}
	defer stream.Close()
	pc, err := net.ListenUDP("udp", &net.UDPAddr{IP: net.IPv4(127, 0, 0, 1)})
	if err != nil {
		socksReply(ctrl, 1, nil)
		return
	}
	defer pc.Close()
	socksReply(ctrl, 0, pc.LocalAddr().(*net.UDPAddr))

	s := &udpgwSession{stream: stream, conids: map[string]uint16{}, addrs: map[uint16]*net.UDPAddr{}}
	var clientMu sync.Mutex
	var clientAddr *net.UDPAddr
	done := make(chan struct{})
	var once sync.Once
	stop := func() { once.Do(func() { close(done) }) }

	// TCP control connection closing ends the association.
	go func() {
		io.Copy(io.Discard, ctrl)
		stop()
	}()

	// udpgw → client
	go func() {
		defer stop()
		r := bufio.NewReaderSize(stream, 64*1024)
		for {
			src, data, err := s.recv(r)
			if err != nil {
				return
			}
			clientMu.Lock()
			ca := clientAddr
			clientMu.Unlock()
			if ca == nil {
				continue
			}
			hdr := []byte{0, 0, 0}
			if ip4 := src.IP.To4(); ip4 != nil {
				hdr = append(hdr, 1)
				hdr = append(hdr, ip4...)
			} else {
				hdr = append(hdr, 4)
				hdr = append(hdr, src.IP.To16()...)
			}
			hdr = binary.BigEndian.AppendUint16(hdr, uint16(src.Port))
			pc.WriteToUDP(append(hdr, data...), ca)
		}
	}()

	// keepalive
	go func() {
		tk := time.NewTicker(10 * time.Second)
		defer tk.Stop()
		zero := &net.UDPAddr{IP: net.IPv4zero, Port: 0}
		for {
			select {
			case <-done:
				return
			case <-tk.C:
				if s.send(udpgwKeepalive, 0, zero, nil) != nil {
					stop()
					return
				}
			}
		}
	}()

	// client → udpgw
	go func() {
		defer stop()
		buf := make([]byte, 65535)
		for {
			n, from, err := pc.ReadFromUDP(buf)
			if err != nil {
				return
			}
			clientMu.Lock()
			clientAddr = from
			clientMu.Unlock()
			pkt := buf[:n]
			if n < 4 || pkt[2] != 0 { // fragmentation not supported
				continue
			}
			addr, err := readSocksAddr(&byteReader{b: pkt[3:]}, pkt[3])
			if err != nil {
				continue
			}
			hl := socksHeaderLen(pkt)
			if hl <= 0 || hl > n {
				continue
			}
			dst, err := resolveUDP(addr)
			if err != nil {
				continue
			}
			if s.send(0, s.conid(dst), dst, pkt[hl:]) != nil {
				return
			}
		}
	}()

	<-done
}

// byteReader reads the SOCKS UDP address that starts after the ATYP byte.
type byteReader struct {
	b   []byte
	pos int
}

func (r *byteReader) Read(p []byte) (int, error) {
	if r.pos == 0 {
		r.pos = 1 // skip ATYP
	}
	if r.pos >= len(r.b) {
		return 0, io.EOF
	}
	n := copy(p, r.b[r.pos:])
	r.pos += n
	return n, nil
}

func socksHeaderLen(p []byte) int {
	switch p[3] {
	case 1:
		return 4 + 4 + 2
	case 4:
		return 4 + 16 + 2
	case 3:
		if len(p) < 5 {
			return -1
		}
		return 4 + 1 + int(p[4]) + 2
	}
	return -1
}

func resolveUDP(addr string) (*net.UDPAddr, error) {
	host, port, err := net.SplitHostPort(addr)
	if err != nil {
		return nil, err
	}
	p, _ := strconv.Atoi(port)
	if ip := net.ParseIP(host); ip != nil {
		return &net.UDPAddr{IP: ip, Port: p}, nil
	}
	ips, err := net.LookupIP(host)
	if err != nil || len(ips) == 0 {
		return nil, errors.New("çözümlenemedi: " + host)
	}
	return &net.UDPAddr{IP: ips[0], Port: p}, nil
}
