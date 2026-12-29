package main

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net/url"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/coder/websocket"

	"quarterlife/demo"
)

// The crew of the demo is this program under another name.
func TestMain(m *testing.M) {
	if name := demo.ActorName(); name != "" {
		if demo.RunActor(name) != nil {
			os.Exit(1)
		}
		return
	}
	os.Exit(m.Run())
}

// output is what the program printed, for a test that reads it while it runs.
type output struct {
	mu sync.Mutex
	b  bytes.Buffer
}

func (o *output) Write(b []byte) (int, error) { o.mu.Lock(); defer o.mu.Unlock(); return o.b.Write(b) }
func (o *output) String() string              { o.mu.Lock(); defer o.mu.Unlock(); return o.b.String() }

func TestCommandLine(t *testing.T) {
	t.Setenv("XDG_RUNTIME_DIR", t.TempDir())
	t.Setenv("TUIOS_SERVER", "")
	t.Setenv("TUIOS_SOCKET", "")
	for _, c := range []struct {
		args  string
		usage bool
		says  string
	}{
		{"dance", true, `no command "dance"`},
		{"--quality ultra", true, "low, medium, high"},
		{"bridge now", true, `"now"`},
		{"--port 80", true, "port"},
		{"demo --socket /x", true, "socket"},
		{"bridge", false, "quarterlife demo"},
		{"--socket /nowhere/x.sock", false, "/nowhere/x.sock"},
		{"demo --tuios /nowhere/tuios", false, "needs the tuios program"},
	} {
		err := run(context.Background(), strings.Fields(c.args), &output{}, &output{})
		var bad usageError
		if err == nil || errors.As(err, &bad) != c.usage || !strings.Contains(err.Error(), c.says) {
			t.Errorf("%s: %v", c.args, err)
		}
	}
	var out output
	if err := run(context.Background(), []string{"help"}, &out, &out); err != nil || !strings.Contains(out.String(), "-seed") {
		t.Errorf("help: %v\n%s", err, out.String())
	}
}

func TestFixturePath(t *testing.T) {
	game := t.TempDir()
	dir := filepath.Join(game, "dev", "fixtures")
	if err := os.MkdirAll(dir, 0o755); err != nil {
		t.Fatal(err)
	}
	scene := filepath.Join(dir, "keep.json")
	if err := os.WriteFile(scene, []byte("{}"), 0o600); err != nil {
		t.Fatal(err)
	}
	for in, want := range map[string]string{"keep": "res://dev/fixtures/keep.json", "keep.json": "res://dev/fixtures/keep.json", "res://a.json": "res://a.json", scene: scene} {
		if got, err := fixturePath(game, in); err != nil || got != want {
			t.Errorf("%s: %q, %v", in, got, err)
		}
	}
	if _, err := fixturePath(game, "moon"); err == nil {
		t.Error("there is no such fixture")
	}
}

type message struct {
	Type     string
	ReqID    string `json:"req_id"`
	Window   json.RawMessage
	OK       bool
	Error    json.RawMessage
	Status   string
	Text     string
	Content  string
	Open     bool
	Actions  []string
	PromptID string `json:"prompt_id"`
	Request  string `json:"request_id"`
	Risk     []struct{ Rule string }
	Agent    *struct{ State string }
	From     struct{ Window string }
	Tuios    struct{ Connected, Human bool }
	Demo     bool
	Sessions []struct {
		Name, Space string
		Windows     []struct {
			ID, Title, Kind string
			Agent           *struct{ Harness, Avatar string }
		}
	}
}

func (m message) window() string { return strings.Trim(string(m.Window), `"`) }

// visitor plays the game's part against a real daemon.
type visitor struct {
	t    *testing.T
	c    *websocket.Conn
	ids  map[string]string // window ids by title
	open map[string]message
	mail int
	last []string // for when nothing comes
}

func (v *visitor) send(f map[string]any) {
	v.t.Helper()
	b, err := json.Marshal(f)
	if err != nil {
		v.t.Fatal(err)
	}
	if err := v.c.Write(context.Background(), websocket.MessageText, b); err != nil {
		v.t.Fatal(err)
	}
}

// until reads on until a message fits. It notes on the way what it is told.
func (v *visitor) until(what string, fits func(message) bool) message {
	v.t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), 60*time.Second)
	defer cancel()
	for {
		_, b, err := v.c.Read(ctx)
		if err != nil {
			v.t.Fatalf("waiting for %s: %v. The last messages were\n%s", what, err, strings.Join(v.last, "\n"))
		}
		var m message
		if err := json.Unmarshal(b, &m); err != nil {
			v.t.Fatalf("%s: %v", b, err)
		}
		if m.Type != "screen" && m.Type != "world" {
			v.last = append(v.last[max(len(v.last)-30, 0):], string(b))
		}
		switch m.Type {
		case "world":
			for _, s := range m.Sessions {
				for _, w := range s.Windows {
					v.ids[s.Name+"/"+w.Title] = w.ID
				}
			}
		case "prompt":
			v.open[m.window()] = m
		case "mail":
			v.mail++
		}
		if fits(m) {
			return m
		}
	}
}

func (v *visitor) result(id string) message {
	v.t.Helper()
	return v.until("the result of "+id, func(m message) bool { return m.Type == "result" && m.ReqID == id })
}

// prompt waits until the agent in a window asks for something that fits.
func (v *visitor) prompt(window string, fits func(message) bool) message {
	v.t.Helper()
	if m := v.open[window]; m.Open && fits(m) {
		return m
	}
	return v.until("a prompt", func(m message) bool { return m.Type == "prompt" && m.window() == window && m.Open && fits(m) })
}

// TestDemo runs the demo in a real TUIOS and does there what a player does.
func TestDemo(t *testing.T) {
	if testing.Short() {
		t.Skip("takes a minute")
	}
	if _, err := exec.LookPath("tuios"); err != nil {
		t.Skip("tuios is not on PATH")
	}
	tmp := t.TempDir()
	t.Setenv("TMPDIR", tmp)
	t.Setenv("TUIOS_SOCKET", "/nowhere") // As in a pane of the user's own TUIOS.
	ctx, cancel := context.WithCancel(context.Background())
	var out output
	ended := make(chan error, 1)
	var wg sync.WaitGroup
	wg.Go(func() { ended <- run(ctx, []string{"demo", "--no-game", "--no-voice", "--speed", "5"}, &out, &out) })
	defer wg.Wait()
	defer cancel()
	where := regexp.MustCompile(`TUIOS\s+(\S+)\nURL\s+(\S+)\nToken file\s+(\S+)\n`)
	var found []string
	for deadline := time.Now().Add(60 * time.Second); found == nil; time.Sleep(50 * time.Millisecond) {
		select {
		case err := <-ended:
			t.Fatalf("the demo ended: %v\n%s", err, out.String())
		default:
		}
		if time.Now().After(deadline) {
			t.Fatalf("the demo does not start:\n%s", out.String())
		}
		found = where.FindStringSubmatch(out.String())
	}
	socket, tokenFile := found[1], found[3]
	token, err := os.ReadFile(tokenFile)
	if err != nil {
		t.Fatal(err)
	}
	if strings.Contains(out.String(), strings.TrimSpace(string(token))) {
		t.Error("the token is on the screen")
	}
	c, _, err := websocket.Dial(ctx, found[2]+"?token="+url.QueryEscape(strings.TrimSpace(string(token))), nil)
	if err != nil {
		t.Fatal(err)
	}
	defer c.CloseNow()
	c.SetReadLimit(1 << 24)
	v := &visitor{t: t, c: c, ids: map[string]string{}, open: map[string]message{}}

	if h := v.until("hello", func(m message) bool { return m.Type == "hello" }); !h.Tuios.Connected || !h.Tuios.Human || !h.Demo {
		t.Fatalf("hello %+v", h)
	}
	w := v.until("the whole crew", func(m message) bool {
		agents := 0
		for _, s := range m.Sessions {
			for _, w := range s.Windows {
				if w.Agent != nil && w.Agent.Avatar != "" {
					agents++
				}
			}
		}
		return agents == 10
	})
	spaces := map[string]bool{}
	for _, s := range w.Sessions {
		spaces[s.Space] = true
	}
	if len(w.Sessions) != 5 || len(spaces) != 2 {
		t.Errorf("%d sessions in %d spaces", len(w.Sessions), len(spaces))
	}
	id := func(name string) string {
		t.Helper()
		if v.ids[name] == "" {
			t.Fatalf("no window %s in %v", name, v.ids)
		}
		return v.ids[name]
	}

	shell := id("drawbridge/shell")
	v.send(map[string]any{"type": "watch", "windows": []string{shell}})
	v.send(map[string]any{"type": "term", "window": shell, "data": "echo $((6*7))\r"})
	v.until("the shell's answer", func(m message) bool { return m.Type == "screen" && strings.Contains(m.Content, "\n42") })

	// Each of these keeps its conversation in another way: in a file of Claude Code, of Codex, and only on the screen.
	for i, who := range []string{"observatory/astronomer", "observatory/bench", "scriptorium/proofreader"} {
		req := fmt.Sprint("say", i)
		v.send(map[string]any{"type": "say", "req_id": req, "window": id(who), "text": "Who are you?"})
		name := who[strings.Index(who, "/")+1:]
		a := v.until("the answer of "+who, func(m message) bool { return m.Type == "answer" && m.ReqID == req })
		if !strings.HasPrefix(a.Text, "I am "+name+".") {
			t.Errorf("%s said %q", who, a.Text)
		}
	}
	reviewer := id("drawbridge/reviewer")
	v.send(map[string]any{"type": "say", "req_id": "tell", "window": id("observatory/astronomer"), "text": "Tell the reviewer that lunch is ready"})
	v.until("a real message", func(m message) bool {
		return m.Type == "mail" && m.Text == "lunch is ready" && m.From.Window == id("observatory/astronomer")
	})

	deploy := id("moat/deploy")
	risky := v.prompt(deploy, func(m message) bool { return len(m.Risk) > 0 })
	answer := map[string]any{"type": "respond", "req_id": "a1", "window": deploy, "action": "approve", "prompt_id": risky.PromptID, "request_id": risky.Request}
	v.send(answer)
	if r := v.result("a1"); r.OK || !strings.Contains(string(r.Error), "risk_unacknowledged") {
		t.Errorf("a risk that nobody read: %s", r.Error)
	}
	answer["req_id"], answer["risk_ack"] = "a2", []string{risky.Risk[0].Rule}
	v.send(answer)
	if r := v.result("a2"); !r.OK {
		t.Errorf("approve: %s", r.Error)
	}
	held := v.prompt(id("scriptorium/writer"), func(m message) bool { return m.Request != "" })
	v.send(map[string]any{"type": "respond", "req_id": "a3", "window": held.window(), "action": "approve", "request_id": held.Request})
	if r := v.result("a3"); !r.OK {
		t.Errorf("approve a plan: %s", r.Error)
	}
	asks := v.prompt(reviewer, func(m message) bool { return strings.Contains(strings.Join(m.Actions, " "), "text") })
	v.send(map[string]any{"type": "respond", "req_id": "a4", "window": reviewer, "action": "text", "value": "Ring twice", "prompt_id": asks.PromptID})
	if r := v.result("a4"); !r.OK {
		t.Errorf("an answer in words: %s", r.Error)
	}
	if v.mail == 0 {
		t.Error("nobody wrote to anybody")
	}

	cancel()
	select {
	case err := <-ended:
		if err != nil {
			t.Errorf("the end: %v", err)
		}
	case <-time.After(30 * time.Second):
		t.Fatal("the demo does not end")
	}
	for _, path := range []string{socket, tokenFile, filepath.Dir(filepath.Dir(filepath.Dir(socket)))} {
		if _, err := os.Stat(path); !os.IsNotExist(err) {
			t.Errorf("%s is left behind (%v)", path, err)
		}
	}
}
