package manager

import (
	"context"
	"encoding/json"
	"fmt"
	"slices"
	"strings"
	"sync"
	"testing"
	"time"

	"quarterlife/internal/tuios"
)

// refusal is an error of the daemon, in the form that the bridge gives.
type refusal string

func (r refusal) Error() string { return "tuios: refused (" + string(r) + ")" }

// fakeDaemon plays TUIOS with one session for the manager.
type fakeDaemon struct {
	mu      sync.Mutex
	world   string
	away    bool
	session bool
	name    string // what the manager's session is called
	others  []string
	before  []string // names that the session had
	panes   []*fakePane
	callers map[int]string // the window that each process sits in
	nextPID int
	calls   []string
	starts  []map[string]any
	prompts []string
	// started and prompted play the agent.
	started  func(p *fakePane)
	prompted func(p *fakePane, text string)
	refuse   map[string]error
	grants   []string // what start-agent takes, for a TUIOS that says so
	noFlags  bool     // it knows no flags for the program
}

type fakePane struct {
	ID       string `json:"window_id"`
	PID      int    `json:"pid"`
	Exited   bool   `json:"exited"`
	ExitCode int    `json:"exit_code"`
	state    string
	blocked  string
	turns    []map[string]string
	env      map[string]string
}

func (d *fakeDaemon) World() json.RawMessage {
	d.mu.Lock()
	defer d.mu.Unlock()
	return json.RawMessage(d.world)
}

func (d *fakeDaemon) Call(_ context.Context, verb string, params, result any) error {
	d.mu.Lock()
	defer d.mu.Unlock()
	if d.away {
		return fmt.Errorf("tuios: connection refused")
	}
	d.calls = append(d.calls, verb)
	if err := d.refuse[verb]; err != nil {
		return err
	}
	raw, _ := json.Marshal(params)
	var p struct {
		Session, Window string
		Env             map[string]string
	}
	if err := json.Unmarshal(raw, &p); err != nil {
		return err
	}
	var out any = map[string]any{}
	pane := func() *fakePane {
		for _, w := range d.panes {
			if w.ID == p.Window {
				return w
			}
		}
		return nil
	}
	switch verb {
	case "agent-readiness":
		out = map[string]any{"agents": []any{
			map[string]any{"harness": "codex", "name": "Codex", "installed": false},
			map[string]any{"harness": "aider", "name": "Aider", "installed": true},
			map[string]any{"harness": "claude-code", "name": "Claude Code", "installed": true, "signed_in": "yes"},
			map[string]any{"harness": "goose", "name": "Goose", "installed": false},
		}}
	case "start-agent":
		var m map[string]any
		_ = json.Unmarshal(raw, &m)
		d.starts = append(d.starts, m)
		for _, option := range []string{"model", "effort", "permission_mode"} {
			if d.noFlags && m[option] != nil {
				return &tuios.Error{Code: "invalid_params", Message: "Codex takes no " + option + " option that tuios knows", Hint: &tuios.Hint{Param: option}}
			}
		}
		created := !d.session
		if created {
			d.name = p.Session
		} else if p.Session != d.name {
			return refusal("session_not_found")
		}
		d.session = true
		d.nextPID++
		w := &fakePane{ID: fmt.Sprintf("mgr-%d", d.nextPID), PID: 1000 + d.nextPID, state: "idle", env: p.Env}
		d.panes = append(d.panes, w)
		if d.started != nil {
			d.started(w)
		}
		out = map[string]any{"session": d.name, "session_id": "s-ql", "created_session": created, "window_id": w.ID, "outcome": "started"}
	case "pane-grants":
		if d.callers == nil {
			return refusal("unknown_verb")
		}
		var q struct {
			PeerPID int `json:"peer_pid"`
		}
		_ = json.Unmarshal(raw, &q)
		w, ok := d.callers[q.PeerPID]
		out = map[string]any{"pane": ok, "window": w, "peer_pid": q.PeerPID}
	case "list-windows":
		if !d.session || !d.known(p.Session) {
			return refusal("session_not_found")
		}
		out = map[string]any{"windows": d.panes}
	case "get-agent-state":
		w := pane()
		if w == nil {
			return refusal("window_not_found")
		}
		out = map[string]any{"state": w.state, "blocked_by": w.blocked}
	case "list-verbs":
		out = map[string]any{"verbs": []any{map[string]any{"verb": "start-agent", "params": []any{
			map[string]any{"name": "agent"}, map[string]any{"name": "grants", "accepted": d.grants},
		}}}}
	case "close-window":
		if pane() == nil {
			return refusal("window_not_found")
		}
		d.panes = slices.DeleteFunc(d.panes, func(w *fakePane) bool { return w.ID == p.Window })
	case "list-sessions":
		list := []any{}
		for _, name := range d.others {
			list = append(list, map[string]any{"id": "other-" + name, "name": name, "window_count": 1})
		}
		if d.session {
			list = append(list, map[string]any{"id": "s-ql", "name": d.name, "window_count": len(d.panes)})
		}
		out = map[string]any{"sessions": list}
	case "kill-session":
		d.session, d.panes = false, nil
	default:
		return refusal("unknown_verb")
	}
	if result == nil {
		return nil
	}
	raw, _ = json.Marshal(out)
	return json.Unmarshal(raw, result)
}

// known says whether a name reaches the manager's session. After a rename the old one still does, as in TUIOS.
func (d *fakeDaemon) known(name string) bool {
	return name == d.name || slices.Contains(d.before, name) && !slices.Contains(d.others, name)
}

func (d *fakeDaemon) QueuePrompt(_ context.Context, session, window, text string) error {
	d.mu.Lock()
	defer d.mu.Unlock()
	if d.away {
		return fmt.Errorf("tuios: connection refused")
	}
	for _, w := range d.panes {
		if w.ID == window && d.known(session) {
			d.prompts = append(d.prompts, text)
			if d.prompted != nil {
				d.prompted(w, text)
			}
			return nil
		}
	}
	return refusal("window_not_found")
}

func (d *fakeDaemon) Answer(_ context.Context, _, window, mark string) (string, bool) {
	d.mu.Lock()
	defer d.mu.Unlock()
	for _, w := range d.panes {
		for _, t := range slices.Backward(w.turns) {
			if w.ID == window && !d.away && strings.Contains(t["question"], mark) {
				return t["answer"], true
			}
		}
	}
	return "", false
}

func (d *fakeDaemon) TakeBack(_ context.Context, _, _, mark string) {
	d.mu.Lock()
	defer d.mu.Unlock()
	d.calls = append(d.calls, "take back "+mark)
}

func (d *fakeDaemon) count(verb string) int {
	d.mu.Lock()
	defer d.mu.Unlock()
	n := 0
	for _, c := range d.calls {
		n += boolInt(c == verb)
	}
	return n
}

func (d *fakeDaemon) sent() []string {
	d.mu.Lock()
	defer d.mu.Unlock()
	return slices.Clone(d.prompts)
}

// game keeps what the manager sends.
type game struct {
	mu       sync.Mutex
	messages []any
	names    []string
	// wait gives a flush in another goroutine the time to end.
	wait func()
}

func (g *game) emit(m any) {
	g.mu.Lock()
	defer g.mu.Unlock()
	g.messages = append(g.messages, m)
}

func (g *game) renamed(w []string) {
	g.mu.Lock()
	defer g.mu.Unlock()
	g.names = append(g.names, w...)
}

func all[T any](g *game) []T {
	g.wait()
	g.mu.Lock()
	defer g.mu.Unlock()
	var out []T
	for _, m := range g.messages {
		if t, ok := m.(T); ok {
			out = append(out, t)
		}
	}
	return out
}

func last[T any](t *testing.T, g *game) T {
	t.Helper()
	list := all[T](g)
	if len(list) == 0 {
		var none T
		t.Fatalf("no %T was sent", none)
	}
	return list[len(list)-1]
}

const testWorld = `{"type":"world","sessions":[
 {"id":"s1","name":"api","label":"api","space":"backend","rank":1,"windows":[
  {"id":"11111111-aaaa","session":"s1","title":"tests","agent":{"name":"e2e-tests","harness":"claude-code","state":"needs_input","blocked_by":"approval","message":"wants to run rm -rf build","state_since":0}},
  {"id":"22222222-aaaa","session":"s1","title":"builder","agent":{"name":"builder","harness":"codex","state":"working","now":"compiling"}},
  {"id":"33333333-aaaa","session":"s1","title":"shell"}]},
 {"id":"s2","name":"website-2","label":"website","space":"frontend","rank":2,"windows":[
  {"id":"44444444-aaaa","session":"s2","title":"claude","agent":{"name":"frontend","harness":"claude-code","state":"idle","message":"react buttons"}}]},
 {"id":"s3","name":"tests","label":"tests","rank":3,"windows":[]}]}`

// fast is for tests in a synctest bubble, where time costs nothing.
type bench struct {
	*Manager
	game   *game
	daemon *fakeDaemon
	dirs   Options
	t      testing.TB
}

// newBench opens a manager with a config. The config is a JSON object with any of its keys.
func newBench(t testing.TB, config string) *bench {
	t.Helper()
	dir := t.TempDir()
	b := &bench{t: t, game: &game{}, daemon: &fakeDaemon{world: testWorld}}
	b.dirs = Options{ConfigDir: dir + "/config", StateDir: dir + "/state", RuntimeDir: dir + "/run", DaemonKey: "test", Daemon: b.daemon,
		Emit: b.game.emit, Renamed: b.game.renamed, Executable: "/opt/quarterlife"}
	if config != "" {
		if err := writeFile(b.dirs.ConfigDir+"/config.json", []byte(config)); err != nil {
			t.Fatal(err)
		}
	}
	b.open()
	return b
}

func (b *bench) open() {
	b.t.Helper()
	m, err := open(b.t.Context(), b.dirs, normalPace, false)
	if err != nil {
		b.t.Fatal(err)
	}
	b.Manager = m
	b.game.wait = func() {
		for {
			m.mu.Lock()
			quiet := len(m.outbox) == 0 && !m.flushing
			m.mu.Unlock()
			if quiet {
				return
			}
			time.Sleep(time.Millisecond)
		}
	}
	b.t.Cleanup(func() { m.Close() })
	m.Observe(json.RawMessage(testWorld))
}

// in puts the person into a room, in front of somebody.
func (b *bench) in(session, window string) {
	b.do(func() { b.here = place{session, window} })
}

// say talks to the manager and gives the lines that came at once.
func (b *bench) say(text string) (lines []string, by string) {
	b.t.Helper()
	before := len(all[Says](b.game))
	raw, _ := json.Marshal(map[string]any{"type": "say", "req_id": "r1", "window": "manager", "text": text})
	data, ok, err := b.Handle(b.t.Context(), "say", raw)
	if !ok || err != nil {
		b.t.Fatalf("say %q: %v %v", text, ok, err)
	}
	for _, s := range all[Says](b.game)[before:] {
		lines = append(lines, s.Text)
	}
	return lines, data.(map[string]string)["by"]
}

func (b *bench) verb(name, args string) (string, error) {
	data, err := b.run(b.t.Context(), name, json.RawMessage(args))
	raw, _ := json.Marshal(data)
	return string(raw), err
}

func (b *bench) must(name, args string) string {
	b.t.Helper()
	out, err := b.verb(name, args)
	if err != nil {
		b.t.Fatalf("%s %s: %v", name, args, err)
	}
	return out
}

func (b *bench) look(room string) Look {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.lookOf(room)
}

func (b *bench) name(window string) person {
	b.mu.Lock()
	defer b.mu.Unlock()
	b.everybody()
	return *b.st.People[window]
}

func wantCode(t *testing.T, err error, code string) {
	t.Helper()
	if codeOf(err) != code {
		t.Errorf("error %v has code %q, want %q", err, codeOf(err), code)
	}
}

func waitFor(t *testing.T, what string, ok func() bool) {
	t.Helper()
	for range 500 {
		if ok() {
			return
		}
		time.Sleep(10 * time.Millisecond)
	}
	t.Fatalf("waited in vain for %s", what)
}

func contains(t *testing.T, s string, parts ...string) {
	t.Helper()
	for _, p := range parts {
		if !strings.Contains(s, p) {
			t.Errorf("%q is missing in %s", p, s)
		}
	}
}
