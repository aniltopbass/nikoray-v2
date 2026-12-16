package main

import (
	"encoding/binary"
	"errors"
	"fmt"
	"io"
	"net"
	"strconv"
	"sync"
	"time"
)

func serveSOCKS(ln net.Listener, t *Tunnel) {
	for {
		c, err := ln.Accept()
		if err != nil {
			return
		}
		go handleSOCKS(c, t)
	}
}

func readSocksAddr(r io.Reader, atyp byte) (string, error) {
	var host string
	switch atyp {
	case 1:
		b := make([]byte, 4)
		if _, err := io.ReadFull(r, b); err != nil {
			return "", err
		}
		host = net.IP(b).String()
	case 4:
		b := make([]byte, 16)
		if _, err := io.ReadFull(r, b); err != nil {
			return "", err
		}
		host = net.IP(b).String()
	case 3:
		l := make([]byte, 1)
		if _, err := io.ReadFull(r, l); err != nil {
			return "", err
		}
		b := make([]byte, int(l[0]))
		if _, err := io.ReadFull(r, b); err != nil {
			return "", err
		}
		host = string(b)
	default:
		return "", errors.New("bad address type")
	}
	p := make([]byte, 2)
	if _, err := io.ReadFull(r, p); err != nil {
		return "", err
	}
	return net.JoinHostPort(host, strconv.Itoa(int(binary.BigEndian.Uint16(p)))), nil
}

func socksReply(c net.Conn, rep byte, bind *net.UDPAddr) {
	b := []byte{5, rep, 0, 1, 0, 0, 0, 0, 0, 0}
	if bind != nil {
		if ip4 := bind.IP.To4(); ip4 != nil {
			copy(b[4:8], ip4)
		}
		binary.BigEndian.PutUint16(b[8:10], uint16(bind.Port))
	}
	c.Write(b)
}

func handleSOCKS(c net.Conn, t *Tunnel) {
	defer c.Close()
	hdr := make([]byte, 2)
	if _, err := io.ReadFull(c, hdr); err != nil || hdr[0] != 5 {
		return
	}
	methods := make([]byte, int(hdr[1]))
	if _, err := io.ReadFull(c, methods); err != nil {
		return
	}
	if _, err := c.Write([]byte{5, 0}); err != nil {
		return
	}
	req := make([]byte, 4)
	if _, err := io.ReadFull(c, req); err != nil || req[0] != 5 {
		return
	}
	addr, err := readSocksAddr(c, req[3])
	if err != nil {
		socksReply(c, 8, nil)
		return
	}
	switch req[1] {
	case 1: // CONNECT
		remote, err := t.Dial(addr)
		if err != nil {
			socksReply(c, 5, nil)
			return
		}
		defer remote.Close()
		socksReply(c, 0, nil)
		relay(c, remote)
	case 3: // UDP ASSOCIATE
		handleUDPAssociate(c, t)
	default:
		socksReply(c, 7, nil)
	}
}

func relay(a, b net.Conn) {
	var wg sync.WaitGroup
	wg.Add(2)
	cp := func(dst, src net.Conn) {
		defer wg.Done()
		io.Copy(dst, src)
		if cw, ok := dst.(interface{ CloseWrite() error }); ok {
			cw.CloseWrite()
		} else {
			dst.Close()
		}
	}
	go cp(a, b)
	go cp(b, a)
	wg.Wait()
}

// dialSOCKS5 opens a TCP stream to target through the SOCKS5 server at proxyAddr
// (no authentication), used to run SSH over another profile.
func dialSOCKS5(proxyAddr, target string, timeout time.Duration) (net.Conn, error) {
	host, portStr, err := net.SplitHostPort(target)
	if err != nil {
		return nil, err
	}
	port, err := strconv.Atoi(portStr)
	if err != nil {
		return nil, err
	}
	c, err := net.DialTimeout("tcp", proxyAddr, timeout)
	if err != nil {
		return nil, err
	}
	c.SetDeadline(time.Now().Add(timeout))
	fail := func(e error) (net.Conn, error) { c.Close(); return nil, e }
	if _, err := c.Write([]byte{5, 1, 0}); err != nil {
		return fail(err)
	}
	rep := make([]byte, 2)
	if _, err := io.ReadFull(c, rep); err != nil {
		return fail(err)
	}
	if rep[0] != 5 || rep[1] != 0 {
		return fail(errors.New("ön proxy kimlik doğrulaması istiyor"))
	}
	req := []byte{5, 1, 0}
	if ip := net.ParseIP(host); ip != nil && ip.To4() != nil {
		req = append(append(req, 1), ip.To4()...)
	} else if ip != nil {
		req = append(append(req, 4), ip.To16()...)
	} else {
		if len(host) > 255 {
			return fail(errors.New("host adı çok uzun"))
		}
		req = append(append(req, 3, byte(len(host))), host...)
	}
	req = binary.BigEndian.AppendUint16(req, uint16(port))
	if _, err := c.Write(req); err != nil {
		return fail(err)
	}
	head := make([]byte, 4)
	if _, err := io.ReadFull(c, head); err != nil {
		return fail(err)
	}
	if head[1] != 0 {
		return fail(fmt.Errorf("ön proxy bağlantıyı reddetti (kod %d)", head[1]))
	}
	if _, err := readSocksAddr(c, head[3]); err != nil { // bound address + port
		return fail(err)
	}
	c.SetDeadline(time.Time{})
	return c, nil
}
