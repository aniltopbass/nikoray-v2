package client

// In-process dnstt client: DNS transport → KCP → Noise → smux.
// Adapted from dnstt-client/main.go (public domain, see ../COPYING).

import (
	"context"
	"crypto/tls"
	"fmt"
	"net"
	"net/http"
	"strings"
	"time"

	"github.com/xtaci/kcp-go/v5"
	"github.com/xtaci/smux"

	"nikotunnel/internal/dnstt/dns"
	"nikotunnel/internal/dnstt/noise"
	"nikotunnel/internal/dnstt/turbotunnel"
)

const idleTimeout = 2 * time.Minute

// Config selects the DNS transport and the tunnel endpoint.
type Config struct {
	Domain    string `json:"domain"`    // tunnel (NS) domain, e.g. t.example.com
	PubKey    string `json:"pubkey"`    // server public key, hex
	Transport string `json:"transport"` // udp | doh | dot
	Resolver  string `json:"resolver"`  // udp: 8.8.8.8:53 · doh: https://…/dns-query · dot: host:853
}

// Session is one dnstt tunnel; each Open() is a new stream to the server's upstream.
type Session struct {
	pconn net.PacketConn
	conn  *kcp.UDPSession
	sess  *smux.Session
}

func dnsNameCapacity(domain dns.Name) int {
	capacity := 255 - 1
	for _, label := range domain {
		capacity -= len(label) + 1
	}
	capacity = capacity * 63 / 64
	capacity = capacity * 5 / 8
	return capacity
}

// Dial establishes the DNS tunnel.
func Dial(cfg Config) (*Session, error) {
	domain, err := dns.ParseName(strings.TrimSuffix(strings.TrimSpace(cfg.Domain), "."))
	if err != nil {
		return nil, fmt.Errorf("geçersiz NS alan adı: %v", err)
	}
	pubkey, err := noise.DecodeKey(strings.TrimSpace(cfg.PubKey))
	if err != nil {
		return nil, fmt.Errorf("geçersiz public key: %v", err)
	}

	var remoteAddr net.Addr
	var pconn net.PacketConn
	switch strings.ToLower(cfg.Transport) {
	case "doh":
		remoteAddr = turbotunnel.DummyAddr{}
		tr := http.DefaultTransport.(*http.Transport).Clone()
		tr.Proxy = nil
		pconn, err = NewHTTPPacketConn(tr, cfg.Resolver, 32)
	case "dot":
		remoteAddr = turbotunnel.DummyAddr{}
		dialer := &tls.Dialer{NetDialer: &net.Dialer{Timeout: 15 * time.Second}}
		pconn, err = NewTLSPacketConn(cfg.Resolver, func(ctx context.Context, network, addr string) (net.Conn, error) {
			return dialer.DialContext(ctx, network, addr)
		})
	default:
		resolver := cfg.Resolver
		if resolver == "" {
			resolver = "8.8.8.8:53"
		}
		if _, _, e := net.SplitHostPort(resolver); e != nil {
			resolver = net.JoinHostPort(resolver, "53")
		}
		var addr *net.UDPAddr
		addr, err = net.ResolveUDPAddr("udp", resolver)
		if err == nil {
			remoteAddr = addr
			pconn, err = net.ListenUDP("udp", nil)
		}
	}
	if err != nil {
		return nil, fmt.Errorf("DNS taşıyıcısı açılamadı: %v", err)
	}
	pconn = NewDNSPacketConn(pconn, remoteAddr, domain)

	mtu := dnsNameCapacity(domain) - 8 - 1 - numPadding - 1
	if mtu < 80 {
		pconn.Close()
		return nil, fmt.Errorf("alan adı %s çok uzun (yalnızca %d bayt kalıyor)", domain, mtu)
	}

	conn, err := kcp.NewConn2(remoteAddr, nil, 0, 0, pconn)
	if err != nil {
		pconn.Close()
		return nil, fmt.Errorf("KCP açılamadı: %v", err)
	}
	conn.SetStreamMode(true)
	conn.SetNoDelay(0, 0, 0, 1)
	conn.SetWindowSize(turbotunnel.QueueSize/2, turbotunnel.QueueSize/2)
	if !conn.SetMtu(mtu) {
		conn.Close()
		pconn.Close()
		return nil, fmt.Errorf("MTU %d ayarlanamadı", mtu)
	}

	rw, err := noise.NewClient(conn, pubkey)
	if err != nil {
		conn.Close()
		pconn.Close()
		return nil, fmt.Errorf("Noise el sıkışması başarısız: %v", err)
	}

	smuxConfig := smux.DefaultConfig()
	smuxConfig.Version = 2
	smuxConfig.KeepAliveTimeout = idleTimeout
	smuxConfig.MaxStreamBuffer = 1 * 1024 * 1024
	sess, err := smux.Client(rw, smuxConfig)
	if err != nil {
		conn.Close()
		pconn.Close()
		return nil, fmt.Errorf("smux açılamadı: %v", err)
	}
	return &Session{pconn: pconn, conn: conn, sess: sess}, nil
}

// Open returns a new stream through the tunnel (to the server's upstream, usually SSH).
func (s *Session) Open() (net.Conn, error) { return s.sess.OpenStream() }

func (s *Session) IsClosed() bool { return s.sess.IsClosed() }

func (s *Session) Close() {
	s.sess.Close()
	s.conn.Close()
	s.pconn.Close()
}
