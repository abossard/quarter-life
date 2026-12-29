package main

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"net/url"
	"os/exec"
	"regexp"
	"strings"
	"testing"
	"time"

	"github.com/coder/websocket"

	"quarterlife/internal/hub"
)

const standIn = "../../internal/web/testdata/pack"

// person puts a test in the place of the person: opened gets the address that their browser would open, and enter is the
// key on their terminal.
func person(t *testing.T, cannot error) (opened chan string, enter func()) {
	t.Helper()
	oldOpen, oldIn := openBrowser, stdin
	t.Cleanup(func() { openBrowser, stdin = oldOpen, oldIn })
	opened = make(chan string, 1)
	openBrowser = func(address string) error { opened <- address; return cannot }
	r, w := io.Pipe()
	stdin = r
	t.Cleanup(func() { _ = w.Close() })
	return opened, func() { _, _ = w.Write([]byte("\n")) }
}

func start(t *testing.T, args ...string) (out *output, ended chan error, stop func()) {
	t.Helper()
	ctx, cancel := context.WithCancel(context.Background())
	out, ended = &output{}, make(chan error, 1)
	go func() { ended <- run(ctx, args, out, out) }()
	t.Cleanup(func() {
		cancel()
		select {
		case <-ended:
		case <-time.After(30 * time.Second):
			t.Error("it does not end")
		}
	})
	return out, ended, cancel
}

// next is what comes on a channel, or the end of the test.
func next[T any](t *testing.T, what string, c <-chan T, out *output) (v T) {
	t.Helper()
	select {
	case v = <-c:
	case <-time.After(60 * time.Second):
		t.Fatalf("waited for %s:\n%s", what, out)
	}
	return v
}

func TestBrowserCommandLine(t *testing.T) {
	t.Setenv("XDG_RUNTIME_DIR", t.TempDir())
	t.Setenv("XDG_CACHE_HOME", t.TempDir())
	t.Setenv("TUIOS_SERVER", "")
	t.Setenv("TUIOS_SOCKET", "")
	t.Setenv("QUARTERLIFE_WEB", "")
	opened, _ := person(t, nil)
	for _, c := range []struct {
		args  string
		usage bool
		says  string
	}{
		{"--pack x", true, "--browser"},
		{"--browser --windowed", true, "--windowed"},
		{"demo --browser --quality low", true, "--quality"},
		{"--browser --godot /x", true, "--godot"},
		{"demo --browser --no-game", true, "--no-game"},
		{"bridge --browser", true, "browser"},
		{"--browser --pack /nowhere", false, "tools/web.sh"},
		{"demo --browser --tuios go --pack /nowhere", false, "tools/web.sh"}, // Any program will do, it comes to nothing.
		{"--browser --pack " + standIn, false, "quarterlife demo"},           // No TUIOS runs.
		{"--browser --fixture /etc/passwd --pack " + standIn, false, "cannot read /etc/passwd"},
		{"--browser --fixture ../../secret --pack " + standIn, false, "cannot read"},
	} {
		err := run(context.Background(), strings.Fields(c.args), &output{}, &output{})
		var bad usageError
		if err == nil || errors.As(err, &bad) != c.usage || !strings.Contains(err.Error(), c.says) {
			t.Errorf("%s: %v", c.args, err)
		}
	}
	if len(opened) > 0 {
		t.Errorf("a browser was opened at %s", <-opened)
	}
	if f := checkPack(t.Context(), options{pack: standIn}); !f.ok || !strings.Contains(f.text, "stand-in") {
		t.Errorf("doctor: %+v", f)
	}
	if f := checkPack(t.Context(), options{pack: "/nowhere"}); f.ok || !f.remark {
		t.Errorf("doctor without a pack: %+v", f)
	}
}

func TestARecordedSceneInTheBrowser(t *testing.T) {
	t.Setenv("SSH_CONNECTION", "10.0.0.2 50000 10.0.0.1 22")
	t.Setenv("XDG_CACHE_HOME", t.TempDir())
	opened, _ := person(t, errors.New("no display"))
	out, ended, stop := start(t, "--browser", "--fixture", "keep", "--pack", standIn)
	page := next(t, "the browser", opened, out)
	res, err := http.Get(page + "pack.json")
	if err != nil {
		t.Fatal(err)
	}
	defer res.Body.Close()
	b, _ := io.ReadAll(res.Body)
	if !bytes.Contains(b, []byte(`"args":["--fixture=res://dev/fixtures/keep.json"]`)) || strings.Contains(page, "#") {
		t.Errorf("%s: %s", page, b)
	}
	stop()
	if err := next(t, "the end", ended, out); err != nil {
		t.Error(err)
	}
	ended <- nil
	if !strings.Contains(out.String(), "no display") || !strings.Contains(out.String(), page) {
		t.Errorf("the person reads %s", out)
	}
	if port := strings.Trim(strings.TrimPrefix(page, "http://127.0.0.1"), ":/"); !strings.Contains(out.String(), "ssh -N -L "+port+":127.0.0.1:"+port+" ") {
		t.Errorf("somebody at another computer reads %s", out)
	}
}

// TestDemoInTheBrowser plays the page against a real TUIOS.
func TestDemoInTheBrowser(t *testing.T) {
	if testing.Short() {
		t.Skip("takes a while")
	}
	if _, err := exec.LookPath("tuios"); err != nil {
		t.Skip("tuios is not on PATH")
	}
	t.Setenv("TMPDIR", t.TempDir())
	t.Setenv("XDG_CACHE_HOME", t.TempDir())
	t.Setenv("TUIOS_SOCKET", "/nowhere")
	opened, enter := person(t, nil)
	out, ended, stop := start(t, "demo", "--browser", "--no-voice", "--pack", standIn)
	come := func(address string) *websocket.Conn {
		t.Helper()
		u, err := url.Parse(address)
		if err != nil || u.Fragment == "" {
			t.Fatalf("the address is %q", address)
		}
		req, _ := http.NewRequestWithContext(t.Context(), http.MethodPost, "http://"+u.Host+"/enter", strings.NewReader(u.Fragment))
		req.Header.Set("Origin", "http://"+u.Host)
		res, err := http.DefaultClient.Do(req)
		if err != nil {
			t.Fatal(err)
		}
		defer res.Body.Close()
		var got struct{ Token, Message string }
		if err := json.NewDecoder(res.Body).Decode(&got); err != nil || got.Token == "" {
			t.Fatalf("/enter: %v %+v", err, got)
		}
		if strings.Contains(out.String(), got.Token) {
			t.Error("the token is on the screen")
		}
		c, _, err := websocket.Dial(t.Context(), "ws://"+u.Host+"/ws?token="+got.Token, &websocket.DialOptions{HTTPHeader: http.Header{"Origin": {"http://" + u.Host}}})
		if err != nil {
			t.Fatal(err)
		}
		t.Cleanup(func() { _ = c.CloseNow() })
		c.SetReadLimit(1 << 24)
		return c
	}
	crew := func(c *websocket.Conn) {
		t.Helper()
		v := &visitor{t: t, c: c, ids: map[string]string{}, open: map[string]message{}, seen: map[string]bool{}}
		v.until("the crew", func(m message) bool { return m.Type == "world" && len(m.Sessions) == 8 })
	}

	first := next(t, "the browser", opened, out)
	tab := come(first)
	crew(tab)
	if strings.Contains(out.String(), first) {
		t.Error("the key stands in the terminal, and nobody asked for it")
	}
	// Closing the tab ends nothing. Enter gives a new address.
	_ = tab.Close(websocket.StatusGoingAway, "")
	enter()
	where := regexp.MustCompile(`http://127\.0\.0\.1:\d+/\?\w+#\w+`)
	var again string
	for deadline := time.Now().Add(20 * time.Second); again == ""; time.Sleep(20 * time.Millisecond) {
		if time.Now().After(deadline) {
			t.Fatalf("no new address:\n%s", out)
		}
		again = where.FindString(out.String())
	}
	if again == first {
		t.Error("the new address is the old one")
	}
	tab = come(again)
	crew(tab)
	stop()
	for {
		if _, _, err := tab.Read(context.Background()); err != nil {
			if code := websocket.CloseStatus(err); code != websocket.StatusGoingAway {
				t.Errorf("the page hears %v", err)
			}
			break
		}
	}
	if err := next(t, "the end", ended, out); err != nil {
		t.Error(err)
	}
	ended <- nil
}

// The game on this machine still refuses every browser.
func TestWithoutBrowserEveryOriginIsRefused(t *testing.T) {
	l, front, err := listen(options{}, hub.New(nil, nil), io.Discard)
	if err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithCancel(t.Context())
	done := make(chan error, 1)
	go func() { done <- front.Serve(ctx, l) }()
	defer func() { cancel(); <-done }()
	base := "http://" + l.Addr().String()
	for path, status := range map[string]int{"/ws?token=x": http.StatusForbidden, "/": http.StatusNotFound, "/bridge.json": http.StatusNotFound, "/enter": http.StatusNotFound} {
		req, _ := http.NewRequest(http.MethodGet, base+path, nil)
		req.Header.Set("Origin", base)
		res, err := http.DefaultClient.Do(req)
		if err != nil {
			t.Fatal(err)
		}
		_ = res.Body.Close()
		if res.StatusCode != status {
			t.Errorf("%s: %d", path, res.StatusCode)
		}
	}
}
