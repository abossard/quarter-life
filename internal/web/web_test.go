package web

import (
	"bufio"
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log"
	"net"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/coder/websocket"

	"quarterlife/internal/hub"
	"quarterlife/internal/voice"
	"quarterlife/internal/world"
)

// keep is a TUIOS where nothing happens.
type keep struct{ hub.Backend }

func (keep) Join(first func(world.Tuios, []world.Message), _ func(world.Message)) {
	first(world.Tuios{Connected: true}, nil)
}
func (keep) Leave() {}

type mute struct{ hub.Speaker }

func (mute) Status() voice.Status { return voice.Status{} }

type notes struct {
	mu sync.Mutex
	b  bytes.Buffer
}

func (n *notes) Write(b []byte) (int, error) { n.mu.Lock(); defer n.mu.Unlock(); return n.b.Write(b) }
func (n *notes) String() string              { n.mu.Lock(); defer n.mu.Unlock(); return n.b.String() }

type rig struct {
	t      *testing.T
	server *Server
	host   string
	dir    string
	said   *notes
	stop   func()
}

func copyPack(t *testing.T) string {
	t.Helper()
	dir := filepath.Join(t.TempDir(), "web")
	if err := os.CopyFS(dir, os.DirFS("testdata/pack")); err != nil {
		t.Fatal(err)
	}
	return dir
}

func newRig(t *testing.T, change func(*Options)) *rig {
	t.Helper()
	r := &rig{t: t, dir: copyPack(t), said: &notes{}}
	pack, err := OpenPack(r.dir)
	if err != nil {
		t.Fatal(err)
	}
	o := Options{Pack: pack, Hub: hub.New(keep{}, mute{}), Say: func(text string) { fmt.Fprintln(r.said, text) }}
	if change != nil {
		change(&o)
	}
	l, err := hub.Listen(0)
	if err != nil {
		t.Fatal(err)
	}
	if r.server, err = New(o, l); err != nil {
		t.Fatal(err)
	}
	r.host = l.Addr().String()
	ctx, cancel := context.WithCancel(context.Background())
	done := make(chan error, 1)
	go func() { done <- r.server.Serve(ctx, l) }()
	r.stop = sync.OnceFunc(func() {
		cancel()
		select {
		case err := <-done:
			if err != nil {
				t.Errorf("serve: %v", err)
			}
		case <-time.After(20 * time.Second):
			t.Error("the server does not end")
		}
	})
	t.Cleanup(r.stop)
	return r
}

type reply struct {
	status int
	head   http.Header
	body   string
}

// ask sends a request as it stands, because no client of Go would send the odd ones. "HOST" stands for the right host.
func (r *rig) ask(method, target, body string, head ...string) reply {
	r.t.Helper()
	c, err := net.DialTimeout("tcp", r.host, 5*time.Second)
	if err != nil {
		r.t.Fatal(err)
	}
	defer c.Close()
	_ = c.SetDeadline(time.Now().Add(20 * time.Second))
	text := method + " " + target + " HTTP/1.1\r\n"
	if !strings.Contains(strings.Join(head, "\n"), "Host:") {
		text += "Host: " + r.host + "\r\n"
	}
	for _, h := range head {
		if h != "" {
			text += strings.ReplaceAll(h, "HOST", r.host) + "\r\n"
		}
	}
	if body != "" {
		text += fmt.Sprintf("Content-Length: %d\r\n", len(body))
	}
	if _, err := io.WriteString(c, text+"Connection: close\r\n\r\n"+body); err != nil {
		r.t.Fatal(err)
	}
	res, err := http.ReadResponse(bufio.NewReader(c), &http.Request{Method: method})
	if err != nil {
		r.t.Fatalf("%s %q: %v", method, target, err)
	}
	defer res.Body.Close()
	b, err := io.ReadAll(res.Body)
	if err != nil {
		r.t.Fatalf("%s %q: %v", method, target, err)
	}
	return reply{res.StatusCode, res.Header, string(b)}
}

const ownOrigin = "Origin: http://HOST"

// enter gives the token, or the code of the refusal.
func (r *rig) enter(secret string) (token, code string) {
	r.t.Helper()
	a := r.ask("POST", "/enter", secret, ownOrigin)
	var out struct{ Token, Error, Message string }
	if err := json.Unmarshal([]byte(a.body), &out); err != nil {
		r.t.Fatalf("%d %s: %v", a.status, a.body, err)
	}
	if (a.status == http.StatusOK) != (out.Token != "") || (out.Error == "") != (out.Message == "") || a.head.Get("Cache-Control") != "no-store" {
		r.t.Errorf("/enter says %d %s", a.status, a.body)
	}
	return out.Token, out.Error
}

func (r *rig) key() string {
	r.t.Helper()
	u, err := url.Parse(r.server.Address())
	if err != nil || u.Fragment == "" || u.Host != r.host || u.Path != "/" {
		r.t.Fatalf("the address is %s", r.server.Address())
	}
	return u.Fragment
}

// tab is the line of a page.
type tab struct {
	t *testing.T
	c *websocket.Conn
}

func (r *rig) dial(token string, head map[string]string) (*websocket.Conn, int, error) {
	r.t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()
	o := &websocket.DialOptions{HTTPHeader: http.Header{"Origin": {"http://" + r.host}}}
	for k, v := range head {
		switch {
		case k == "Host":
			o.Host = v
		case v == "":
			o.HTTPHeader.Del(k)
		default:
			o.HTTPHeader.Set(k, v)
		}
	}
	c, res, err := websocket.Dial(ctx, "ws://"+r.host+"/ws?token="+url.QueryEscape(token), o)
	status := 0
	if res != nil {
		status = res.StatusCode
	}
	return c, status, err
}

// play opens a line and says hello, as the game does.
func (r *rig) play(token string) tab {
	r.t.Helper()
	c, _, err := r.dial(token, nil)
	if err != nil {
		r.t.Fatal(err)
	}
	r.t.Cleanup(func() { _ = c.CloseNow() })
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()
	_, b, err := c.Read(ctx)
	var h struct{ Type, Token string }
	if err != nil || json.Unmarshal(b, &h) != nil || h.Type != "hello" || h.Token != token {
		r.t.Fatalf("hello is %q, %v", b, err)
	}
	if err := c.Write(ctx, websocket.MessageText, []byte(`{"type":"hello","v":1}`)); err != nil {
		r.t.Fatal(err)
	}
	return tab{r.t, c}
}

// closed waits for the end of the line and gives why.
func (w tab) closed() (websocket.StatusCode, string) {
	w.t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()
	for {
		if _, _, err := w.c.Read(ctx); err != nil {
			var e websocket.CloseError
			if !errors.As(err, &e) {
				w.t.Fatalf("the line ended with %v", err)
			}
			return e.Code, e.Reason
		}
	}
}

// refused says with which code a line with this token is closed.
func (r *rig) refused(token string) websocket.StatusCode {
	r.t.Helper()
	c, _, err := r.dial(token, nil)
	if err != nil {
		r.t.Fatal(err)
	}
	code, why := tab{r.t, c}.closed()
	if why == "" {
		r.t.Errorf("a line is closed with %d and no reason", code)
	}
	return code
}

func TestFiles(t *testing.T) {
	r := newRig(t, nil)
	for target, want := range map[string][2]string{
		"/":                     {"text/html; charset=utf-8", "Stand-in"},
		"/?reload":              {"text/html; charset=utf-8", "Stand-in"},
		"/index.html":           {"text/html; charset=utf-8", "Stand-in"},
		"/play.js":              {"text/javascript; charset=utf-8", "WebSocket"},
		"/page.css":             {"text/css; charset=utf-8", "background"},
		"/pack.json":            {"application/json", "show.json"},
		"/p/index.wasm.0.bin":   {"application/octet-stream", "eight by"},
		"/p%2findex.wasm.1.bin": {"application/octet-stream", "tes more"},
	} {
		a := r.ask("GET", target, "")
		if a.status != http.StatusOK || a.head.Get("Content-Type") != want[0] || !strings.Contains(a.body, want[1]) {
			t.Errorf("%s: %d %v %q", target, a.status, a.head, a.body)
		}
		if a.head.Get("Cache-Control") != "no-cache" || a.head.Get("Etag") == "" {
			t.Errorf("%s cannot be kept: %v", target, a.head)
		}
		tag := "If-None-Match: " + a.head.Get("Etag")
		if again := r.ask("GET", target, "", tag); again.status != http.StatusNotModified || again.body != "" {
			t.Errorf("%s is loaded again: %d", target, again.status)
		}
		if head := r.ask("HEAD", target, ""); head.status != http.StatusOK || head.body != "" || head.head.Get("Content-Length") != fmt.Sprint(len(a.body)) {
			t.Errorf("HEAD %s: %d %v", target, head.status, head.head)
		}
	}
	// A new pack is seen at once.
	old := r.ask("GET", "/page.css", "")
	if err := os.WriteFile(filepath.Join(r.dir, "page.css"), []byte("new"), 0o644); err != nil {
		t.Fatal(err)
	}
	if a := r.ask("GET", "/page.css", "", "If-None-Match: "+old.head.Get("Etag")); a.status != http.StatusOK || a.body != "new" {
		t.Errorf("a changed file: %d %q", a.status, a.body)
	}
	for _, method := range []string{"POST", "PUT", "DELETE", "OPTIONS", "PATCH", "TRACE"} {
		if a := r.ask(method, "/play.js", ""); a.status != http.StatusMethodNotAllowed || a.head.Get("Allow") != "GET, HEAD" {
			t.Errorf("%s: %d %v", method, a.status, a.head)
		}
	}
}

func TestNothingOutsideOfThePack(t *testing.T) {
	r := newRig(t, nil)
	outside := filepath.Dir(r.dir)
	write := func(path string) {
		t.Helper()
		if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(path, []byte("SECRET"), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	write(filepath.Join(outside, "secret.txt"))
	write(filepath.Join(outside, "web-secret", "secret.txt"))
	write(filepath.Join(r.dir, ".env"))
	write(filepath.Join(r.dir, "p", ".hidden"))
	write(filepath.Join(r.dir, ".git", "config"))
	for name, to := range map[string]string{
		"file.txt": filepath.Join(outside, "secret.txt"), "near.txt": "../secret.txt", "folder": outside, "root": "/", "p/up": "../..", "loop": "loop",
	} {
		if err := os.Symlink(to, filepath.Join(r.dir, name)); err != nil {
			t.Fatal(err)
		}
	}
	targets := []string{"/..", "/../secret.txt", "/%2e%2e/secret.txt", "/..%2fsecret.txt", "/p/../../secret.txt", "/p/%2e%2e/%2e%2e/secret.txt", "/../web-secret/secret.txt",
		"/..%5csecret.txt", "/p%5c..%5c..%5csecret.txt", "//etc/passwd", "/" + outside + "/secret.txt", "/%2fetc%2fpasswd", "/C:%5cWindows%5cwin.ini", "/C:/Windows/win.ini",
		"/file.txt", "/near.txt", "/folder/secret.txt", "/root/etc/passwd", "/p/up/secret.txt", "/loop",
		"/.env", "/p/.hidden", "/.git/config", "/./play.js", "/p/./index.wasm.0.bin",
		"/p", "/p/", "/folder", "/play.js/", "/play.js%00", "/play.js%00.txt", "/index.html::$DATA", "/nothing", "/%ff"}
	if runtime.GOOS != "windows" {
		if err := mkfifo(filepath.Join(r.dir, "pipe.js")); err != nil {
			t.Fatal(err)
		}
		targets = append(targets, "/pipe.js")
	}
	for _, target := range targets {
		a := r.ask("GET", target, "")
		if a.status != http.StatusNotFound || a.body != "There is nothing here.\n" {
			t.Errorf("%s: %d %q", target, a.status, a.body)
		}
		if a.head.Get("Cache-Control") != "no-store" {
			t.Errorf("%s: a refusal may be kept", target)
		}
	}
	// The form for proxies does not lead anywhere else either.
	if a := r.ask("GET", "http://example.com/play.js", "", "Host: HOST"); a.status != http.StatusForbidden {
		t.Errorf("a request for another server: %d", a.status)
	}
}

func TestEveryAnswerIsProtected(t *testing.T) {
	r := newRig(t, nil)
	for name, a := range map[string]reply{
		"the page": r.ask("GET", "/", ""), "a part": r.ask("GET", "/p/index.wasm.0.bin", ""), "nothing": r.ask("GET", "/nothing", ""),
		"bridge.json": r.ask("GET", "/bridge.json", ""), "a wrong key": r.ask("POST", "/enter", "x", ownOrigin), "a good key": r.ask("POST", "/enter", r.key(), ownOrigin),
		"a foreign page": r.ask("POST", "/enter", "x", "Origin: http://evil.example"), "a foreign name": r.ask("GET", "/", "", "Host: evil.example"),
		"no WebSocket": r.ask("GET", "/ws", "", ownOrigin), "no file": r.ask("OPTIONS", "*", "", "Host: evil.example"),
	} {
		csp := a.head.Get("Content-Security-Policy")
		for _, want := range []string{"default-src 'none'", "script-src 'self' 'wasm-unsafe-eval';", "worker-src 'self';", "frame-ancestors 'none'", "base-uri 'none'", "style-src 'self';"} {
			if !strings.Contains(csp, want) {
				t.Errorf("%s: the policy has no %s: %s", name, want, csp)
			}
		}
		if strings.Contains(csp, "unsafe-inline") || strings.Contains(csp, "'unsafe-eval'") || strings.Contains(csp, "*") || strings.Contains(csp, "evil") {
			t.Errorf("%s: the policy is too weak: %s", name, csp)
		}
		for k, want := range map[string]string{"Cross-Origin-Opener-Policy": "same-origin", "Cross-Origin-Embedder-Policy": "require-corp", "Cross-Origin-Resource-Policy": "same-origin",
			"X-Content-Type-Options": "nosniff", "Referrer-Policy": "same-origin", "X-Frame-Options": "DENY"} {
			if a.head.Get(k) != want {
				t.Errorf("%s: %s is %q", name, k, a.head.Get(k))
			}
		}
		for k := range a.head {
			if strings.HasPrefix(k, "Access-Control-") || k == "Set-Cookie" || k == "Server" {
				t.Errorf("%s has %s", name, k)
			}
		}
	}
	if csp := r.ask("GET", "/", "").head.Get("Content-Security-Policy"); !strings.Contains(csp, "connect-src 'self' ws://"+r.host+";") {
		t.Errorf("the page cannot open its line: %s", csp)
	}
}

func TestBridgeJSON(t *testing.T) {
	r := newRig(t, nil)
	for _, demo := range []bool{false, true} {
		r.server.o.Hub.Demo = demo
		if a := r.ask("GET", "/bridge.json", ""); a.status != http.StatusOK || strings.TrimSpace(a.body) != fmt.Sprintf(`{"bridge":%q,"demo":%t}`, hub.Version, demo) ||
			a.head.Get("Cache-Control") != "no-store" || a.head.Get("Content-Type") != "application/json" {
			t.Errorf("%d %v %s", a.status, a.head, a.body)
		}
	}
	if a := r.ask("POST", "/bridge.json", "x"); a.status != http.StatusMethodNotAllowed {
		t.Errorf("POST: %d", a.status)
	}
}

// A name of somebody else that points to 127.0.0.1 makes their page ours for the browser. Only the Host gives it away.
func TestForeignNames(t *testing.T) {
	r := newRig(t, nil)
	port := r.host[strings.Index(r.host, ":"):]
	for host, good := range map[string]bool{
		r.host: true, "localhost" + port: false,
		"evil.example" + port: false, "127.0.0.1": false, "localhost": false, "127.0.0.1:1": false, "127.0.0.1.evil.example" + port: false, "localhost." + port: false,
		"[::1]" + port: false, "0.0.0.0" + port: false, "127.1" + port: false, "2130706433" + port: false, "": false,
	} {
		for _, target := range []string{"/", "/play.js", "/bridge.json"} {
			if a := r.ask("GET", target, "", "Host: "+host); (a.status == http.StatusOK) != good || !good && a.status != http.StatusForbidden {
				t.Errorf("Host %q, %s: %d", host, target, a.status)
			}
		}
		// Their page has their origin, so it looks right in itself.
		key := r.key()
		a := r.ask("POST", "/enter", key, "Host: "+host, "Origin: http://"+host)
		if (a.status == http.StatusOK) != good || !good && a.status != http.StatusForbidden {
			t.Errorf("Host %q, /enter: %d %s", host, a.status, a.body)
		}
		if good || host == "" {
			continue
		}
		token, _ := r.enter(key) // The refused request has not used it up.
		if _, status, err := r.dial(token, map[string]string{"Host": host, "Origin": "http://" + host}); err == nil || status != http.StatusForbidden {
			t.Errorf("Host %q, /ws: %d, %v", host, status, err)
		}
	}
	// The program of another user can answer on [::1], the other localhost, and the browser takes its page and ours for one.
	if a := r.ask("GET", "/", "", "Host: localhost"+port); !strings.Contains(a.body, r.server.URL()) {
		t.Errorf("localhost says %q", a.body)
	}
	if a := r.ask("GET", "/", "", "Host: HOST", "Host: evil.example"); a.status != http.StatusBadRequest {
		t.Errorf("two hosts: %d", a.status)
	}
}

func TestForeignPages(t *testing.T) {
	r := newRig(t, nil)
	port := r.host[strings.Index(r.host, ":"):]
	key := r.key()
	origins := []string{"http://evil.example", "http://evil.example" + port, "null", "http://127.0.0.1:3000", "http://127.0.0.1", "https://" + r.host, "http://localhost" + port,
		"http://" + r.host + "/", "HTTP://" + r.host, "http://" + r.host + ".evil.example", "http://" + r.host + "@evil.example", "file://", " "}
	for _, origin := range origins {
		if a := r.ask("POST", "/enter", key, "Origin: "+origin); a.status != http.StatusForbidden || strings.Contains(a.body, "token") {
			t.Errorf("/enter from %s: %d %s", origin, a.status, a.body)
		}
		if a := r.ask("GET", "/play.js", "", "Origin: "+origin); a.status != http.StatusForbidden {
			t.Errorf("a file for %s: %d", origin, a.status)
		}
	}
	if a := r.ask("POST", "/enter", key); a.status != http.StatusForbidden {
		t.Errorf("/enter without an origin: %d", a.status)
	}
	if a := r.ask("POST", "/enter", key, ownOrigin, "Origin: http://evil.example"); a.status != http.StatusForbidden {
		t.Errorf("/enter with two origins: %d", a.status)
	}
	token, code := r.enter(key)
	if token == "" {
		t.Fatalf("one of them used the key up: %s", code)
	}
	for _, origin := range append(origins, "") {
		if c, status, err := r.dial(token, map[string]string{"Origin": strings.TrimSpace(origin)}); err == nil || status != http.StatusForbidden {
			t.Errorf("/ws from %q: %d, %v", origin, status, err)
			_ = c.CloseNow()
		}
	}
	// None of them has disturbed the one who may.
	r.play(token)

	// What the browser says about who asks.
	for _, c := range []struct {
		head string
		good bool
	}{
		{"Sec-Fetch-Site: same-origin", true},
		{"Sec-Fetch-Site: none", true},
		{"Sec-Fetch-Site: cross-site", false},
		{"Sec-Fetch-Site: same-site", false}, // A server on another port of 127.0.0.1.
		{"Sec-Fetch-Site: cross-site\r\nSec-Fetch-Mode: no-cors\r\nSec-Fetch-Dest: script", false},
		{"Sec-Fetch-Site: cross-site\r\nSec-Fetch-Mode: navigate\r\nSec-Fetch-Dest: iframe", false},
		{"Sec-Fetch-Site: cross-site\r\nSec-Fetch-Mode: navigate\r\nSec-Fetch-Dest: document", true},
		{"Service-Worker: script", false},
		{"Sec-Purpose: prefetch;prerender", false},
	} {
		if a := r.ask("GET", "/play.js", "", c.head); (a.status == http.StatusOK) != c.good {
			t.Errorf("%s: %d", c.head, a.status)
		}
	}
	if a := r.ask("POST", "/enter", r.key(), ownOrigin, "Sec-Fetch-Site: cross-site", "Sec-Fetch-Mode: navigate", "Sec-Fetch-Dest: document"); a.status != http.StatusForbidden {
		t.Errorf("a form of another page: %d", a.status)
	}
}

func TestTheKeyOpensOnce(t *testing.T) {
	r := newRig(t, nil)
	now := time.Now()
	var mu sync.Mutex
	r.server.door.now = func() time.Time { mu.Lock(); defer mu.Unlock(); return now }
	wait := func(d time.Duration) { mu.Lock(); now = now.Add(d); mu.Unlock() }

	key := r.key()
	if len(key) < 26 {
		t.Errorf("the key %s is short", key)
	}
	if _, code := r.enter("ABCDEFGHIJKLMNOPQRSTUVWXYZ"); code != "unknown" {
		t.Errorf("a made-up key: %s", code)
	}
	if _, code := r.enter(key[:len(key)-1]); code != "unknown" {
		t.Errorf("most of a key: %s", code)
	}
	for length, status := range map[int]int{0: http.StatusUnauthorized, maxSecret: http.StatusUnauthorized, maxSecret + 1: http.StatusBadRequest} {
		if a := r.ask("POST", "/enter", strings.Repeat("x", length), ownOrigin); a.status != status {
			t.Errorf("%d bytes as a key: %d", length, a.status)
		}
	}
	if a := r.ask("GET", "/enter?"+key, "", ownOrigin); a.status != http.StatusMethodNotAllowed || a.head.Get("Allow") != "POST" {
		t.Errorf("GET /enter: %d", a.status)
	}
	token, _ := r.enter(key + "\n")
	if token == "" || token == key {
		t.Fatalf("the token is %q", token)
	}
	playing := r.play(token)

	// Somebody else read the key, and one of the two is a thief. So nobody stays.
	if stolen, code := r.enter(key); stolen != "" || code != "used" {
		t.Errorf("the second time: %q %s", stolen, code)
	}
	if code, why := playing.closed(); code != 4003 || !strings.Contains(why, "Enter") {
		t.Errorf("the game is closed with %d %q", code, why)
	}
	if code := r.refused(token); code != 4003 {
		t.Errorf("the token of a key that two had: %d", code)
	}
	if _, code := r.enter(token); code != "unknown" {
		t.Errorf("the token of a key that two had: %s", code)
	}
	if !strings.Contains(r.said.String(), "used twice") {
		t.Errorf("the person hears only %q", r.said)
	}
	// A new key helps.
	fresh, _ := r.enter(r.key())
	r.play(fresh)

	slow := r.key()
	wait(keyLife - time.Second)
	if token, code := r.enter(slow); token == "" {
		t.Errorf("a key that is nearly too old: %s", code)
	}
	slow = r.key()
	wait(keyLife + time.Second)
	if _, code := r.enter(slow); code != "late" {
		t.Errorf("a key that is too old: %s", code)
	}
	if _, code := r.enter(key); code != "late" {
		t.Errorf("the first key much later: %s", code)
	}
	r.play(fresh2(t, r, fresh))
}

// fresh2 loads the page again.
func fresh2(t *testing.T, r *rig, token string) string {
	t.Helper()
	next, code := r.enter(token)
	if next == "" || next == token {
		t.Fatalf("a reload gets %q, %s", next, code)
	}
	return next
}

func TestReload(t *testing.T) {
	r := newRig(t, nil)
	first, _ := r.enter(r.key())
	a := r.play(first)
	_ = a.c.CloseNow()
	// Pressed twice: the page of the first reload never got its answer.
	lost := fresh2(t, r, first)
	second := fresh2(t, r, first)
	b := r.play(second)
	for _, old := range []string{first, lost} {
		if _, code := r.enter(old); code != "moved" {
			t.Errorf("an older load of the page: %s", code)
		}
	}
	// The line breaks, and the game calls again with what it has.
	_ = b.c.CloseNow()
	r.play(second)
	// A page of an earlier start of the bridge.
	other := newRig(t, nil)
	if _, code := other.enter(second); code != "unknown" {
		t.Errorf("a token of another bridge: %s", code)
	}
	if code := other.refused(second); code != 4003 {
		t.Errorf("a token of another bridge: %d", code)
	}
}

func TestANewTabTakesTheSeat(t *testing.T) {
	r := newRig(t, nil)
	one, _ := r.enter(r.key())
	first := r.play(one)
	two, _ := r.enter(r.key())
	// The new page loads for a while. Until it is there, the old one plays on, and may even call again.
	_ = first.c.CloseNow()
	first = r.play(one)
	second := r.play(two)
	if code, why := first.closed(); code != 4001 || !strings.Contains(why, "another tab") {
		t.Errorf("the old tab is closed with %d %q", code, why)
	}
	if code := r.refused(one); code != 4001 {
		t.Errorf("the old tab calls again: %d", code)
	}
	if _, code := r.enter(one); code != "moved" {
		t.Errorf("the old tab is loaded again: %s", code)
	}
	if !strings.Contains(r.said.String(), "goes on in another tab") {
		t.Errorf("the person hears only %q", r.said)
	}
	// A copy of a tab has its token. The same rule holds.
	three := fresh2(t, r, two)
	third := r.play(three)
	if code, _ := second.closed(); code != 4001 {
		t.Errorf("a tab that was copied: %d", code)
	}
	// Whoever only knocks with a good token and does not open a line disturbs nobody.
	four := fresh2(t, r, three)
	if a := r.ask("GET", "/ws?token="+four, "", ownOrigin); a.status != http.StatusUpgradeRequired {
		t.Errorf("no WebSocket: %d", a.status)
	}
	if a := r.ask("POST", "/ws?token="+four, "", ownOrigin, "Upgrade: websocket"); a.status != http.StatusMethodNotAllowed {
		t.Errorf("POST /ws: %d", a.status)
	}
	if _, code := r.enter(three); code != "" {
		t.Errorf("a request that was no line ended a token: %s", code)
	}
	r.stop()
	if code, _ := third.closed(); code != websocket.StatusGoingAway {
		t.Errorf("the end of the bridge: %d", code)
	}
}

// A tab that sleeps does not answer when it has to go.
func TestATabThatHangs(t *testing.T) {
	r := newRig(t, nil)
	token, _ := r.enter(r.key())
	c, err := net.Dial("tcp", r.host)
	if err != nil {
		t.Fatal(err)
	}
	defer c.Close()
	fmt.Fprintf(c, "GET /ws?token=%s HTTP/1.1\r\nHost: %s\r\nOrigin: http://%s\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Version: 13\r\nSec-WebSocket-Key: MDEyMzQ1Njc4OWFiY2RlZg==\r\n\r\n", token, r.host, r.host)
	if line, err := bufio.NewReader(c).ReadString('\n'); err != nil || !strings.Contains(line, "101") {
		t.Fatalf("%q, %v", line, err)
	}
	next, _ := r.enter(r.key())
	start := time.Now()
	r.play(next)
	if took := time.Since(start); took > 8*time.Second {
		t.Errorf("the new tab waited for %s", took)
	}
}

// Many tabs at once: one has the seat in the end, and the others know why not.
func TestManyTabsAtOnce(t *testing.T) {
	r := newRig(t, nil)
	const tabs = 12
	tokens := make([]string, tabs)
	for i := range tokens {
		tokens[i], _ = r.enter(r.key())
	}
	var wg sync.WaitGroup
	codes := make([]websocket.StatusCode, tabs)
	settled := make(chan struct{})
	for i, token := range tokens {
		wg.Go(func() {
			ctx, cancel := context.WithTimeout(t.Context(), 30*time.Second)
			defer cancel()
			c, _, err := websocket.Dial(ctx, "ws://"+r.host+"/ws?token="+token, &websocket.DialOptions{HTTPHeader: http.Header{"Origin": {"http://" + r.host}}})
			if err != nil {
				t.Errorf("tab %d: %v", i, err)
				return
			}
			defer c.CloseNow()
			go func() {
				select {
				case <-settled:
					time.Sleep(500 * time.Millisecond) // Whoever still has a line by then keeps it.
					cancel()
				case <-ctx.Done():
				}
			}()
			for err == nil {
				_, _, err = c.Read(ctx)
			}
			codes[i] = websocket.CloseStatus(err)
		})
	}
	// The newest token wins, whoever comes first.
	for deadline := time.Now().Add(20 * time.Second); ; time.Sleep(20 * time.Millisecond) {
		if p := r.server.playing.Load(); p != nil && *p == tabs || time.Now().After(deadline) {
			break
		}
	}
	time.Sleep(200 * time.Millisecond)
	close(settled)
	wg.Wait()
	for i, code := range codes {
		if want := websocket.StatusCode(4001); i < tabs-1 && code != want || i == tabs-1 && code != -1 {
			t.Errorf("tab %d ended with %d", i, code)
		}
	}
}

func TestSecretsStayInside(t *testing.T) {
	var logged notes
	log.SetOutput(&logged)
	defer log.SetOutput(os.Stderr)
	r := newRig(t, nil)
	key := r.key()
	token, _ := r.enter(key)
	next := fresh2(t, r, token)
	r.play(next)
	seen := ""
	for _, a := range []reply{
		r.ask("GET", "/ws?token="+next, ""), r.ask("GET", "/ws?token="+next, "", ownOrigin), r.ask("GET", "/ws?token="+next+";x", "", "Origin: http://evil.example"),
		r.ask("GET", "/"+next, ""), r.ask("GET", "/?"+next, ""), r.ask("POST", "/enter", next+"x", ownOrigin), r.ask("POST", "/enter", next, "Origin: null"),
		r.ask("POST", "/enter", token, ownOrigin), r.ask("POST", "/enter", key, ownOrigin), r.ask("GET", "/", "", "Referer: http://HOST/#"+key), r.ask("GET", "/", "", "Host: "+next),
	} {
		seen += fmt.Sprint(a.head, a.body)
	}
	code := r.refused(next)
	seen += fmt.Sprint(code) + r.said.String() + logged.String()
	for name, secret := range map[string]string{"the key": key, "the first token": token, "the token": next} {
		if strings.Contains(seen, secret) {
			t.Errorf("%s is in\n%s", name, seen)
		}
	}
}

func TestSlowClients(t *testing.T) {
	t.Parallel()
	r := newRig(t, nil)
	hold := func(first string) net.Conn {
		t.Helper()
		c, err := net.Dial("tcp", r.host)
		if err != nil {
			t.Fatal(err)
		}
		t.Cleanup(func() { _ = c.Close() })
		if _, err := io.WriteString(c, first); err != nil {
			t.Fatal(err)
		}
		return c
	}
	// ends gives how long it took until the server hung up.
	ends := func(c net.Conn, start time.Time) time.Duration {
		_ = c.SetReadDeadline(start.Add(readTime + 20*time.Second))
		if _, err := io.Copy(io.Discard, c); errors.Is(err, os.ErrDeadlineExceeded) {
			t.Errorf("a connection is still there after %s", time.Since(start))
		}
		return time.Since(start)
	}
	start := time.Now()
	first := hold("GET / HTTP/1.1\r\n")
	for range mostConns {
		hold("GET / HTTP/1.1\r\nHost: " + r.host + "\r\n")
	}
	if took := ends(first, start); took >= readTime {
		t.Errorf("there were too many, and the first one could stay for %s", took)
	}
	token, code := r.enter(r.key())
	if token == "" {
		t.Fatal(code)
	}
	r.play(token)
	start = time.Now()
	ends(hold("GET / HTTP/1.1\r\nHost: "), start)
	ends(hold("POST /enter HTTP/1.1\r\nHost: "+r.host+"\r\nOrigin: http://"+r.host+"\r\nContent-Length: 26\r\n\r\nA"), start)
}

func TestWithoutABridge(t *testing.T) {
	r := newRig(t, func(o *Options) { o.Hub, o.Fixture = nil, "res://dev/fixtures/keep.json" })
	if r.server.Address() != "http://"+r.host+"/" {
		t.Errorf("the address is %s", r.server.Address())
	}
	var list struct {
		Version string
		Args    []string
		Files   []json.RawMessage
	}
	a := r.ask("GET", "/pack.json", "")
	if err := json.Unmarshal([]byte(a.body), &list); err != nil || list.Version != "stand-in" || len(list.Files) != 1 || len(list.Args) != 1 || list.Args[0] != "--fixture=res://dev/fixtures/keep.json" {
		t.Errorf("%s, %v", a.body, err)
	}
	for _, target := range []string{"/bridge.json", "/enter", "/ws"} {
		if a := r.ask("GET", target, "", ownOrigin); a.status != http.StatusNotFound {
			t.Errorf("%s: %d", target, a.status)
		}
	}
	if a := r.ask("GET", "/", ""); a.status != http.StatusOK {
		t.Errorf("the page: %d", a.status)
	}
}

func TestFindPack(t *testing.T) {
	good := copyPack(t)
	t.Setenv("QUARTERLIFE_WEB", "")
	t.Chdir(t.TempDir())
	if _, err := FindPack(""); err == nil || !strings.Contains(err.Error(), "tools/web.sh") || !strings.Contains(err.Error(), "--pack") {
		t.Errorf("no pack anywhere: %v", err)
	}
	if dir, err := FindPack(good); err != nil || dir != good {
		t.Errorf("--pack: %s, %v", dir, err)
	}
	if _, err := FindPack(t.TempDir()); err == nil || !strings.Contains(err.Error(), "tools/web.sh") {
		t.Errorf("--pack with an empty folder: %v", err)
	}
	t.Setenv("QUARTERLIFE_WEB", good)
	if dir, err := FindPack(""); err != nil || dir != good {
		t.Errorf("QUARTERLIFE_WEB: %s, %v", dir, err)
	}
	t.Setenv("QUARTERLIFE_WEB", "")
	// A folder build/web counts only in a checkout of ours: its page would act as the person.
	top := t.TempDir()
	if err := os.CopyFS(filepath.Join(top, "build", "web"), os.DirFS(good)); err != nil {
		t.Fatal(err)
	}
	below := filepath.Join(top, "cmd", "x")
	if err := os.MkdirAll(below, 0o755); err != nil {
		t.Fatal(err)
	}
	t.Chdir(below)
	for module, found := range map[string]bool{"": false, "module other\n": false, "module quarterlife\n\ngo 1.27\n": true} {
		if err := os.WriteFile(filepath.Join(top, "go.mod"), []byte(module), 0o644); err != nil {
			t.Fatal(err)
		}
		if dir, err := FindPack(""); (err == nil) != found {
			t.Errorf("in a checkout of %q: %s, %v", module, dir, err)
		}
	}
	// Somebody else can make such a folder above ours, in /tmp for example.
	if os.Getuid() != 0 {
		t.Skip("only root can give files away")
	}
	if err := os.WriteFile(filepath.Join(top, "go.mod"), []byte("module quarterlife\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	for _, name := range []string{"go.mod", "build", "build/web"} {
		path := filepath.Join(top, filepath.FromSlash(name))
		if err := os.Chown(path, 65534, -1); err != nil {
			t.Fatal(err)
		}
		if dir, err := FindPack(""); err == nil || !strings.Contains(err.Error(), "another user") || !strings.Contains(err.Error(), "--pack") {
			t.Errorf("%s belongs to somebody else: %s, %v", name, dir, err)
		}
		if err := os.Chown(path, 0, -1); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := FindPack(""); err != nil {
		t.Errorf("all is ours again: %v", err)
	}
}

func TestOpenPack(t *testing.T) {
	broken := func(what, says string, change func(dir string) error) {
		t.Helper()
		dir := copyPack(t)
		if err := change(dir); err != nil {
			t.Fatal(err)
		}
		if _, err := OpenPack(dir); err == nil || !strings.Contains(err.Error(), says) {
			t.Errorf("%s: %v", what, err)
		}
	}
	broken("a part is missing", "index.wasm.1.bin is missing", func(dir string) error { return os.Remove(filepath.Join(dir, "p", "index.wasm.1.bin")) })
	broken("a part is short", "index.wasm.0.bin has 3 bytes and not 8", func(dir string) error {
		return os.WriteFile(filepath.Join(dir, "p", "index.wasm.0.bin"), []byte("abc"), 0o644)
	})
	broken("a part from elsewhere", "missing", func(dir string) error {
		return os.WriteFile(filepath.Join(dir, packList), []byte(`{"files":[{"parts":[{"path":"../secret","bytes":1}]}]}`), 0o644)
	})
	broken("no list", "pack.json", func(dir string) error { return os.WriteFile(filepath.Join(dir, packList), []byte("<html>"), 0o644) })
	if runtime.GOOS != "windows" {
		broken("a file that everybody can change", "play.js", func(dir string) error { return os.Chmod(filepath.Join(dir, "play.js"), 0o666) })
		broken("a folder that everybody can change", "everybody", func(dir string) error { return os.Chmod(filepath.Join(dir, "p"), 0o777) })
	}
	// The folder itself may be a link, as tools like to make them.
	link := filepath.Join(t.TempDir(), "link")
	if err := os.Symlink(copyPack(t), link); err != nil {
		t.Fatal(err)
	}
	if p, err := OpenPack(link); err != nil || p.Version != "stand-in" {
		t.Errorf("a link to a pack: %v", err)
	}
}
