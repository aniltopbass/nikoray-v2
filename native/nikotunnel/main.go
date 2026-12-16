// nikotunnel — NikoRay's SSH family engine.
//
// Modes:
//
//	ssh      SSH over: direct TCP · HTTP proxy + payload · SSL/TLS (SNI) · WebSocket (101) ·
//	         any combination (payload before/after TLS)
//	         optionally through an upstream SOCKS5 proxy (another profile)
//	slowdns  SSH over a dnstt (DNSTT/SlowDNS) tunnel via UDP / DoH / DoT
//
// It exposes a local SOCKS5 server (CONNECT + UDP ASSOCIATE through badvpn-udpgw) that
// Xray chains to. Status events are written to stdout as JSON lines; logs go to stderr.
package main

import (
	"context"
	"encoding/json"
	"flag"
	"fmt"
	"log"
	"net"
	"os"
	"os/signal"
	"strings"
	"sync"
	"syscall"
	"time"

	"nikotunnel/internal/dnstt/client"
)

type SSHConfig struct {
	Host       string `json:"host"` // name used in payload placeholders
	Addr       string `json:"addr"` // pre-resolved IP (optional)
	Port       int    `json:"port"`
	User       string `json:"user"`
	Password   string `json:"password"`
	PrivateKey string `json:"privateKey"`
	UDPGW      string `json:"udpgw"` // e.g. 127.0.0.1:7300 (empty = no UDP)
}

type ProxyConfig struct {
	Host string `json:"host"`
	Addr string `json:"addr"`
	Port int    `json:"port"`
}

type TLSConfig struct {
	Enabled      bool   `json:"enabled"`
	SNI          string `json:"sni"`
	Insecure     bool   `json:"insecure"`
	AfterPayload bool   `json:"afterPayload"` // payload → TLS instead of TLS → payload
}

// ResponseRule rewrites a proxy / WebSocket response status line before it is judged
// (NetMod "response replacer"). Find is matched as plain text.
type ResponseRule struct {
	Find    string `json:"find"`
	Replace string `json:"replace"`
}

type Config struct {
	Mode    string        `json:"mode"`
	Listen  string        `json:"listen"`
	SSH     SSHConfig     `json:"ssh"`
	Proxy   ProxyConfig   `json:"proxy"`
	TLS     TLSConfig     `json:"tls"`
	Payload string        `json:"payload"`
	UA      string        `json:"ua"`
	DNSTT   client.Config `json:"dnstt"`
	DNS     string        `json:"dns"` // resolver used for host names, e.g. 1.1.1.1:53

	// Upstream is a SOCKS5 server (host:port) the SSH transport is dialed through, so
	// SSH can ride on another profile (NetMod "tunneling over VPN"). Empty = direct.
	Upstream string `json:"upstream"`

	// Response handling for payload / WebSocket modes.
	ResponseRules  []ResponseRule `json:"responseRules"`
	StrictResponse bool           `json:"strictResponse"` // fail unless the final response is 101 or 2xx
}

var outMu sync.Mutex

// emit writes one status event to stdout for the Android service.
func emit(kind, msg string) {
	outMu.Lock()
	defer outMu.Unlock()
	b, _ := json.Marshal(map[string]string{"t": kind, "m": msg})
	os.Stdout.Write(append(b, '\n'))
}

func logf(format string, a ...any) {
	emit("log", fmt.Sprintf(format, a...))
}

func setResolver(server string) {
	if server == "" {
		server = "1.1.1.1:53"
	}
	if _, _, err := net.SplitHostPort(server); err != nil {
		server = net.JoinHostPort(server, "53")
	}
	// Static Linux binaries on Android have no /etc/resolv.conf.
	net.DefaultResolver = &net.Resolver{
		PreferGo: true,
		Dial: func(ctx context.Context, network, _ string) (net.Conn, error) {
			d := net.Dialer{Timeout: 5 * time.Second}
			return d.DialContext(ctx, network, server)
		},
	}
}

func main() {
	cfgPath := flag.String("c", "", "config file (JSON)")
	flag.Parse()
	log.SetOutput(os.Stderr)
	log.SetFlags(0)

	data, err := os.ReadFile(*cfgPath)
	if err != nil {
		emit("error", "yapılandırma okunamadı: "+err.Error())
		os.Exit(1)
	}
	var cfg Config
	if err := json.Unmarshal(data, &cfg); err != nil {
		emit("error", "yapılandırma hatalı: "+err.Error())
		os.Exit(1)
	}
	if cfg.Listen == "" {
		cfg.Listen = "127.0.0.1:10810"
	}
	if cfg.SSH.Port == 0 {
		cfg.SSH.Port = 22
	}
	cfg.Mode = strings.ToLower(cfg.Mode)
	setResolver(cfg.DNS)

	ln, err := net.Listen("tcp", cfg.Listen)
	if err != nil {
		emit("error", "yerel port açılamadı: "+err.Error())
		os.Exit(1)
	}

	t := NewTunnel(cfg)
	if err := t.Connect(); err != nil {
		emit("error", err.Error())
		os.Exit(1)
	}
	emit("ready", cfg.Listen)
	go t.Supervise()

	sig := make(chan os.Signal, 1)
	signal.Notify(sig, syscall.SIGTERM, syscall.SIGINT)
	go func() {
		<-sig
		ln.Close()
		t.Close()
		os.Exit(0)
	}()

	// Exit when the parent app dies (stdin closes).
	go func() {
		buf := make([]byte, 1)
		for {
			if _, err := os.Stdin.Read(buf); err != nil {
				t.Close()
				os.Exit(0)
			}
		}
	}()

	serveSOCKS(ln, t)
}
