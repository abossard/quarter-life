package main

import (
	"bufio"
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"net/url"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"runtime"
	"slices"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/coder/websocket"

	"quarterlife/demo"
	"quarterlife/internal/engine"
	"quarterlife/internal/tuios"
	"quarterlife/internal/voice"
)

// The crew of the demo is this program under another name.
func TestMain(m *testing.M) {
	if name := demo.ActorName(); name != "" {
		if demo.RunActor(name) != nil {
			os.Exit(1)
		}
		return
	}
	me = "bin/quarterlife" // As the README has it.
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
	t.Setenv("PATH", program(t, "tuios"))
	for _, c := range []struct {
		args  string
		usage bool
		says  string
	}{
		{"dance", true, `no command "dance"`},
		{"--quality ultra", true, "low, medium, high"},
		{"--graphics nice", true, "full or plain"},
		{"bridge now", true, `"now"`},
		{"--port 80", true, "port"},
		{"demo --socket /x", true, "socket"},
		{"bridge", false, "bin/quarterlife demo"},
		{"--socket /nowhere/x.sock", false, "/nowhere/x.sock"},
		{"demo --tuios /nowhere/tuios", false, "--tuios names /nowhere/tuios"},
	} {
		err := run(context.Background(), strings.Fields(c.args), &output{}, &output{})
		var bad usageError
		if err == nil || errors.As(err, &bad) != c.usage || !strings.Contains(err.Error(), c.says) {
			t.Errorf("%s: %v", c.args, err)
		}
	}
	var out output
	if err := run(context.Background(), []string{"help"}, &out, &out); err != nil || !strings.Contains(out.String(), "-seed") || !strings.Contains(out.String(), "\n  bin/quarterlife doctor [flags]  ") {
		t.Errorf("help: %v\n%s", err, out.String())
	}
}

// program makes a folder for PATH with one program in it, which does nothing.
func program(t *testing.T, name string) (dir string) {
	t.Helper()
	if runtime.GOOS == "windows" {
		t.Skip("needs a shell")
	}
	dir = t.TempDir()
	if err := os.WriteFile(filepath.Join(dir, name), []byte("#!/bin/sh\n"), 0o755); err != nil {
		t.Fatal(err)
	}
	return dir
}

func TestCalledAs(t *testing.T) {
	for in, want := range map[string]string{"": "quarterlife", "quarterlife": "quarterlife", "bin/quarterlife": "bin/quarterlife", "/home/zoë/ql": "/home/zoë/ql",
		"my games/quarterlife": "'my games/quarterlife'", "it's/ql": `'it'\''s/ql'`} {
		if got := calledAs(in); got != want {
			t.Errorf("%q: %s", in, got)
		}
	}
}

// What somebody meets who follows the README and has not started TUIOS yet, with the program and without it.
func TestBeforeTheFirstStart(t *testing.T) {
	for _, name := range []string{"HOME", "XDG_RUNTIME_DIR", "XDG_CACHE_HOME"} {
		t.Setenv(name, t.TempDir())
	}
	t.Setenv("TUIOS_SERVER", "")
	t.Setenv("TUIOS_SOCKET", "")
	t.Setenv("DISPLAY", ":1")
	t.Setenv("PATH", program(t, "tuios"))
	examine := func(args ...string) (string, error) {
		t.Helper()
		var out output
		began := time.Now()
		err := run(t.Context(), append([]string{"doctor"}, args...), &out, &out)
		if took := time.Since(began); took > 10*time.Second {
			t.Errorf("the doctor took %s", took)
		}
		return out.String(), err
	}
	if out, err := examine(); err != nil || !strings.Contains(out, "note  TUIOS    no TUIOS is running (nothing listens at "+os.Getenv("XDG_RUNTIME_DIR")) {
		t.Errorf("with the program: %v\n%s", err, out)
	}
	if out, err := examine("--socket", "/nowhere"); err == nil || !strings.Contains(out, "FAIL  TUIOS") {
		t.Errorf("a socket that is not there: %v\n%s", err, out)
	}
	t.Setenv("PATH", t.TempDir())
	if out, err := examine(); err == nil || !strings.Contains(out, "FAIL  TUIOS") || !strings.Contains(out, "brew install tuios") {
		t.Errorf("without the program: %v\n%s", err, out)
	}
	for _, command := range []string{"demo", "bridge"} {
		if err := run(t.Context(), []string{command}, &output{}, &output{}); err == nil || !strings.Contains(err.Error(), "brew install tuios") {
			t.Errorf("%s without the program: %v", command, err)
		}
	}
}

// What the terminal says before the long first start: to whoever sits in a pane, and when TUIOS does not answer at all.
func TestInAPaneOfTuios(t *testing.T) {
	dir, err := os.MkdirTemp("", "ql") // The path of a socket has to be short.
	if err != nil {
		t.Fatal(err)
	}
	defer os.RemoveAll(dir)
	for _, c := range []struct {
		name    string
		answers []string // to the greeting, and to the wish to be the person
		says    string
	}{
		{"pane", []string{`{"id":1,"result":{}}`, `{"id":2,"error":{"code":"forbidden","message":"a pane"}}`}, "start bin/quarterlife in an ordinary terminal window"},
		{"person", []string{`{"id":1,"result":{}}`, `{"id":2,"result":{"human_nonce":"n"}}`}, ""},
		{"silent", nil, "TUIOS does not answer at "},
	} {
		socket := filepath.Join(dir, c.name)
		l, err := net.Listen("unix", socket)
		if err != nil {
			t.Skip(err)
		}
		defer l.Close()
		go func() {
			for {
				conn, err := l.Accept()
				if err != nil {
					return
				}
				asks := bufio.NewScanner(conn)
				for i := 0; i < len(c.answers) && asks.Scan(); i++ {
					fmt.Fprintln(conn, c.answers[i])
				}
				_ = conn.Close()
			}
		}()
		var out output
		got, err := findOwn(t.Context(), options{socket: socket}, &out)
		if text := out.String(); err != nil || got != socket || !strings.Contains(text, c.says) || (c.says == "") != (text == "") ||
			c.name == "silent" && strings.Contains(text, "pane") {
			t.Errorf("%s: %q, %v, the person reads %q", c.name, got, err, text)
		}
	}
}

// The card gives up once. The second game gets a token of its own and the plainer graphics, and the third one starts with them.
func TestAGameThatGoesBlind(t *testing.T) {
	if runtime.GOOS == "windows" {
		t.Skip("needs a shell")
	}
	t.Setenv("XDG_CACHE_HOME", t.TempDir())
	dir := t.TempDir()
	godot, said := filepath.Join(dir, "godot"), filepath.Join(dir, "said")
	if err := os.WriteFile(godot, []byte(`#!/bin/sh
read -r token
echo "$token $*" >> "`+said+`"
case "$*" in *gl_compatibility*) exit 0;; esac
i=0; while [ $i -lt 12 ]; do echo "ERROR: timeout waiting for fence" >&2; i=$((i+1)); done
exec sleep 60
`), 0o755); err != nil {
		t.Fatal(err)
	}
	n := 0
	token := func() string { n++; return fmt.Sprint("token", n) }
	start := func(graphics string) string {
		t.Helper()
		var out output
		began := time.Now()
		if err := launch(t.Context(), options{graphics: graphics}, &out, engine.Launch{Godot: godot, Game: "/g", URL: "ws://x"}, token, nil); err != nil {
			t.Fatal(err)
		}
		if took := time.Since(began); took > 30*time.Second {
			t.Errorf("it took %s", took)
		}
		return out.String()
	}
	if out := start(""); !strings.Contains(out, "opens again with plainer graphics") {
		t.Error("nobody is told:", out)
	}
	if out := start(""); !strings.Contains(out, "stopped drawing on") {
		t.Error("nobody is told the next time:", out)
	}
	start("full")
	start("plain")
	b, err := os.ReadFile(said)
	if err != nil {
		t.Fatal(err)
	}
	var got []string
	for _, l := range strings.Split(strings.TrimSpace(string(b)), "\n") {
		word, _, _ := strings.Cut(l, " ")
		if strings.Contains(l, "gl_compatibility") {
			word += " plain"
		}
		got = append(got, word)
	}
	if want := []string{"token1", "token2 plain", "token3 plain", "token4", "token5 plain", "token6 plain"}; !slices.Equal(got, want) {
		t.Errorf("the games were %q", got)
	}
}

func TestDoctorTellsOfTheModuleCache(t *testing.T) {
	const cache = "/home/me/go/pkg/mod/github.com/k2-fsa/sherpa-onnx-go-linux@v1.12.40/lib/x86_64-unknown-linux-gnu"
	if got := strings.Join(aboutLibrary(cache), "\n"); !strings.Contains(got, cache) || !strings.Contains(got, "tools/dist.sh") {
		t.Errorf("%q", got)
	}
	for _, dir := range []string{"", "/usr/lib"} {
		if got := aboutLibrary(dir); got != nil {
			t.Errorf("%s: %q", dir, got)
		}
	}
	// A test is linked like the program that go build makes.
	if f := checkVoices(context.Background(), options{noVoice: true}); voice.Library() != "" && len(f.details) != 3 {
		t.Errorf("%+v", f)
	}
	// go test -tags novoice
	if f := checkVoices(context.Background(), options{}); !voice.Neural && !strings.HasPrefix(f.text, "this build") {
		t.Errorf("a build without voices: %+v", f)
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
	Now      int64
	Mode     string
	Exit     *int
	Sessions []session
}

type session struct {
	Name, Space, Branch, Base, Group string
	Dirty, Worktree                  bool
	Tasks                            []struct{ State, Window, By string }
	Ports                            []struct{ Port int }
	Windows                          []window
}

type window struct {
	ID, Title, Kind string
	Checkpoints     int
	Recording       bool
	Hold            *struct{ By, Reason string }
	Command         *struct{ Line string }
	Agent           *struct {
		Harness, Avatar, Parent string
		DisplayName             string `json:"display_name"`
		Since                   int64
		StateSince              int64 `json:"state_since"`
	}
}

func (m message) window() string { return strings.Trim(string(m.Window), `"`) }

// visitor plays the game's part against a real daemon.
type visitor struct {
	t    *testing.T
	c    *websocket.Conn
	ids  map[string]string // window ids by title
	open map[string]message
	seen map[string]bool // what went on in the keep so far
	mail int
	last []string // for when nothing comes
}

// look notes everything about the work that a message shows.
func (v *visitor) look(m message) {
	see := func(what string, is bool) { v.seen[what] = v.seen[what] || is }
	see("a command that finished badly", m.Type == "command" && m.Exit != nil && *m.Exit != 0)
	windows := []window{}
	var w window
	if m.Type == "window" && json.Unmarshal(m.Window, &w) == nil {
		windows = append(windows, w)
	}
	for _, s := range m.Sessions {
		see("a branch", s.Worktree && s.Branch == "feat/night-bell" && s.Base == "main")
		see("a race", s.Group == "faster-queue")
		see("work that is not committed", s.Dirty)
		see("a port", len(s.Ports) == 1 && s.Ports[0].Port > 0)
		for _, t := range s.Tasks {
			see("a card that is "+t.State, t.By != "")
		}
		windows = append(windows, s.Windows...)
	}
	for _, w := range windows {
		see("a checkpoint", w.Checkpoints > 0)
		see("a recording", w.Recording)
		see("a hold", w.Hold != nil && w.Hold.By == w.Title && w.Hold.Reason != "")
		see("a command", w.Command != nil && w.Command.Line != "")
		see("a child", w.Agent != nil && w.Agent.Parent != "" && w.Agent.Parent == v.ids["drawbridge/builder"])
	}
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
		case "window":
			v.look(m)
		case "command":
			v.look(m)
		case "world":
			v.look(m)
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

func TestWhatAnOlderTuiosLacks(t *testing.T) {
	var now verbList
	if err := json.Unmarshal([]byte(`{"verbs":[
		{"verb":"take-hold","params":[{"name":"name"}]}, {"verb":"list-windows","params":[{"name":"session"},{"name":"foreground"}]},
		{"verb":"request-approval","params":[{"name":"edit"}]}, {"verb":"peek-prompt","params":[{"name":"window"}],"returns":[{"name":"partial"}]},
		{"verb":"start-agent","params":[{"name":"grants","accepted":["read","mail"]}]}]}`), &now); err != nil {
		t.Fatal(err)
	}
	if missing := now.missing(); len(missing) > 0 {
		t.Errorf("nothing is missing, but it says %q", missing)
	}
	now.Verbs = now.Verbs[1:]
	if missing := now.missing(); len(missing) != 1 || !strings.Contains(missing[0], "holds") {
		t.Errorf("without holds: %q", missing)
	}
	now.Verbs[3].Params[0].Accepted = []string{"read"}
	if missing := now.missing(); len(missing) != 2 || !strings.Contains(missing[1], "mail") {
		t.Errorf("without the grant for mail: %q", missing)
	}
}

// knows says whether a daemon has a verb with a parameter.
func knows(t *testing.T, socket, verb, param string) bool {
	t.Helper()
	c := tuios.New(socket)
	defer c.Close()
	var out verbList
	if err := c.Call(t.Context(), "list-verbs", nil, &out); err != nil || len(out.Verbs) == 0 {
		t.Fatalf("list-verbs: %v", err)
	}
	_, ok := out.field(verb, param)
	return ok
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
	if runtime.GOOS == "darwin" {
		t.Setenv("SHELL", "/bin/zsh") // What a Mac's terminal runs. Its bash is from 2007 and does not tell which command runs.
	}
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
	v := &visitor{t: t, c: c, ids: map[string]string{}, open: map[string]message{}, seen: map[string]bool{}}

	if h := v.until("hello", func(m message) bool { return m.Type == "hello" }); !h.Tuios.Connected || !h.Tuios.Human || !h.Demo || time.Since(time.UnixMilli(h.Now)).Abs() > time.Minute {
		t.Fatalf("hello %+v", h)
	}
	v.send(map[string]any{"type": "hello", "v": 1, "client": "test"})
	w := v.until("the whole crew", func(m message) bool {
		agents := 0
		for _, s := range m.Sessions {
			for _, w := range s.Windows {
				if w.Agent != nil && w.Agent.Avatar != "" && w.Agent.DisplayName != "" {
					agents++
				}
			}
		}
		return agents == 15
	})
	spaces := map[string]bool{}
	for _, s := range w.Sessions {
		spaces[s.Space] = true
	}
	if len(w.Sessions) != 8 || len(spaces) != 2 {
		t.Errorf("%d sessions in %d spaces", len(w.Sessions), len(spaces))
	}
	for _, s := range w.Sessions {
		for _, w := range s.Windows {
			if w.Title != "archivist" {
				continue
			}
			if worked, rested := time.Since(time.UnixMilli(w.Agent.Since)), time.Since(time.UnixMilli(w.Agent.StateSince)); worked < 15*24*time.Hour || rested < 4*time.Hour {
				t.Errorf("the archivist came %s ago and has rested for %s", worked, rested)
			}
		}
	}
	id := func(name string) string {
		t.Helper()
		if v.ids[name] == "" {
			t.Fatalf("no window %s in %v", name, v.ids)
		}
		return v.ids[name]
	}

	v.send(map[string]any{"type": "manager_set", "req_id": "m1", "manager": map[string]any{"mode": "agent", "harness": "claude-code"}})
	v.result("m1")
	for deadline := time.Now().Add(10 * time.Second); ; time.Sleep(10 * time.Millisecond) {
		if _, err := os.Stat(tokenFile); os.IsNotExist(err) {
			break
		}
		if time.Now().After(deadline) {
			t.Fatal("a game is there, and the token file still lies around")
		}
	}
	v.until("a manager who is not hired in a demo", func(m message) bool {
		return m.Type == "manager" && m.Mode == "agent" && strings.Contains(v.last[len(v.last)-1], "This is the demo")
	})
	v.send(map[string]any{"type": "say", "req_id": "m2", "window": "manager", "text": "who needs me?"})
	v.until("the manager's answer", func(m message) bool { return m.Type == "manager_says" && m.Text != "" })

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
	v.send(map[string]any{"type": "respond", "req_id": "a3", "window": held.window(), "action": "approve", "prompt_id": held.PromptID, "request_id": held.Request})
	if r := v.result("a3"); !r.OK {
		t.Errorf("approve a plan: %s", r.Error)
	}
	// TUIOS 0.13.3 takes an answer in own words only in the terminal, so there it is one of the options.
	action, value := "text", "Ring twice"
	if !knows(t, socket, "peek-prompt", "partial") {
		action, value = "choose", "2"
	}
	asks := v.prompt(reviewer, func(m message) bool { return slices.Contains(m.Actions, action) })
	v.send(map[string]any{"type": "respond", "req_id": "a4", "window": reviewer, "action": action, "value": value, "prompt_id": asks.PromptID})
	if r := v.result("a4"); !r.OK {
		t.Errorf("an answer to a question: %s", r.Error)
	}
	if v.mail == 0 {
		t.Error("nobody wrote to anybody")
	}
	news := []string{"a branch", "a race", "work that is not committed", "a port", "a checkpoint", "a recording", "a command", "a command that finished badly",
		"a child", "a card that is todo", "a card that is doing", "a card that is review", "a card that is done"}
	if knows(t, socket, "take-hold", "name") { // TUIOS 0.13.3 has no holds.
		news = append(news, "a hold")
	}
	for _, what := range news {
		if !v.seen[what] {
			v.until(what, func(message) bool { return v.seen[what] })
		}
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
