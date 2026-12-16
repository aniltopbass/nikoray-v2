package main

import (
	"bufio"
	"crypto/tls"
	"errors"
	"fmt"
	"net"
	"strconv"
	"strings"
	"sync"
	"time"

	"golang.org/x/crypto/ssh"

	"nikotunnel/internal/dnstt/client"
)

// Tunnel owns the SSH connection and reconnects it when it drops.
type Tunnel struct {
	cfg    Config
	mu     sync.Mutex
	cond   *sync.Cond
	client *ssh.Client
	dnstt  *client.Session
	closed bool
}

func NewTunnel(cfg Config) *Tunnel {
	t := &Tunnel{cfg: cfg}
	t.cond = sync.NewCond(&t.mu)
	return t
}

func hostPort(host, addr string, port int) string {
	h := addr
	if h == "" {
		h = host
	}
	return net.JoinHostPort(h, strconv.Itoa(port))
}

// dialTransport returns the byte stream the SSH handshake runs on.
func (t *Tunnel) dialTransport() (net.Conn, error) {
	c := t.cfg
	if c.Mode == "slowdns" {
		if t.dnstt == nil || t.dnstt.IsClosed() {
			if t.dnstt != nil {
				t.dnstt.Close()
			}
			logf("DNS tüneli kuruluyor: %s → %s (%s)", c.DNSTT.Resolver, c.DNSTT.Domain, c.DNSTT.Transport)
			s, err := client.Dial(c.DNSTT)
			if err != nil {
				return nil, err
			}
			t.dnstt = s
		}
		return t.dnstt.Open()
	}

	target := hostPort(c.SSH.Host, c.SSH.Addr, c.SSH.Port)
	dialAddr := target
	if c.Proxy.Host != "" && c.Proxy.Port > 0 {
		dialAddr = hostPort(c.Proxy.Host, c.Proxy.Addr, c.Proxy.Port)
		logf("Proxy'ye bağlanılıyor: %s", dialAddr)
	} else {
		logf("Sunucuya bağlanılıyor: %s", dialAddr)
	}
	var raw net.Conn
	var err error
	if c.Upstream != "" {
		logf("Ön profil üzerinden: %s → %s", c.Upstream, dialAddr)
		raw, err = dialSOCKS5(c.Upstream, dialAddr, 15*time.Second)
	} else {
		raw, err = net.DialTimeout("tcp", dialAddr, 15*time.Second)
	}
	if err != nil {
		return nil, fmt.Errorf("TCP bağlantısı kurulamadı (%s): %v", dialAddr, err)
	}
	if tc, ok := raw.(*net.TCPConn); ok {
		tc.SetKeepAlive(true)
		tc.SetKeepAlivePeriod(30 * time.Second)
		tc.SetNoDelay(true)
	}
	conn := raw

	doTLS := func(in net.Conn) (net.Conn, error) {
		sni := c.TLS.SNI
		if sni == "" {
			sni = c.SSH.Host
		}
		tc := tls.Client(in, &tls.Config{
			ServerName:         sni,
			InsecureSkipVerify: c.TLS.Insecure,
			MinVersion:         tls.VersionTLS10,
		})
		tc.SetDeadline(time.Now().Add(15 * time.Second))
		if err := tc.Handshake(); err != nil {
			return nil, fmt.Errorf("TLS el sıkışması başarısız (SNI %s): %v", sni, err)
		}
		tc.SetDeadline(time.Time{})
		st := tc.ConnectionState()
		logf("TLS kuruldu: SNI %s, %s", sni, tls.VersionName(st.Version))
		return tc, nil
	}

	if c.TLS.Enabled && !c.TLS.AfterPayload {
		if conn, err = doTLS(conn); err != nil {
			raw.Close()
			return nil, err
		}
	}
	if strings.TrimSpace(c.Payload) != "" {
		if conn, err = injectPayload(conn, c); err != nil {
			raw.Close()
			return nil, err
		}
	}
	if c.TLS.Enabled && c.TLS.AfterPayload {
		if conn, err = doTLS(conn); err != nil {
			raw.Close()
			return nil, err
		}
	}
	return conn, nil
}

// Connect opens a fresh SSH session (replacing any previous one).
func (t *Tunnel) Connect() error {
	conn, err := t.dialTransport()
	if err != nil {
		return err
	}
	auth := []ssh.AuthMethod{}
	if strings.TrimSpace(t.cfg.SSH.PrivateKey) != "" {
		signer, err := ssh.ParsePrivateKey([]byte(t.cfg.SSH.PrivateKey))
		if err != nil {
			conn.Close()
			return fmt.Errorf("özel anahtar okunamadı: %v", err)
		}
		auth = append(auth, ssh.PublicKeys(signer))
	}
	pw := t.cfg.SSH.Password
	auth = append(auth,
		ssh.Password(pw),
		ssh.KeyboardInteractive(func(_, _ string, questions []string, _ []bool) ([]string, error) {
			answers := make([]string, len(questions))
			for i := range answers {
				answers[i] = pw
			}
			return answers, nil
		}),
	)
	sshCfg := &ssh.ClientConfig{
		User:            t.cfg.SSH.User,
		Auth:            auth,
		HostKeyCallback: ssh.InsecureIgnoreHostKey(),
		Timeout:         20 * time.Second,
	}
	conn.SetDeadline(time.Now().Add(25 * time.Second))
	addr := net.JoinHostPort(t.cfg.SSH.Host, strconv.Itoa(t.cfg.SSH.Port))
	c, chans, reqs, err := ssh.NewClientConn(conn, addr, sshCfg)
	if err != nil {
		conn.Close()
		msg := err.Error()
		if strings.Contains(msg, "unable to authenticate") {
			return errors.New("SSH kimlik doğrulaması başarısız: kullanıcı adı veya parola hatalı")
		}
		return fmt.Errorf("SSH el sıkışması başarısız: %v", err)
	}
	conn.SetDeadline(time.Time{})
	cl := ssh.NewClient(c, chans, reqs)
	logf("SSH oturumu açıldı (%s)", string(c.ServerVersion()))

	t.mu.Lock()
	old := t.client
	t.client = cl
	t.cond.Broadcast()
	t.mu.Unlock()
	if old != nil {
		old.Close()
	}
	emit("connected", string(c.ServerVersion()))
	return nil
}

// Supervise keeps the session alive and reconnects with back-off.
func (t *Tunnel) Supervise() {
	for {
		t.mu.Lock()
		cl := t.client
		closed := t.closed
		t.mu.Unlock()
		if closed {
			return
		}
		done := make(chan struct{})
		go func() {
			cl.Wait()
			close(done)
		}()
		ticker := time.NewTicker(20 * time.Second)
	watch:
		for {
			select {
			case <-done:
				break watch
			case <-ticker.C:
				if !keepAlive(cl) {
					cl.Close()
					<-done
					break watch
				}
			}
		}
		ticker.Stop()

		t.mu.Lock()
		if t.closed {
			t.mu.Unlock()
			return
		}
		if t.client == cl {
			t.client = nil
		}
		t.mu.Unlock()

		emit("reconnecting", "SSH bağlantısı koptu")
		backoff := time.Second
		for {
			if err := t.Connect(); err == nil {
				break
			} else {
				logf("Yeniden bağlanma başarısız: %v", err)
			}
			t.mu.Lock()
			closed := t.closed
			t.mu.Unlock()
			if closed {
				return
			}
			time.Sleep(backoff)
			if backoff < 10*time.Second {
				backoff *= 2
			}
		}
	}
}

func keepAlive(cl *ssh.Client) bool {
	res := make(chan error, 1)
	go func() {
		_, _, err := cl.SendRequest("keepalive@openssh.com", true, nil)
		res <- err
	}()
	select {
	case err := <-res:
		return err == nil
	case <-time.After(15 * time.Second):
		return false
	}
}

// current waits (up to 20 s) for a live SSH client.
func (t *Tunnel) current() (*ssh.Client, error) {
	deadline := time.Now().Add(20 * time.Second)
	t.mu.Lock()
	defer t.mu.Unlock()
	for t.client == nil && !t.closed {
		if time.Now().After(deadline) {
			return nil, errors.New("SSH bağlantısı yok")
		}
		go func() {
			time.Sleep(500 * time.Millisecond)
			t.cond.Broadcast()
		}()
		t.cond.Wait()
	}
	if t.closed {
		return nil, errors.New("tünel kapatıldı")
	}
	return t.client, nil
}

// Dial opens a TCP connection through the SSH server (direct-tcpip channel).
func (t *Tunnel) Dial(addr string) (net.Conn, error) {
	cl, err := t.current()
	if err != nil {
		return nil, err
	}
	return cl.Dial("tcp", addr)
}

func (t *Tunnel) Close() {
	t.mu.Lock()
	t.closed = true
	cl := t.client
	t.client = nil
	t.cond.Broadcast()
	t.mu.Unlock()
	if cl != nil {
		cl.Close()
	}
	if t.dnstt != nil {
		t.dnstt.Close()
	}
}

// bufConn replays bytes already buffered while reading payload responses.
type bufConn struct {
	net.Conn
	r *bufio.Reader
}

func (b *bufConn) Read(p []byte) (int, error) { return b.r.Read(p) }
