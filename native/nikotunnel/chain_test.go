package main

import (
	"encoding/binary"
	"fmt"
	"io"
	"net"
	"net/http"
	"sync/atomic"
	"testing"
)

// plainSOCKS is a minimal no-auth SOCKS5 CONNECT server that counts connections.
func plainSOCKS(t *testing.T, hits *int32) string {
	ln := listen(t)
	go func() {
		for {
			c, err := ln.Accept()
			if err != nil {
				return
			}
			go func(c net.Conn) {
				defer c.Close()
				b := make([]byte, 3)
				if _, err := io.ReadFull(c, b); err != nil {
					return
				}
				c.Write([]byte{5, 0})
				h := make([]byte, 4)
				if _, err := io.ReadFull(c, h); err != nil {
					return
				}
				addr, err := readSocksAddr(c, h[3])
				if err != nil {
					return
				}
				up, err := net.Dial("tcp", addr)
				if err != nil {
					c.Write([]byte{5, 5, 0, 1, 0, 0, 0, 0, 0, 0})
					return
				}
				defer up.Close()
				atomic.AddInt32(hits, 1)
				c.Write(binary.BigEndian.AppendUint16([]byte{5, 0, 0, 1, 127, 0, 0, 1}, 0))
				go io.Copy(up, c)
				io.Copy(c, up)
			}(c)
		}
	}()
	t.Cleanup(func() { ln.Close() })
	return ln.Addr().String()
}

func TestSSHThroughUpstream(t *testing.T) {
	sshPort := startSSH(t)
	web := listen(t)
	go http.Serve(web, http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) { fmt.Fprint(w, "chained") }))
	var hits int32
	up := plainSOCKS(t, &hits)

	cfg := Config{Mode: "ssh", Upstream: up, SSH: SSHConfig{Host: "127.0.0.1", Port: sshPort, User: "u", Password: "p"}}
	tun := NewTunnel(cfg)
	if err := tun.Connect(); err != nil {
		t.Fatalf("connect: %v", err)
	}
	defer tun.Close()
	if atomic.LoadInt32(&hits) != 1 {
		t.Fatalf("upstream used %d times, want 1", hits)
	}
	ln := listen(t)
	defer ln.Close()
	go serveSOCKS(ln, tun)
	if got := socksGet(t, ln.Addr().String(), "http://"+web.Addr().String()); got != "chained" {
		t.Fatalf("http got %q", got)
	}

	t.Run("dead upstream fails", func(t *testing.T) {
		dead := listen(t)
		addr := dead.Addr().String()
		dead.Close()
		cfg.Upstream = addr
		if err := NewTunnel(cfg).Connect(); err == nil {
			t.Fatal("expected error")
		}
	})
}
