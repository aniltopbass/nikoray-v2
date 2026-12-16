package main

import (
	"bufio"
	"io"
	"net"
	"strings"
	"testing"
)

// fakeProxy answers the payload with resp, then sends an SSH banner.
func fakeProxy(t *testing.T, resp string) net.Conn {
	client, server := net.Pipe()
	go func() {
		r := bufio.NewReader(server)
		for {
			line, err := r.ReadString('\n')
			if err != nil {
				return
			}
			if strings.TrimSpace(line) == "" {
				break
			}
		}
		io.WriteString(server, resp+"SSH-2.0-test\r\n")
	}()
	return client
}

func TestResponseRules(t *testing.T) {
	payload := "CONNECT [host_port] [protocol][crlf][crlf]"
	base := Config{SSH: SSHConfig{Host: "srv.example", Port: 22}, Payload: payload}

	t.Run("lenient accepts any code", func(t *testing.T) {
		conn, err := injectPayload(fakeProxy(t, "HTTP/1.1 403 Forbidden\r\n\r\n"), base)
		if err != nil {
			t.Fatal(err)
		}
		banner, _ := bufio.NewReader(conn).ReadString('\n')
		if !strings.HasPrefix(banner, "SSH-2.0") {
			t.Fatalf("stream not clean: %q", banner)
		}
	})

	t.Run("strict rejects non-2xx", func(t *testing.T) {
		c := base
		c.StrictResponse = true
		if _, err := injectPayload(fakeProxy(t, "HTTP/1.1 403 Forbidden\r\n\r\n"), c); err == nil {
			t.Fatal("expected error")
		}
	})

	t.Run("rule rewrites status before strict check", func(t *testing.T) {
		c := base
		c.StrictResponse = true
		c.ResponseRules = []ResponseRule{{Find: "403 Forbidden", Replace: "200 OK"}}
		if _, err := injectPayload(fakeProxy(t, "HTTP/1.1 403 Forbidden\r\n\r\n"), c); err != nil {
			t.Fatal(err)
		}
	})

	t.Run("strict passes when no HTTP response", func(t *testing.T) {
		c := base
		c.StrictResponse = true
		if _, err := injectPayload(fakeProxy(t, ""), c); err != nil {
			t.Fatal(err)
		}
	})
}

func TestReplaceResponse(t *testing.T) {
	got := replaceResponse("HTTP/1.1 400 Bad Request", []ResponseRule{{Find: "", Replace: "x"}, {Find: "400 Bad Request", Replace: "200 OK"}})
	if got != "HTTP/1.1 200 OK" || statusCode(got) != 200 {
		t.Fatalf("got %q", got)
	}
}
