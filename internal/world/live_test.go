package world

import (
	"bufio"
	"context"
	"encoding/json"
	"net"
	"os"
	"path/filepath"
	"reflect"
	"slices"
	"sync"
	"testing"
	"time"

	"quarterlife/internal/manager"
)

type rec = map[string]any

// daemon is a TUIOS that answers with what a test put on its table, and refuses every other verb as unknown.
type daemon struct {
	t    *testing.T
	path string

	mu      sync.Mutex
	table   map[string]any // the answer to each verb, a refusal, or a func(params rec) any that gives one of them
	calls   map[string][]rec
	streams []net.Conn
}

// refusal is an answer that says no.
type refusal struct {
	Code    string `json:"code"`
	Message string `json:"message"`
	Hint    rec    `json:"hint,omitempty"`
}

var unknownVerb = refusal{Code: "unknown_verb", Message: "no such verb"}

func startDaemon(t *testing.T, table map[string]any) *daemon {
	t.Helper()
	d := &daemon{t: t, path: filepath.Join(shortDir(t), "t.sock"), table: map[string]any{
		"hello": rec{"daemon_version": "test"}, "attach-presence": rec{"human_nonce": "n"}, "subscribe": rec{"seq": 1},
		"list-sessions": rec{}, "list-windows": rec{}, "session-info": rec{}, "list-agents": rec{}, "list-attention": rec{},
		"read-agent-messages": rec{}, "command-history": rec{}, "crew-map": rec{},
	}, calls: map[string][]rec{}}
	for verb, answer := range table {
		d.table[verb] = answer
	}
	l, err := net.Listen("unix", d.path)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = l.Close() })
	go func() {
		for {
			c, err := l.Accept()
			if err != nil {
				return
			}
			go d.serve(c)
		}
	}()
	return d
}

func (d *daemon) serve(c net.Conn) {
	defer c.Close()
	for in := bufio.NewScanner(c); in.Scan(); {
		var r struct {
			ID     json.RawMessage `json:"id"`
			Verb   string          `json:"verb"`
			Params rec             `json:"params"`
		}
		if json.Unmarshal(in.Bytes(), &r) != nil {
			return
		}
		d.mu.Lock()
		d.calls[r.Verb] = append(d.calls[r.Verb], r.Params)
		answer, ok := d.table[r.Verb]
		if f, is := answer.(func(rec) any); is {
			answer = f(r.Params)
		}
		if !ok {
			answer = unknownVerb
		}
		reply := rec{"id": r.ID, "result": answer}
		if no, is := answer.(refusal); is {
			reply = rec{"id": r.ID, "error": no}
		} else if r.Verb == "subscribe" {
			d.streams = append(d.streams, c)
		}
		err := json.NewEncoder(c).Encode(reply)
		if r.Verb == "stream-pane" && err == nil {
			_, err = c.Write([]byte("S\x00\x00\x00\x0c" + "\x00\x00\x00\x00\x00\x00\x00\x01" + "\x00\x50\x00\x18")) // 80 by 24
		}
		d.mu.Unlock()
		if err != nil {
			return
		}
	}
}

func (d *daemon) put(verb string, answer any) {
	d.mu.Lock()
	defer d.mu.Unlock()
	d.table[verb] = answer
}

// event is sent on the first stream, which has the kept events.
func (d *daemon) event(ev rec) {
	d.t.Helper()
	d.mu.Lock()
	defer d.mu.Unlock()
	if err := json.NewEncoder(d.streams[0]).Encode(ev); err != nil {
		d.t.Fatal(err)
	}
}

func (d *daemon) of(verb string) []rec {
	d.mu.Lock()
	defer d.mu.Unlock()
	return slices.Clone(d.calls[verb])
}

// guest is a game that notes what it is told.
type guest struct {
	t  *testing.T
	mu sync.Mutex
	in []Message
}

func (g *guest) hear(m Message) {
	g.mu.Lock()
	defer g.mu.Unlock()
	g.in = append(g.in, m)
}

// hears waits for a message of type M that fits, also among those that came before.
func hears[M Message](g *guest, what string, fits func(M) bool) M {
	g.t.Helper()
	for deadline := time.Now().Add(10 * time.Second); time.Now().Before(deadline); time.Sleep(10 * time.Millisecond) {
		g.mu.Lock()
		for _, m := range g.in {
			if got, ok := m.(M); ok && fits(got) {
				g.mu.Unlock()
				return got
			}
		}
		g.mu.Unlock()
	}
	g.t.Fatalf("the game never heard of %s", what)
	panic("unreachable")
}

func startLive(t *testing.T, d *daemon, k Keeper) (*Live, *guest) {
	t.Helper()
	l := New(d.path, roster("fmfm"), nil)
	l.Employ(k)
	return l, runLive(t, l)
}

func runLive(t *testing.T, l *Live) *guest {
	t.Helper()
	g := &guest{t: t}
	l.Join(func(_ Tuios, first []Message) {
		for _, m := range first {
			g.hear(m)
		}
	}, g.hear)
	ctx, cancel := context.WithCancel(context.Background())
	var wg sync.WaitGroup
	wg.Go(func() { l.Run(ctx) })
	t.Cleanup(func() { cancel(); wg.Wait() })
	return g
}

// first returns the first window of the first session.
func first(w World) (s Session, win Window) {
	if len(w.Sessions) == 0 || len(w.Sessions[0].Windows) == 0 {
		return s, win
	}
	return w.Sessions[0], w.Sessions[0].Windows[0]
}

func keep() map[string]any {
	window := func(id, name string) rec {
		return rec{"windows": []rec{{"window_id": id, "custom_name": name, "workspace": 1, "width": 82, "height": 26, "cwd": "/w"}}}
	}
	return map[string]any{
		"list-sessions": rec{"sessions": []rec{
			{"id": "s0", "name": "office"},
			{"id": "s1", "name": "work", "created": 100, "worktree": rec{"branch": "feat/x", "base": "main", "group": "race"},
				"windows": []rec{{"id": "a", "branch": "feat/x"}, {"id": "b", "branch": "main"}}},
		}},
		"list-windows": func(p rec) any {
			if p["session"] == "office" {
				return window("desk", "manager")
			}
			return rec{"windows": []rec{{"window_id": "a", "custom_name": "builder", "workspace": 1, "width": 82, "height": 26}, {"window_id": "b", "workspace": 1}}}
		},
		"list-agents": rec{
			"agents": []rec{
				{"window_id": "desk", "session": "office", "name": "boss", "harness_id": "claude-code", "state": "idle", "agent_state_at": 5e9},
				{"window_id": "a", "session": "work", "name": "builder", "harness_id": "claude-code", "state": "idle", "agent_state_at": 7e9, "agent_session_id": "c1", "parent": rec{"window": "desk"}},
			},
			"holds": []rec{{"name": "shell-hold", "label": "a script"}, {"name": "quiet", "reason": "timing", "holder": "a", "taken_at": 9e9}},
		},
	}
}

func TestLiveTellsTheFactsOfTheWork(t *testing.T) {
	table := keep()
	table["list-tasks"] = rec{"tasks": []rec{
		{"id": "t1", "session": "work", "title": "Retry", "stage": "verify", "stage_at": 3e9, "by": "a", "holder": rec{"window": "a"}, "blocked": rec{"reason": "no key"}},
		{"id": "t1", "session": "office", "title": "Hidden", "stage": "todo", "by": "human"},
	}}
	table["list-ports"] = rec{"ports": []rec{
		{"session": "work", "window": "b", "port": 5173, "comm": "vite"}, {"session": "work", "window": "b", "port": 5173, "comm": "vite"}, {"session": "work", "window": "a", "port": 80, "comm": "x"},
	}}
	table["list-worktrees"] = rec{"worktrees": []rec{{"session": "work", "changes": 2}}}
	table["list-recordings"] = rec{"recordings": []rec{{"window": "b"}}}
	table["list-windows"] = func(p rec) any {
		out := keep()["list-windows"].(func(rec) any)(p).(rec)
		if p["session"] == "work" {
			out["windows"].([]rec)[1]["recording"] = true
		}
		return out
	}
	table["list-checkpoints"] = rec{"checkpoints": []rec{{"kind": "turn"}, {"kind": "safety"}, {"kind": "turn"}}}
	table["command-history"] = rec{"commands": []rec{{"window": "b", "cmdline": "make", "exit": 2, "at": 4000, "duration_ms": 10}, {"window": "b", "cmdline": "old", "at": 1000}}}
	table["crew-map"] = rec{"agents": []rec{{"window_id": "a", "started_at": 50e9}}}
	table["agent-transcript"] = func(p rec) any {
		if p["before"] == nil {
			return rec{"older": "x", "entries": []rec{{"at": 9000}}}
		}
		return rec{"entries": []rec{{"at": 0}, {"at": 2000}, {"at": 3000}}}
	}
	keeper := newOffice()
	keeper.names["a"] = manager.Name{Display: "Ada Lockfile", Title: "Keeper of Keys", Pronouns: "she/her"}
	keeper.looks["work"] = json.RawMessage(`{"theme":"greenhouse"}`)
	_, g := startLive(t, startDaemon(t, table), keeper)

	two := 2
	hears(g, "everything about the room", func(w World) bool {
		if len(w.Sessions) != 1 {
			return false
		}
		s, a := first(w)
		if len(s.Windows) != 2 {
			return false
		}
		b := s.Windows[1]
		return s.Rank == 1 && s.Branch == "feat/x" && s.Base == "main" && s.Group == "race" && s.Dirty && s.Worktree && string(s.Look) == `{"theme":"greenhouse"}` &&
			reflect.DeepEqual(s.Tasks, []Task{{ID: "t1", Title: "Retry", State: "review", Stage: "verify", Since: 3000, Window: "a", By: "builder", Blocked: "no key"}}) &&
			reflect.DeepEqual(s.Ports, []Port{{Port: 80, Window: "a", Program: "x"}, {Port: 5173, Window: "b", Program: "vite"}}) &&
			a.Branch == "" && b.Branch == "main" && b.Recording && reflect.DeepEqual(b.Command, &Command{Line: "make", Exit: &two, Ended: 4010})
	})
	is := func(a *Agent) bool {
		return a != nil && a.DisplayName == "Ada Lockfile" && a.Title == "Keeper of Keys" && a.Pronouns == "she/her" && a.Avatar[0] == 'f' &&
			a.Parent == manager.Window && a.HeldBy == "builder" && a.Since == 2000
	}
	deadline := time.Now().Add(10 * time.Second)
	for {
		g.mu.Lock()
		var last Window
		for _, m := range g.in {
			switch m := m.(type) {
			case World:
				_, last = first(m)
			case WindowChange:
				if m.Window.ID == "a" {
					last = m.Window
				}
			case AgentChange:
				if m.Window == "a" {
					last.Agent = m.Agent
				}
			}
		}
		g.mu.Unlock()
		if is(last.Agent) && last.Checkpoints == 2 && reflect.DeepEqual(last.Hold, &Hold{Name: "quiet", By: "builder", Reason: "timing", Since: 9000}) {
			break
		}
		if time.Now().After(deadline) {
			t.Fatalf("the person at the desk is %+v at %+v", last.Agent, last)
		}
		time.Sleep(10 * time.Millisecond)
	}
}

func TestOldDaemonIsAskedOnce(t *testing.T) {
	d := startDaemon(t, keep()) // It knows neither tasks nor ports nor worktrees.
	l, g := startLive(t, d, newOffice())
	w := hears(g, "the room", func(w World) bool { return len(w.Sessions) == 1 })
	if s, a := first(w); s.Tasks != nil || s.Ports != nil || s.Dirty || a.Checkpoints != 0 {
		t.Errorf("%+v", s)
	}
	all := []string{askTasks, askPorts, askWorktrees, askRecordings}
	for deadline := time.Now().Add(10 * time.Second); time.Now().Before(deadline); time.Sleep(10 * time.Millisecond) {
		if !slices.ContainsFunc(all, func(verb string) bool { return len(d.of(verb)) == 0 }) {
			break
		}
	}
	for range 5 {
		l.errands.round()
		time.Sleep(20 * time.Millisecond)
	}
	for _, verb := range all {
		if n := len(d.of(verb)); n != 1 {
			t.Errorf("%s was asked %d times", verb, n)
		}
	}
	b, err := json.Marshal(w.Sessions[0])
	if err != nil {
		t.Fatal(err)
	}
	var s rec
	if err := json.Unmarshal(b, &s); err != nil {
		t.Fatal(err)
	}
	for _, key := range []string{"tasks", "ports", "dirty", "look"} {
		if _, there := s[key]; there {
			t.Errorf("%q is there although nobody knows it", key)
		}
	}
}

func TestCommandsRingInOrder(t *testing.T) {
	d := startDaemon(t, keep())
	_, g := startLive(t, d, newOffice())
	hears(g, "the room", func(w World) bool { return len(w.Sessions) == 1 })
	d.event(rec{"type": "command-finished", "session": "work", "window": "b", "cmdline": "make test", "exit_code": 1, "duration_ms": 1200, "seq": 2})
	d.event(rec{"type": "command-finished", "session": "work", "window": "b", "cmdline": "make", "exit_code": 0, "duration_ms": 80, "seq": 3})
	d.event(rec{"type": "command-finished", "session": "office", "window": "desk", "cmdline": "secret", "exit_code": 0, "seq": 4})
	bad := hears(g, "the test that failed", func(c CommandDone) bool { return c.Line == "make test" })
	if bad.Window != "b" || bad.Exit == nil || *bad.Exit != 1 || bad.MS != 1200 || time.Since(time.UnixMilli(bad.At)) > time.Minute {
		t.Errorf("%+v", bad)
	}
	hears(g, "the last command at the desk", func(w WindowChange) bool {
		return w.Window.ID == "b" && w.Window.Command != nil && w.Window.Command.Line == "make" && *w.Window.Command.Exit == 0
	})
	g.mu.Lock()
	defer g.mu.Unlock()
	var lines []string
	for _, m := range g.in {
		if c, ok := m.(CommandDone); ok {
			lines = append(lines, c.Line)
		}
	}
	if !slices.Equal(lines, []string{"make test", "make"}) {
		t.Errorf("the bell rang for %q", lines)
	}
}

func TestTheManagersDeskHasAnOwnName(t *testing.T) {
	table := keep()
	table["capture-pane"] = rec{"content": "hello from the desk"}
	table["stream-pane"] = rec{}
	keeper := newOffice()
	d := startDaemon(t, table)
	l, g := startLive(t, d, keeper)
	hears(g, "the room", func(w World) bool { return len(w.Sessions) == 1 })
	at, err := l.place(manager.Window)
	if err != nil || at.session != "office" || at.pane != "desk" || at.Agent == nil || at.Agent.Name != "Claude Code" {
		t.Fatalf("%+v, %v", at, err)
	}
	if _, err := l.place("desk"); AsFault(err).Code != "window_not_found" {
		t.Errorf("the pane of the manager goes by its own id: %v", err)
	}
	l.screens.watch([]string{manager.Window})
	hears(g, "the screen of the manager", func(s Screen) bool {
		return s.Window == manager.Window && s.Content == "hello from the desk" && s.Cols == 80
	})
	if calls := d.of("capture-pane"); calls[0]["window"] != "desk" || calls[0]["session"] != "office" {
		t.Errorf("asked for %v", calls[0])
	}
	d.put("read-agent-messages", func(p rec) any {
		if p["session"] != "office" {
			return rec{}
		}
		return rec{"messages": []rec{{"id": 1, "kind": "message", "from": "a", "to": "desk", "to_label": "boss", "subject": "s", "text": "x"}}}
	})
	d.event(rec{"type": "agent-message", "session": "office", "window": "desk", "seq": 2})
	hears(g, "mail for the manager", func(m Mail) bool { return m.Session == "" && m.To.Window == manager.Window && m.From.Name == "builder" })
	keeper.leave()
	if _, err := l.place(manager.Window); AsFault(err).Code != "nobody_hired" {
		t.Errorf("an empty desk: %v", err)
	}
}

func TestLooksDoNotRebuildTheWorld(t *testing.T) {
	a := []Session{{ID: "s", Look: json.RawMessage(`{"a":1}`), Windows: []Window{{ID: "w"}}}}
	b := []Session{{ID: "s", Look: json.RawMessage(`{"a":2}`), Windows: []Window{{ID: "w", Title: "new"}}}}
	if !sameStructure(a, b) {
		t.Error("a look comes with a message of its own")
	}
	b[0].Tasks = []Task{{ID: "t"}}
	if sameStructure(a, b) {
		t.Error("a new card is in the next world")
	}
}

// shortDir is for sockets: their path may have 104 bytes on a Mac, and a test's own folder there is longer than that.
func shortDir(t *testing.T) string {
	t.Helper()
	dir, err := os.MkdirTemp("/tmp", "ql")
	if err != nil {
		return t.TempDir()
	}
	t.Cleanup(func() { _ = os.RemoveAll(dir) })
	return dir
}
