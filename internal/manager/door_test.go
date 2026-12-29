package manager

import (
	"bufio"
	"bytes"
	"context"
	"encoding/json"
	"net"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"
	"time"
)

// withDoor opens the door of a manager who is on duty, and gives this process the environment of the agent's pane.
func withDoor(t *testing.T) (*bench, *door) {
	t.Helper()
	b := newBench(t, builtinConfig)
	b.Close()
	b.dirs.Daemon = nil // Else the built-in manager would send the agent home.
	b.open()
	b.in("s1", "")
	d, err := openDoor(b.Manager, filepath.Join(shortDir(t), "run"), "test")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(d.close)
	b.do(func() { b.st.Post = &post{Window: "x", Token: "sesame"} })
	t.Setenv(envSocket, d.address())
	t.Setenv(envToken, "sesame")
	return b, d
}

// shortDir is for a socket, whose path must be short.
func shortDir(t *testing.T) string {
	t.Helper()
	dir, err := os.MkdirTemp("", "ql")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { os.RemoveAll(dir) })
	return dir
}

func ctl(args ...string) (code int, out, errs string) {
	var o, e bytes.Buffer
	code = RunCtl(args, strings.NewReader(`{"theme":"foundry"}`), &o, &e)
	return code, o.String(), e.String()
}

func TestDoor(t *testing.T) {
	b, d := withDoor(t)
	info, err := os.Stat(d.address())
	if err != nil || info.Mode().Perm() != 0o600 {
		t.Errorf("socket %v %v", info.Mode(), err)
	}
	if info, err := os.Stat(filepath.Dir(d.address())); err != nil || info.Mode().Perm() != 0o700 {
		t.Errorf("folder %v %v", info.Mode(), err)
	}
	if _, err := openDoor(b.Manager, filepath.Dir(d.address()), "test"); err == nil || !strings.Contains(err.Error(), "another Quarter-Life") {
		t.Errorf("a second bridge: %v", err)
	}
	send := func(line string) string {
		c, err := net.Dial("unix", d.address())
		if err != nil {
			t.Fatal(err)
		}
		defer c.Close()
		_ = c.SetDeadline(time.Now().Add(5 * time.Second))
		_, _ = c.Write([]byte(line + "\n"))
		answer, _ := bufio.NewReader(c).ReadString('\n')
		return answer
	}
	for line, want := range map[string]string{
		`{"token":"sesame","verb":"keep"}`:    `"rooms"`,
		`{"token":"wrong","verb":"keep"}`:     `"forbidden"`,
		`{"verb":"keep"}`:                     `"forbidden"`,
		`hello`:                               `"bad_request"`,
		`{"token":"sesame","verb":"respond"}`: `"no_such_verb"`,
		`{"token":"sesame","verb":"x` + strings.Repeat("y", maxRequest) + `"}`: `"too_long"`,
	} {
		if got := send(line); !strings.Contains(got, want) {
			t.Errorf("%.60s gave %.200s, want %s", line, got, want)
		}
	}
	b.do(func() { b.st.Post = nil })
	if got := send(`{"token":"","verb":"keep"}`); !strings.Contains(got, "forbidden") {
		t.Errorf("with nobody on duty: %s", got)
	}
}

// onDuty opens a manager with a door and a hired agent, and gives this process the environment of the agent's pane.
func onDuty(t *testing.T, callers map[int]string) *bench {
	t.Helper()
	b := newBench(t, builtinConfig)
	b.Close()
	if err := writeFile(filepath.Join(b.dirs.ConfigDir, "config.json"), []byte(agentConfig)); err != nil {
		t.Fatal(err)
	}
	b.dirs.RuntimeDir = filepath.Join(shortDir(t), "run")
	b.daemon.callers = callers
	m, err := Open(t.Context(), b.dirs)
	if err != nil {
		t.Fatal(err)
	}
	b.Manager = m
	t.Cleanup(func() { m.Close() })
	m.Observe(json.RawMessage(testWorld))
	waitFor(t, "the agent", func() bool { _, w, ok := m.Pane(); return ok && w != "" })
	b.daemon.mu.Lock()
	env := b.daemon.panes[len(b.daemon.panes)-1].env
	b.daemon.mu.Unlock()
	t.Setenv(envSocket, env[envSocket])
	t.Setenv(envToken, env[envToken])
	return b
}

// The token is in the environment of a process, where every program of the same user can read it. So the caller must
// also run in the manager's pane.
func TestTheTokenAloneOpensNothing(t *testing.T) {
	me := os.Getpid()
	for _, c := range []struct {
		what    string
		callers map[int]string
		code    int
	}{
		{"in the manager's pane", map[int]string{me: "mgr-1"}, exitOK},
		{"in the pane of another agent", map[int]string{me: "22222222-aaaa"}, exitRefused},
		{"in no pane", map[int]string{}, exitRefused},
	} {
		onDuty(t, c.callers)
		if code, out, errs := ctl("keep"); code != c.code || code != exitOK && !strings.Contains(errs, "own pane") {
			t.Errorf("%s: %d %.100s %s", c.what, code, out, errs)
		}
	}

	// A TUIOS that does not know the question. Then the processes above the caller tell.
	b := onDuty(t, nil)
	if _, ok := parentOf(me); !ok {
		t.Skip("this system does not show the processes")
	}
	if code, _, _ := ctl("keep"); code != exitRefused {
		t.Errorf("a process from elsewhere came in: %d", code)
	}
	b.do(func() { p := *b.st.Post; p.PID = os.Getppid(); b.st.Post = &p })
	if code, _, errs := ctl("keep"); code != exitOK {
		t.Errorf("a process below the agent stays outside: %d %s", code, errs)
	}
}

// Programs that hold the door and say nothing do not keep the manager out.
func TestStrangersDoNotBlockTheDoor(t *testing.T) {
	_, d := withDoor(t)
	var conns []net.Conn
	for range 3 * maxStrangers {
		c, err := net.Dial("unix", d.address())
		if err != nil {
			t.Fatal(err)
		}
		defer c.Close()
		conns = append(conns, c)
	}
	start := time.Now()
	for range 10 {
		if code, _, errs := ctl("keep"); code != exitOK {
			t.Fatalf("the manager stands outside: %d %s", code, errs)
		}
	}
	if took := time.Since(start); took > 2*time.Second {
		t.Errorf("that took %s", took)
	}
	// Who says nothing goes.
	last := conns[len(conns)-1]
	_ = last.SetReadDeadline(time.Now().Add(3 * strangerWait))
	if _, err := last.Read(make([]byte, 1)); err == nil || os.IsTimeout(err) {
		t.Errorf("a silent one stays: %v", err)
	}
	d.mu.Lock()
	defer d.mu.Unlock()
	if len(d.callers) > maxStrangers {
		t.Errorf("%d callers", len(d.callers))
	}
}

// A few connections stay open for a manager who has one, as an MCP server might.
func TestTheDoorKeepsWhoWasLetIn(t *testing.T) {
	_, d := withDoor(t)
	call := func(c net.Conn, r *bufio.Reader) string {
		_ = c.SetDeadline(time.Now().Add(5 * time.Second))
		_, _ = c.Write([]byte(`{"token":"sesame","verb":"keep"}` + "\n"))
		line, _ := r.ReadString('\n')
		return line
	}
	first, err := net.Dial("unix", d.address())
	if err != nil {
		t.Fatal(err)
	}
	defer first.Close()
	r := bufio.NewReader(first)
	contains(t, call(first, r), `"rooms"`)
	for range 2 * maxStrangers {
		c, err := net.Dial("unix", d.address())
		if err != nil {
			t.Fatal(err)
		}
		defer c.Close()
	}
	contains(t, call(first, r), `"rooms"`)
	refused := 0
	for range maxGuests + 2 {
		c, err := net.Dial("unix", d.address())
		if err != nil {
			t.Fatal(err)
		}
		defer c.Close()
		refused += boolInt(strings.Contains(call(c, bufio.NewReader(c)), "too_fast"))
	}
	if refused != 3 {
		t.Errorf("%d were refused", refused)
	}
}

func TestLimits(t *testing.T) {
	now := time.Now()
	l := newLimits()
	l.now = func() time.Time { return now }
	n := 0
	for l.take("speak", 1) == 0 {
		n++
	}
	if n != 5 {
		t.Errorf("%d lines at once", n)
	}
	if l.take("restyle", 1) != 0 {
		t.Error("speaking used up the changes")
	}
	wait := l.take("speak", 1)
	now = now.Add(wait + time.Millisecond)
	if wait > 7*time.Second || l.take("speak", 1) != 0 || l.take("speak", 1) == 0 {
		t.Errorf("wait %s", wait)
	}

	_, d := withDoor(t)
	d.limits.now = func() time.Time { return now }
	code, errs := 0, ""
	for range 100 {
		if code, _, errs = ctl("undo"); strings.Contains(errs, "Too many") {
			break
		}
	}
	if code != exitRefused || !strings.Contains(errs, "Try again in") {
		t.Errorf("%d %s", code, errs)
	}
}

func TestCtl(t *testing.T) {
	b, _ := withDoor(t)
	code, out, errs := ctl("keep")
	contains(t, out, "NEEDS THE PERSON: 11111111", "ROOM api", "untrusted:", "The person is in api")
	if code != exitOK || errs != "" {
		t.Errorf("%d %s", code, errs)
	}
	code, out, _ = ctl("restyle", "website", "--theme", "library", "--warmth=0.4", "--json")
	var r lookResult
	if json.Unmarshal([]byte(out), &r) != nil || code != 0 || r.Room != "website-2" || r.Look.Theme != "archive" || *r.Look.Warmth != 0.4 {
		t.Errorf("%d %s", code, out)
	}
	for _, c := range []struct {
		args []string
		code int
		look string
	}{
		{[]string{"restyle", "api", "--args", "-"}, 0, "foundry||- - -||"},
		{[]string{"restyle", "--args", `{"theme":null,"warmth":-1}`}, 0, "||- -1 -||"},
		{[]string{"restyle", "--warmth", "null"}, 0, "||- - -||"},
		{[]string{"name-room", "api", "The Test Kitchen", "--motto", "Taste twice"}, 0, "||- - -|The Test Kitchen|Taste twice"},
		{[]string{"furnish", "api", "--id", "barrel_01", "--pos", "3,0,-8"}, 0, "||- - -|The Test Kitchen|Taste twice|barrel_01"},
		{[]string{"furnish", "--action", "clear"}, 0, "||- - -|The Test Kitchen|Taste twice"},
		{[]string{"undo"}, 0, "||- - -|The Test Kitchen|Taste twice|barrel_01"},
		{[]string{"restyle", "--theme", "disco"}, 1, "||- - -|The Test Kitchen|Taste twice|barrel_01"},
		{[]string{"restyle", "--sound", "loud"}, 2, "||- - -|The Test Kitchen|Taste twice|barrel_01"},
		{[]string{"restyle", "--warmth"}, 2, "||- - -|The Test Kitchen|Taste twice|barrel_01"},
		{[]string{"fly"}, 2, "||- - -|The Test Kitchen|Taste twice|barrel_01"},
		{[]string{"name-room", "api", "The", "Kitchen"}, 2, "||- - -|The Test Kitchen|Taste twice|barrel_01"},
	} {
		code, out, errs := ctl(c.args...)
		if got := brief(b.look("api")); code != c.code || got != c.look || code != 0 && errs == "" {
			t.Errorf("%q: %d, %s, %s%s", c.args, code, got, out, errs)
		}
	}
	if code, _, _ = ctl("speak", "The", "kitchen", "is open.", "--urgency", "high"); code != 0 {
		t.Error("speak failed")
	}
	if s := last[Says](t, b.game); s.Text != "The kitchen is open." || s.Urgency != "high" || s.ReplyTo != "" {
		t.Errorf("%+v", s)
	}
	code, out, _ = ctl("undo", "nowhere", "--json")
	contains(t, out, `"error"`, `"no_such_room"`)
	if code != exitRefused {
		t.Errorf("code %d", code)
	}
	if code, out, _ = ctl("name", "--people", `[{"person":"builder","display_name":"Ada Lockfile"}]`); code != 0 || !strings.Contains(out, "Ada Lockfile") {
		t.Errorf("%d %s", code, out)
	}
	_, out, _ = ctl("help")
	for _, v := range verbs {
		contains(t, out, "  "+v.name)
	}
	_, out, _ = ctl("restyle", "--help")
	contains(t, out, "great_hall", "warmth")

	t.Setenv(envSocket, filepath.Join(t.TempDir(), "none"))
	if code, _, errs = ctl("keep"); code != exitNobody || !strings.Contains(errs, "does not answer") {
		t.Errorf("%d %s", code, errs)
	}
	t.Setenv(envSocket, "")
	if code, _, errs = ctl("keep"); code != exitRefused || !strings.Contains(errs, "own pane") {
		t.Errorf("%d %s", code, errs)
	}
}

// rpc sends lines to the server and gives what it answers, by id.
func rpc(t *testing.T, lines ...string) (map[string]json.RawMessage, []string) {
	t.Helper()
	var out, errs bytes.Buffer
	if code := RunMCP(nil, strings.NewReader(strings.Join(lines, "\n")+"\n"), &out, &errs); code != 0 || errs.Len() > 0 {
		t.Fatalf("%d %s", code, errs.String())
	}
	byID := map[string]json.RawMessage{}
	var got []string
	for line := range strings.Lines(out.String()) {
		got = append(got, strings.TrimSpace(line))
		var m struct {
			JSONRPC string
			ID      json.RawMessage
		}
		if json.Unmarshal([]byte(line), &m) == nil {
			if m.JSONRPC != "2.0" {
				t.Errorf("no JSON-RPC: %s", line)
			}
			byID[string(m.ID)] = json.RawMessage(line)
		}
	}
	return byID, got
}

// The first four messages are what Claude Code 2.1.358 really sends.
func TestMCPSession(t *testing.T) {
	b, _ := withDoor(t)
	got, lines := rpc(t,
		`{"jsonrpc":"2.0","id":"server-discover-probe-1","method":"server/discover","params":{"_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28","io.modelcontextprotocol/clientInfo":{"name":"claude-code","title":"Claude Code","version":"2.1.358"},"io.modelcontextprotocol/clientCapabilities":{"roots":{"listChanged":true},"elicitation":{"form":{},"url":{}}}}}}`,
		`{"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{"roots":{"listChanged":true},"elicitation":{"form":{},"url":{}}},"clientInfo":{"name":"claude-code","title":"Claude Code","version":"2.1.358"}},"jsonrpc":"2.0","id":0}`,
		`{"jsonrpc":"2.0","method":"notifications/initialized"}`,
		``,
		`{"method":"tools/list","jsonrpc":"2.0","id":1}`,
		`{"method":"ping","jsonrpc":"2.0","id":"p-1"}`,
		`{"method":"tools/call","params":{"name":"restyle","arguments":{"theme":"glasshouse","warmth":0.2},"_meta":{"progressToken":2}},"jsonrpc":"2.0","id":2}`,
		`{"method":"notifications/cancelled","params":{"requestId":2,"reason":"x"},"jsonrpc":"2.0"}`,
		`{"method":"tools/call","params":{"name":"restyle","arguments":{"theme":"disco"}},"jsonrpc":"2.0","id":3}`,
		`{"method":"tools/call","params":{"name":"speak","arguments":{"text":"It is a greenhouse now.","urgency":"normal"}},"jsonrpc":"2.0","id":4}`,
		`{"method":"tools/call","params":{"name":"catalog"},"jsonrpc":"2.0","id":5}`,
		`{"method":"tools/call","params":{"name":"undo","arguments":null},"jsonrpc":"2.0","id":6}`,
	)
	if len(lines) != 9 {
		t.Errorf("%d answers: %q", len(lines), lines)
	}
	contains(t, string(got[`"server-discover-probe-1"`]), "-32601")
	contains(t, string(got["0"]), `"protocolVersion":"2025-11-25"`, `"tools"`, `"serverInfo"`, `"instructions"`)
	contains(t, string(got[`"p-1"`]), `"result":{}`)
	contains(t, string(got["2"]), `"isError":false`, `glasshouse`)
	contains(t, string(got["3"]), `"isError":true`, `There is no theme`)
	contains(t, string(got["4"]), `"isError":false`)
	contains(t, string(got["5"]), `potted_plant_01`)
	if !b.look("api").empty() || last[Says](t, b.game).Text != "It is a greenhouse now." {
		t.Error("the calls did nothing")
	}

	var list struct {
		Result struct {
			Tools []struct {
				Name, Description string
				InputSchema       struct {
					Type       string
					Properties map[string]map[string]any
					Required   []string
				}
				Annotations map[string]bool
			}
		}
	}
	if err := json.Unmarshal(got["1"], &list); err != nil || len(list.Result.Tools) != len(verbs) {
		t.Fatalf("%v %s", err, got["1"])
	}
	for _, tool := range list.Result.Tools {
		if tool.InputSchema.Type != "object" || tool.Description == "" || tool.InputSchema.Properties == nil {
			t.Errorf("%+v", tool)
		}
		if tool.Annotations["readOnlyHint"] != slices.Contains([]string{"keep", "catalog", "heard"}, tool.Name) {
			t.Errorf("%s: %+v", tool.Name, tool.Annotations)
		}
	}
}

func TestMCPErrors(t *testing.T) {
	withDoor(t)
	for _, c := range []struct{ line, want string }{
		{`{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"1999-01-01"}}`, `"protocolVersion":"2025-11-25"`},
		{`{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05"}}`, `"protocolVersion":"2024-11-05"`},
		{`{"jsonrpc":"2.0","id":1,"method":"resources/list"}`, `-32601`},
		{`{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"respond","arguments":{}}}`, `-32602`},
		{`{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"keep","arguments":[1]}}`, `-32602`},
		{`{"jsonrpc":"2.0","id":1,"method":"tools/call"}`, `-32602`},
		{`{"jsonrpc":"2.0","id":1,"method":`, `"id":null,"error":{"code":-32700`},
		{`{"jsonrpc":"2.0","id":null,"method":"ping"}`, `-32600`},
		{`{"jsonrpc":"2.0","id":{},"method":"ping"}`, `-32600`},
		{`{"id":1,"method":"ping"}`, `-32600`},
		{`5`, `-32600`},
		{`[]`, `-32600`},
		{`[{"jsonrpc":"2.0","id":1,"method":"ping"},{"jsonrpc":"2.0","method":"notifications/initialized"},{"jsonrpc":"2.0","id":2,"method":"ping"}]`, `[{"jsonrpc":"2.0","id":1,"result":{}},{"jsonrpc":"2.0","id":2,"result":{}}]`},
		{`{"jsonrpc":"2.0","id":1,"method":"ping","x":"` + strings.Repeat("y", maxMessage) + `"}`, `too long`},
	} {
		if _, lines := rpc(t, c.line, `{"jsonrpc":"2.0","id":99,"method":"ping"}`); len(lines) != 2 || !strings.Contains(lines[0], c.want) || !strings.Contains(lines[1], `"id":99`) {
			t.Errorf("%.100s gave %.300q, want %s", c.line, lines, c.want)
		}
	}
	for _, line := range []string{`{"jsonrpc":"2.0","method":"whatever"}`, `{"jsonrpc":"2.0","id":7,"result":{}}`, `[{"jsonrpc":"2.0","method":"x"}]`} {
		if _, lines := rpc(t, line); len(lines) != 0 {
			t.Errorf("%s got an answer: %q", line, lines)
		}
	}
	t.Setenv(envSocket, "/nonexistent")
	got, _ := rpc(t, `{"jsonrpc":"2.0","id":1,"method":"tools/list"}`, `{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"keep"}}`)
	contains(t, string(got["1"]), `"restyle"`)
	contains(t, string(got["2"]), `"isError":true`, "does not answer")
	var o, e bytes.Buffer
	if code := RunMCP([]string{"--help"}, strings.NewReader(""), &o, &e); code != exitUsage || o.Len() > 0 {
		t.Errorf("%d %s", code, o.String())
	}
}

func FuzzMCP(f *testing.F) {
	f.Add(`{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"keep"}}`)
	f.Add(`[{"jsonrpc":"2.0"}]`)
	b := newBench(f, builtinConfig)
	f.Fuzz(func(t *testing.T, line string) {
		reply := answerRPC([]byte(line), func(ctx context.Context, verb string, args json.RawMessage) (json.RawMessage, error) {
			r := replyOf(b.run(ctx, verb, args))
			if r.Error != nil {
				return nil, r.Error
			}
			return r.Data, nil
		})
		if _, err := json.Marshal(reply); err != nil {
			t.Fatal(err)
		}
	})
}

// A second bridge on the same daemon leaves the state and the agent of the first alone.
func TestSecondBridgeIsAGuest(t *testing.T) {
	b := newBench(t, agentConfig)
	b.Close()
	b.dirs.RuntimeDir = filepath.Join(shortDir(t), "run")
	first, err := Open(t.Context(), b.dirs)
	if err != nil {
		t.Fatal(err)
	}
	defer first.Close()
	first.Observe(json.RawMessage(testWorld))
	waitFor(t, "the agent", func() bool { _, _, ok := first.Pane(); return ok && first.save(t.Context()) == nil })
	if _, err := first.run(t.Context(), "restyle", json.RawMessage(`{"room":"api","theme":"forge"}`)); err != nil {
		t.Fatal(err)
	}
	if err := first.save(t.Context()); err != nil {
		t.Fatal(err)
	}
	starts := b.daemon.count("start-agent")

	g := &game{wait: func() {}}
	o := b.dirs
	o.Emit = g.emit
	second, err := Open(t.Context(), o)
	if err != nil {
		t.Fatal(err)
	}
	second.Observe(json.RawMessage(testWorld))
	if _, _, err := second.Handle(t.Context(), "look_set", []byte(`{"session":"s1","look":{"theme":"archive"}}`)); err != nil {
		t.Fatal(err)
	}
	waitFor(t, "the notice", func() bool {
		for _, n := range all[Notice](g) {
			if strings.Contains(n.Text, "Another Quarter-Life") {
				return true
			}
		}
		return false
	})
	time.Sleep(50 * time.Millisecond)
	if err := second.Close(); err != nil {
		t.Fatal(err)
	}
	if n := b.daemon.count("start-agent"); n != starts || b.daemon.count("close-window") > 1 {
		t.Errorf("%d starts, %d windows closed", n, b.daemon.count("close-window"))
	}
	st, _, err := first.state.load()
	if err != nil || st.Rooms["api"].Look.Theme != "foundry" || st.Post == nil {
		t.Errorf("the guest wrote the state: %+v %v", st, err)
	}
}
