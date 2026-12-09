package main

// End-to-end tests: an in-process SSH server (with direct-tcpip and a badvpn-udpgw
// endpoint), payload / WebSocket / TLS front-ends, and HTTP + UDP echo targets.
// Every SSH transport mode is exercised through the real SOCKS5 server.

import (
	"bufio"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/tls"
	"crypto/x509"
	"crypto/x509/pkix"
	"encoding/binary"
	"fmt"
	"io"
	"math/big"
	"net"
	"net/http"
	"strings"
	"testing"
	"time"

	"golang.org/x/crypto/ssh"
)

func listen(t *testing.T) net.Listener {
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	return ln
}

func port(ln net.Listener) int { return ln.Addr().(*net.TCPAddr).Port }

func udpgwServe(ch io.ReadWriter) {
	r := bufio.NewReader(ch)
	pc, _ := net.ListenUDP("udp", nil)
	go func() {
		buf := make([]byte, 65535)
		for {
			n, from, err := pc.ReadFromUDP(buf)
			if err != nil {
				return
			}
			body := []byte{0, 1, 0}
			body = append(body, from.IP.To4()...)
			body = binary.BigEndian.AppendUint16(body, uint16(from.Port))
			body = append(body, buf[:n]...)
			ch.Write(append(binary.LittleEndian.AppendUint16(nil, uint16(len(body))), body...))
		}
	}()
	for {
		lb := make([]byte, 2)
		if _, err := io.ReadFull(r, lb); err != nil {
			return
		}
		body := make([]byte, binary.LittleEndian.Uint16(lb))
		if _, err := io.ReadFull(r, body); err != nil {
			return
		}
		if body[0]&udpgwKeepalive != 0 {
			continue
		}
		pc.WriteToUDP(body[9:], &net.UDPAddr{IP: net.IP(body[3:7]), Port: int(binary.BigEndian.Uint16(body[7:9]))})
	}
}

func startSSH(t *testing.T) int {
	key, _ := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	signer, _ := ssh.NewSignerFromKey(key)
	cfg := &ssh.ServerConfig{PasswordCallback: func(c ssh.ConnMetadata, p []byte) (*ssh.Permissions, error) {
		if c.User() == "u" && string(p) == "p" {
			return nil, nil
		}
		return nil, fmt.Errorf("denied")
	}}
	cfg.AddHostKey(signer)
	ln := listen(t)
	go func() {
		for {
			c, err := ln.Accept()
			if err != nil {
				return
			}
			go func() {
				_, chans, reqs, err := ssh.NewServerConn(c, cfg)
				if err != nil {
					return
				}
				go func() {
					for r := range reqs {
						if r.WantReply {
							r.Reply(true, nil)
						}
					}
				}()
				for nc := range chans {
					var p struct {
						Host string
						Port uint32
						OH   string
						OP   uint32
					}
					ssh.Unmarshal(nc.ExtraData(), &p)
					ch, rq, _ := nc.Accept()
					go ssh.DiscardRequests(rq)
					if p.Port == 7300 {
						go udpgwServe(ch)
						continue
					}
					go func() {
						tc, err := net.Dial("tcp", fmt.Sprintf("%s:%d", p.Host, p.Port))
						if err != nil {
							ch.Close()
							return
						}
						go func() { io.Copy(tc, ch); tc.Close() }()
						io.Copy(ch, tc)
						ch.Close()
					}()
				}
			}()
		}
	}()
	return port(ln)
}

// front answers HTTP requests with status (none when empty) then pipes to sshPort.
func front(t *testing.T, sshPort int, status string, useTLS bool) int {
	var ln net.Listener = listen(t)
	if useTLS {
		k, _ := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
		tpl := &x509.Certificate{SerialNumber: big.NewInt(1), Subject: pkix.Name{CommonName: "t"},
			NotBefore: time.Now(), NotAfter: time.Now().Add(time.Hour)}
		der, _ := x509.CreateCertificate(rand.Reader, tpl, tpl, &k.PublicKey, k)
		ln = tls.NewListener(ln, &tls.Config{Certificates: []tls.Certificate{{Certificate: [][]byte{der}, PrivateKey: k}}})
	}
	go func() {
		for {
			c, err := ln.Accept()
			if err != nil {
				return
			}
			go func() {
				br := bufio.NewReader(c)
				for i := 0; status != "" && i < 2; i++ {
					for {
						l, err := br.ReadString('\n')
						if err != nil {
							c.Close()
							return
						}
						if strings.TrimSpace(l) == "" {
							break
						}
					}
					c.Write([]byte(status + "\r\n\r\n"))
					c.SetReadDeadline(time.Now().Add(300 * time.Millisecond))
					b, err := br.Peek(4)
					c.SetReadDeadline(time.Time{})
					if err != nil || string(b) == "SSH-" {
						break
					}
				}
				s, _ := net.Dial("tcp", fmt.Sprintf("127.0.0.1:%d", sshPort))
				go func() { io.Copy(s, br); s.Close() }()
				io.Copy(c, s)
				c.Close()
			}()
		}
	}()
	return port(ln)
}

func socksGet(t *testing.T, socks string, url string) string {
	c, err := net.DialTimeout("tcp", socks, 5*time.Second)
	if err != nil {
		t.Fatal(err)
	}
	defer c.Close()
	c.SetDeadline(time.Now().Add(10 * time.Second))
	host := strings.TrimPrefix(url, "http://")
	h, p, _ := net.SplitHostPort(host)
	c.Write([]byte{5, 1, 0})
	io.ReadFull(c, make([]byte, 2))
	var pn int
	fmt.Sscan(p, &pn)
	req := append([]byte{5, 1, 0, 1}, net.ParseIP(h).To4()...)
	req = binary.BigEndian.AppendUint16(req, uint16(pn))
	c.Write(req)
	rep := make([]byte, 10)
	io.ReadFull(c, rep)
	if rep[1] != 0 {
		t.Fatalf("socks connect failed: %d", rep[1])
	}
	fmt.Fprintf(c, "GET / HTTP/1.0\r\nHost: %s\r\n\r\n", host)
	b, _ := io.ReadAll(c)
	s := string(b)
	return s[strings.Index(s, "\r\n\r\n")+4:]
}

func socksUDP(t *testing.T, socks string, target *net.UDPAddr, msg string) string {
	c, _ := net.Dial("tcp", socks)
	defer c.Close()
	c.SetDeadline(time.Now().Add(10 * time.Second))
	c.Write([]byte{5, 1, 0})
	io.ReadFull(c, make([]byte, 2))
	c.Write([]byte{5, 3, 0, 1, 0, 0, 0, 0, 0, 0})
	rep := make([]byte, 10)
	io.ReadFull(c, rep)
	if rep[1] != 0 {
		t.Fatalf("udp associate failed: %d", rep[1])
	}
	relay := &net.UDPAddr{IP: net.IPv4(127, 0, 0, 1), Port: int(binary.BigEndian.Uint16(rep[8:10]))}
	u, _ := net.DialUDP("udp", nil, relay)
	defer u.Close()
	hdr := append([]byte{0, 0, 0, 1}, target.IP.To4()...)
	hdr = binary.BigEndian.AppendUint16(hdr, uint16(target.Port))
	u.Write(append(hdr, msg...))
	u.SetReadDeadline(time.Now().Add(5 * time.Second))
	buf := make([]byte, 2048)
	n, err := u.Read(buf)
	if err != nil {
		t.Fatalf("udp read: %v", err)
	}
	return string(buf[10:n])
}

func TestSSHModes(t *testing.T) {
	sshPort := startSSH(t)
	web := listen(t)
	go http.Serve(web, http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) { fmt.Fprint(w, "ok-through-ssh") }))
	echo, _ := net.ListenUDP("udp", &net.UDPAddr{IP: net.IPv4(127, 0, 0, 1)})
	go func() {
		b := make([]byte, 2048)
		for {
			n, a, err := echo.ReadFromUDP(b)
			if err != nil {
				return
			}
			echo.WriteToUDP(append([]byte("echo:"), b[:n]...), a)
		}
	}()

	proxy200 := front(t, sshPort, "HTTP/1.1 200 Connection established", false)
	ws101 := front(t, sshPort, "HTTP/1.1 101 Switching Protocols", false)
	sslPlain := front(t, sshPort, "", true)
	sslWS := front(t, sshPort, "HTTP/1.1 101 Switching Protocols", true)

	base := func(p int) SSHConfig {
		return SSHConfig{Host: "127.0.0.1", Port: p, User: "u", Password: "p", UDPGW: "127.0.0.1:7300"}
	}
	cases := map[string]Config{
		"direct": {SSH: base(sshPort)},
		"proxy+payload": {SSH: base(sshPort), Proxy: ProxyConfig{Host: "127.0.0.1", Port: proxy200},
			Payload: "CONNECT [host_port] [protocol][crlf]Host: bug.example.com[crlf]User-Agent: [ua][crlf][crlf]"},
		"split payload": {SSH: base(sshPort), Proxy: ProxyConfig{Host: "127.0.0.1", Port: proxy200},
			Payload: "GET http://bug.example.com/ [protocol][crlf]Host: bug.example.com[crlf][crlf][split]CONNECT [host_port] [protocol][crlf][crlf]"},
		"websocket": {SSH: base(ws101),
			Payload: "GET / HTTP/1.1[crlf]Host: bug.example.com[crlf]Upgrade: websocket[crlf][crlf]"},
		"ssl": {SSH: base(sslPlain), TLS: TLSConfig{Enabled: true, SNI: "bug.example.com", Insecure: true}},
		"ssl+payload": {SSH: base(sslWS), TLS: TLSConfig{Enabled: true, SNI: "bug.example.com", Insecure: true},
			Payload: "GET / HTTP/1.1[crlf]Host: bug.example.com[crlf]Upgrade: websocket[crlf][crlf]"},
	}
	for name, cfg := range cases {
		t.Run(name, func(t *testing.T) {
			cfg.Mode = "ssh"
			tun := NewTunnel(cfg)
			if err := tun.Connect(); err != nil {
				t.Fatalf("connect: %v", err)
			}
			defer tun.Close()
			ln := listen(t)
			defer ln.Close()
			go serveSOCKS(ln, tun)
			if got := socksGet(t, ln.Addr().String(), "http://"+web.Addr().String()); got != "ok-through-ssh" {
				t.Fatalf("http got %q", got)
			}
			if got := socksUDP(t, ln.Addr().String(), echo.LocalAddr().(*net.UDPAddr), "ping"); got != "echo:ping" {
				t.Fatalf("udp got %q", got)
			}
		})
	}

	t.Run("wrong password", func(t *testing.T) {
		cfg := Config{Mode: "ssh", SSH: SSHConfig{Host: "127.0.0.1", Port: sshPort, User: "u", Password: "x"}}
		err := NewTunnel(cfg).Connect()
		if err == nil || !strings.Contains(err.Error(), "kimlik doğrulaması") {
			t.Fatalf("expected auth error, got %v", err)
		}
	})
}

func TestExpandPayload(t *testing.T) {
	c := Config{SSH: SSHConfig{Host: "srv.example", Port: 80}, UA: "UA"}
	got := expandPayload("CONNECT [host_port] [protocol][crlf]Host: [host][crlf]User-Agent: [ua][crlf][crlf]", c)
	want := "CONNECT srv.example:80 HTTP/1.1\r\nHost: srv.example\r\nUser-Agent: UA\r\n\r\n"
	if got != want {
		t.Fatalf("got %q want %q", got, want)
	}
}
