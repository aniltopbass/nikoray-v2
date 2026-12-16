package main

import (
	"strings"
	"testing"
)

func TestExpandRotate(t *testing.T) {
	rotateCounter.Store(0)
	c := Config{}
	c.SSH.Host = "srv.example.com"
	c.SSH.Port = 22
	p := "GET / HTTP/1.1[crlf]Host: [rotate=a.example.com;b.example.com;c.example.com][crlf][crlf]"
	want := []string{"a.example.com", "b.example.com", "c.example.com", "a.example.com"}
	for i, w := range want {
		got := expandPayload(p, c)
		if !strings.Contains(got, "Host: "+w+"\r\n") {
			t.Fatalf("call %d: got %q, want host %s", i, got, w)
		}
	}
}

func TestExpandRandom(t *testing.T) {
	c := Config{}
	c.SSH.Host = "srv.example.com"
	c.SSH.Port = 22
	opts := map[string]bool{"x.example.com": true, "y.example.com": true}
	for i := 0; i < 20; i++ {
		got := expandPayload("[RANDOM=x.example.com; y.example.com]", c)
		if !opts[got] {
			t.Fatalf("unexpected %q", got)
		}
	}
	if got := expandPayload("[host]:[port]", c); got != "srv.example.com:22" {
		t.Fatalf("plain tokens broke: %q", got)
	}
}
