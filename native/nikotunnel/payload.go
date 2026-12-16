package main

import (
	"bufio"
	"fmt"
	"math/rand/v2"
	"net"
	"regexp"
	"strconv"
	"strings"
	"sync/atomic"
	"time"
)

const defaultUA = "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36"

var splitRe = regexp.MustCompile(`(?i)\[(split|delay_split|instant_split|delay)\]`)

// [rotate=a;b;c] takes the next value on every connection, [random=a;b;c] a random one
// (HTTP Custom / HTTP Injector: several bug hosts in one payload).
var choiceRe = regexp.MustCompile(`(?i)\[(rotate|random)=([^\]]*)\]`)

var rotateCounter atomic.Uint64

func expandChoices(p string) string {
	if !choiceRe.MatchString(p) {
		return p
	}
	n := rotateCounter.Add(1) - 1
	return choiceRe.ReplaceAllStringFunc(p, func(m string) string {
		sm := choiceRe.FindStringSubmatch(m)
		var opts []string
		for _, o := range strings.Split(sm[2], ";") {
			if o = strings.TrimSpace(o); o != "" {
				opts = append(opts, o)
			}
		}
		if len(opts) == 0 {
			return ""
		}
		if strings.EqualFold(sm[1], "random") {
			return opts[rand.IntN(len(opts))]
		}
		return opts[n%uint64(len(opts))]
	})
}

// expandPayload fills HTTP Custom / HTTP Injector placeholders.
func expandPayload(p string, c Config) string {
	host := c.SSH.Host
	hp := net.JoinHostPort(host, strconv.Itoa(c.SSH.Port))
	ua := c.UA
	if ua == "" {
		ua = defaultUA
	}
	r := strings.NewReplacer(
		"[real_raw]", "CONNECT "+hp+" HTTP/1.1\r\nHost: "+host+"\r\n\r\n",
		"[raw]", "CONNECT "+hp+" HTTP/1.1",
		"[netData]", "CONNECT "+hp+" HTTP/1.1",
		"[host_port]", hp,
		"[ssh]", hp,
		"[host]", host,
		"[port]", strconv.Itoa(c.SSH.Port),
		"[protocol]", "HTTP/1.1",
		"[ua]", ua,
		"[user_agent]", ua,
		"[crlf]", "\r\n",
		"[lfcr]", "\n\r",
		"[lf]", "\n",
		"[cr]", "\r",
		`\r\n`, "\r\n",
		`\n`, "\n",
		`\r`, "\r",
	)
	return r.Replace(expandChoices(p))
}

// replaceResponse applies the profile's response rules to one status line.
func replaceResponse(status string, rules []ResponseRule) string {
	for _, r := range rules {
		if r.Find != "" && strings.Contains(status, r.Find) {
			status = strings.ReplaceAll(status, r.Find, r.Replace)
		}
	}
	return status
}

func statusCode(status string) int {
	if f := strings.Fields(status); len(f) >= 2 {
		code, _ := strconv.Atoi(f[1])
		return code
	}
	return 0
}

// injectPayload sends the payload (honouring split markers) and consumes the
// proxy / WebSocket responses so the SSH handshake starts on a clean stream.
func injectPayload(conn net.Conn, c Config) (net.Conn, error) {
	full := expandPayload(c.Payload, c)
	idx := splitRe.FindAllStringSubmatchIndex(full, -1)
	parts := []string{}
	delays := []time.Duration{}
	last := 0
	for _, m := range idx {
		parts = append(parts, full[last:m[0]])
		switch strings.ToLower(full[m[2]:m[3]]) {
		case "delay_split", "delay":
			delays = append(delays, 1500*time.Millisecond)
		case "instant_split":
			delays = append(delays, 0)
		default:
			delays = append(delays, 200*time.Millisecond)
		}
		last = m[1]
	}
	parts = append(parts, full[last:])

	first := strings.SplitN(full, "\r\n", 2)[0]
	logf("Payload gönderiliyor: %s", strings.TrimSpace(first))
	for i, part := range parts {
		if part != "" {
			if _, err := conn.Write([]byte(part)); err != nil {
				return nil, fmt.Errorf("payload gönderilemedi: %v", err)
			}
		}
		if i < len(delays) && delays[i] > 0 {
			time.Sleep(delays[i])
		}
	}

	br := bufio.NewReaderSize(conn, 32*1024)
	lastCode := -1 // -1: the server sent no HTTP response at all
	conn.SetReadDeadline(time.Now().Add(20 * time.Second))
	defer conn.SetReadDeadline(time.Time{})
	for i := 0; i < 6; i++ {
		head, err := br.Peek(4)
		if err != nil {
			return nil, fmt.Errorf("payload yanıtı alınamadı: %v", err)
		}
		if string(head) != "HTTP" {
			break // SSH banner or raw data — let SSH handle it
		}
		status, err := br.ReadString('\n')
		if err != nil {
			return nil, fmt.Errorf("payload yanıtı okunamadı: %v", err)
		}
		status = strings.TrimSpace(status)
		for {
			line, err := br.ReadString('\n')
			if err != nil {
				return nil, fmt.Errorf("payload yanıtı okunamadı: %v", err)
			}
			if strings.TrimSpace(line) == "" {
				break
			}
		}
		if replaced := replaceResponse(status, c.ResponseRules); replaced != status {
			logf("Yanıt: %s → %s", status, replaced)
			status = replaced
		} else {
			logf("Yanıt: %s", status)
		}
		code := statusCode(status)
		lastCode = code
		ok := code == 101 || (code >= 200 && code < 300)
		if !ok && !c.StrictResponse {
			logf("Beklenmeyen yanıt kodu %d — devam ediliyor", code)
		}
		// Split payloads may produce several responses; consume any that are already buffered
		// or arrive shortly after.
		if br.Buffered() == 0 {
			conn.SetReadDeadline(time.Now().Add(1500 * time.Millisecond))
			if _, err := br.Peek(1); err != nil {
				if ne, isNet := err.(net.Error); isNet && ne.Timeout() {
					break
				}
				return nil, fmt.Errorf("bağlantı kapandı: %v", err)
			}
			conn.SetReadDeadline(time.Now().Add(20 * time.Second))
		}
	}
	if c.StrictResponse && lastCode != -1 && lastCode != 101 && (lastCode < 200 || lastCode >= 300) {
		return nil, fmt.Errorf("sunucu yanıtı kabul edilmedi (kod %d); yanıt değiştirici kurallarını kontrol edin", lastCode)
	}
	return &bufConn{Conn: conn, r: br}, nil
}
