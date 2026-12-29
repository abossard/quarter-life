package world

import (
	"context"
	"slices"
	"strings"
	"sync"
	"testing"
	"time"

	"quarterlife/internal/tuios"
)

const day = 24 * time.Hour

// older is a keep in a TUIOS 0.13.3: the room "work" with an agent in window a, and what else windows says.
func older(windows ...rec) map[string]any {
	table := keep()
	news := []string{"window-foreground", "window-cwd", "agent-meta", "hold-changed"}
	table["subscribe"] = func(p rec) any {
		var known []string
		for _, t := range slices.Concat(keptForTest, []string{"output", "agent-activity", "transcript", "layout-changed"}) {
			if !slices.Contains(news, t) {
				known = append(known, t)
			}
		}
		for _, t := range p["types"].([]any) {
			if slices.Contains(news, t.(string)) {
				return refusal{Code: "invalid_params", Message: "no such event", Hint: rec{"param": "types", "accepted": known}}
			}
		}
		return rec{"seq": 1}
	}
	table["list-windows"] = func(p rec) any {
		if _, there := p["foreground"]; there {
			return refusal{Code: "invalid_params", Message: "verb list-windows has no parameter foreground", Hint: rec{"param": "foreground"}}
		}
		if p["session"] != "work" {
			return rec{}
		}
		return rec{"windows": append([]rec{{"window_id": "a", "custom_name": "builder", "workspace": 1, "foreground_cmd": "claude"}}, windows...)}
	}
	table["crew-map"], table["read-agent"] = unknownVerb, unknownVerb
	return table
}

var keptForTest = []string{
	"window-created", "window-closed", "window-exit", "window-retitled", "window-focused", "window-moved",
	"window-foreground", "window-cwd", "workspace-renamed", "session-created", "session-closed", "session-labelled",
	"client-session-changed", "agent-state", "agent-seen", "agent-meta", "agent-message", "attention",
	"command-started", "command-finished", "prompt", "task-claimed", "task-finished", "task-changed", "hold-changed",
	"worktree-removed",
}

func TestRoomsOfAnOlderTuios(t *testing.T) {
	t.Parallel()
	d := startDaemon(t, older(
		rec{"window_id": "b", "workspace": 1, "foreground_cmd": "gatewatch"},
		rec{"window_id": "c", "workspace": 1, "at_prompt": true, "foreground_cmd": "make", "running_cmdline": "make"},
		rec{"window_id": "d", "workspace": 1, "running_cmdline": "FOO=1 ./serve.sh --port 80"},
		rec{"window_id": "e", "workspace": 1, "foreground_cmd": "bash", "running_cmdline": "exec bash -l"},
	))
	l := New(d.path, roster("fmfm"), nil)
	l.Employ(newOffice())
	var mu sync.Mutex
	var said []string
	l.Report(func(s string) { mu.Lock(); defer mu.Unlock(); said = append(said, s) })
	g := runLive(t, l)

	kinds := func(w World) (all []string) {
		s, _ := first(w)
		for _, w := range s.Windows {
			kind := w.ID + " " + w.Kind
			if w.Process != nil && w.Kind == "process" {
				kind += " " + w.Process.Name + ": " + w.Process.Cmdline
			}
			all = append(all, kind)
		}
		return all
	}
	want := []string{"a agent", "b process gatewatch: gatewatch", "c shell", "d process serve.sh: FOO=1 ./serve.sh --port 80", "e shell"}
	hears(g, "the room", func(w World) bool { return slices.Equal(kinds(w), want) })
	refused := 0
	for _, p := range d.of("list-windows") {
		if _, there := p["foreground"]; there {
			refused++
		}
	}
	if refused != 1 {
		t.Errorf("a parameter that is not there was sent %d times", refused)
	}
	mu.Lock()
	if len(said) > 0 {
		t.Errorf("what an older TUIOS does not know is no trouble: %q", said)
	}
	mu.Unlock()

	// It does not say that a program ended. When something is drawn in the room, that is looked up.
	d.put("list-windows", rec{"windows": []rec{{"window_id": "a", "custom_name": "builder", "workspace": 1}, {"window_id": "b", "workspace": 1, "at_prompt": true}}})
	d.event(rec{"type": "output", "session": "work", "window": "b"})
	for deadline := time.Now().Add(10 * time.Second); ; time.Sleep(10 * time.Millisecond) {
		l.out.Lock()
		now := kinds(l.worldLocked())
		l.out.Unlock()
		if slices.Contains(now, "b shell") {
			break
		}
		if time.Now().After(deadline) {
			t.Fatalf("the program never ended: %q", now)
		}
	}
}

func TestARefusalIsTold(t *testing.T) {
	t.Parallel()
	table := keep()
	whole := table["list-windows"].(func(rec) any)
	table["list-windows"] = func(p rec) any {
		if p["session"] == "work" {
			return refusal{Code: "internal", Message: "something broke"}
		}
		return whole(p)
	}
	d := startDaemon(t, table)
	l := New(d.path, roster("fmfm"), nil)
	l.Employ(newOffice())
	said := make(chan string, 20)
	l.Report(func(s string) { said <- s })
	g := runLive(t, l)

	hears(g, "the room that nobody can look into", func(n Notice) bool {
		return n.Level == "warn" && strings.Contains(n.Text, "TUIOS does not say who is in work")
	})
	for range 3 { // Each time it is refused again.
		n := len(d.of("list-windows"))
		d.event(rec{"type": "window-created", "session": "work"})
		for deadline := time.Now().Add(5 * time.Second); len(d.of("list-windows")) == n && time.Now().Before(deadline); {
			time.Sleep(5 * time.Millisecond)
		}
	}
	late := 0
	l.Join(func(_ Tuios, now []Message) {
		for _, m := range now {
			if n, ok := m.(Notice); ok && strings.Contains(n.Text, "work") {
				late++
			}
		}
	}, g.hear)
	if late != 1 {
		t.Errorf("a game that comes later hears of it %d times", late)
	}
	d.put("list-windows", whole)
	d.event(rec{"type": "window-created", "session": "work"})
	hears(g, "the room", func(w World) bool { s, _ := first(w); return len(s.Windows) == 2 })
	if s := <-said; s != "TUIOS refused list-windows, so something of the keep may be missing: something broke (internal)" {
		t.Errorf("it says %q", s)
	}
	if len(said) > 0 {
		t.Errorf("it is said again: %q", <-said)
	}
}

func TestToldToRun(t *testing.T) {
	for cmdline, want := range map[string]string{
		"": "", "make -j4 test": "make", "/usr/bin/python3 x.py": "python3", "A=1 B=2 env npm run dev": "npm", "exec dash": "", "bash -l": "",
		"bash ./build.sh fast": "build.sh", "sh -c 'sleep 1'": "", "zsh": "", "time ./x": "x",
	} {
		if got := toldToRun(cmdline); got != want {
			t.Errorf("%q runs %q, not %q", cmdline, got, want)
		}
	}
}

// crew is what an older TUIOS knows about the agent in window a while a prompt is on its way.
type crew struct {
	d       *daemon
	entries []rec
}

func (c *crew) says(role, text string, at time.Time) {
	c.entries = append(c.entries, rec{"role": role, "kind": "text", "text": text, "at": at.UnixMilli()})
	c.d.put("agent-transcript", rec{"entries": slices.Clone(c.entries)})
}

func (c *crew) is(state string, since time.Time) {
	c.d.put("get-agent-state", rec{"state": state, "agent_state_at": since.UnixNano()})
}

func (c *crew) queue(states ...string) {
	entries := []rec{}
	for _, s := range states {
		entries = append(entries, rec{"id": "q1", "state": s, "preview": "What now?"})
	}
	c.d.put("list-queued", rec{"entries": entries})
}

// screen shows prompts and answers by turns, and the box for the next prompt.
func screen(texts ...string) string {
	out := ""
	for i, s := range texts {
		out += []string{"❯ ", "● "}[i%2] + s + "\n\n"
	}
	return out + "────────────\n❯\n────────────"
}

// ask says "What now?" to an agent that answered the same words yesterday and rests since then.
func ask(t *testing.T) (*crew, *guest) {
	t.Helper()
	c := &crew{d: startDaemon(t, older())}
	c.d.put("queue-prompt", rec{"id": "q1"})
	c.d.put("capture-pane", rec{"content": screen("What now?", "Old news.")})
	c.queue("waiting")
	c.is("idle", time.Now().Add(-day))
	c.says("user", "What now?", time.Now().Add(-day-time.Minute))
	c.says("assistant", "Old news.", time.Now().Add(-day))
	l, g := startLive(t, c.d, newOffice())
	hears(g, "the room", func(w World) bool { s, _ := first(w); return len(s.Windows) == 1 })
	if _, err := l.Say(t.Context(), "r", "a", "What now?"); err != nil {
		t.Fatal(err)
	}
	return c, g
}

// quietFor watches for a while that nothing is taken for the answer.
func quietFor(t *testing.T, g *guest, d time.Duration) {
	t.Helper()
	time.Sleep(d)
	g.mu.Lock()
	defer g.mu.Unlock()
	for _, m := range g.in {
		if a, ok := m.(Answer); ok {
			t.Fatalf("an answer from before: %q", a.Text)
		}
		if s, ok := m.(PromptStatus); ok && statusOrder[s.Status] >= statusOrder[StatusAnswered] {
			t.Fatalf("it is over too early: %+v", s)
		}
	}
}

func ended(g *guest, status string) PromptStatus {
	g.t.Helper()
	return hears(g, status, func(s PromptStatus) bool { return s.Status == status })
}

func TestPromptWithoutReadAgent(t *testing.T) {
	for name, play := range map[string]func(*testing.T, *crew, *guest){
		"the answer comes from the transcript": func(t *testing.T, c *crew, g *guest) {
			c.queue()
			quietFor(t, g, 1200*time.Millisecond) // It was typed, but the agent has not moved.
			c.is("working", time.Now())
			c.says("user", "What now?", time.Now())
			c.says("assistant", "I look into it.", time.Now())
			ended(g, StatusWorking)
			quietFor(t, g, 600*time.Millisecond)
			c.says("assistant", "New news.", time.Now())
			c.is("done", time.Now())
			if a := hears(g, "the answer", func(Answer) bool { return true }); a.Text != "New news." || a.ReqID != "r" || a.Question != "What now?" {
				t.Errorf("%+v", a)
			}
		},
		"nobody saw it work": func(t *testing.T, c *crew, g *guest) {
			c.queue()
			c.says("user", "What now?", time.Now())
			c.says("assistant", "Quick news.", time.Now())
			c.is("done", time.Now())
			if a := hears(g, "the answer", func(Answer) bool { return true }); a.Text != "Quick news." {
				t.Errorf("%+v", a)
			}
		},
		"without a transcript the screen has it": func(t *testing.T, c *crew, g *guest) {
			c.d.put("agent-transcript", refusal{Code: "no_transcript", Message: "none"})
			c.queue()
			quietFor(t, g, 1200*time.Millisecond)
			c.is("working", time.Now())
			ended(g, StatusWorking)
			c.d.put("capture-pane", rec{"content": screen("What now?", "Old news.", "What now?", "Screen news.")})
			c.is("done", time.Now())
			if a := hears(g, "the answer", func(Answer) bool { return true }); a.Text != "Screen news." {
				t.Errorf("%+v", a)
			}
		},
		"the agent did not take it": func(t *testing.T, c *crew, g *guest) {
			c.queue("stalled")
			ended(g, StatusStalled)
		},
		"the agent stopped": func(t *testing.T, c *crew, g *guest) {
			c.queue()
			c.is("working", time.Now())
			ended(g, StatusWorking)
			c.is("limit_reached", time.Now())
			if s := ended(g, StatusFailed); s.Detail != "The agent stopped before it answered." {
				t.Errorf("%+v", s)
			}
		},
		"the agent left": func(t *testing.T, c *crew, g *guest) {
			c.d.put("list-queued", refusal{Code: "window_not_found", Message: "gone"})
			if s := ended(g, StatusFailed); s.Detail != "The agent is gone." {
				t.Errorf("%+v", s)
			}
		},
	} {
		t.Run(name, func(t *testing.T) {
			t.Parallel()
			c, g := ask(t)
			quietFor(t, g, 700*time.Millisecond) // It waits in the queue.
			play(t, c, g)
		})
	}
}

// A prompt that somebody took out of the queue was never typed. What the agent said to the same words earlier is no answer.
func TestDroppedPromptIsNotAnswered(t *testing.T) {
	t.Parallel()
	for _, transcript := range []any{
		rec{"entries": []rec{{"role": "user", "kind": "text", "text": "What now?", "at": 1000}, {"role": "assistant", "kind": "text", "text": "Old news.", "at": 2000}}},
		refusal{Code: "no_transcript", Message: "none"},
	} {
		table := older()
		table["list-queued"], table["agent-transcript"] = rec{}, transcript
		table["get-agent-state"] = rec{"state": "idle", "agent_state_at": 3e9}
		table["capture-pane"] = rec{"content": screen("What now?", "Old news.")}
		l, g := startLive(t, startDaemon(t, table), newOffice())
		hears(g, "the room", func(w World) bool { s, _ := first(w); return len(s.Windows) == 1 })
		long := time.Now().Add(-2 * lostAfter)
		old := "Old news."
		f := &follow{l: l, reqID: "r", at: desk{Window: Window{ID: "a"}, session: "work", pane: "a"}, id: "q1", text: "What now?",
			after: long, left: long, before: &old, screen: old, still: long}
		if !f.stepQueue(t.Context()) {
			t.Fatal("it waits for ever")
		}
		if s := ended(g, StatusFailed); !strings.Contains(s.Detail, "lost track") {
			t.Errorf("%+v", s)
		}
		g.mu.Lock()
		if slices.ContainsFunc(g.in, func(m Message) bool { _, is := m.(Answer); return is }) {
			t.Errorf("an answer from before: %+v", g.in)
		}
		g.mu.Unlock()
	}
}

func TestTurnsOf(t *testing.T) {
	now := time.Now()
	ago := func(d time.Duration) int64 { return now.Add(-d).UnixMilli() }
	say := func(role string, d time.Duration) tuios.Entry {
		return tuios.Entry{Role: role, Kind: "text", Text: role + " " + d.String(), At: ago(d)}
	}
	is := func(state string, d time.Duration) mood { return mood{State: state, At: now.Add(-d).UnixNano()} }
	q, a := say("user", 20*time.Second), say("assistant", 15*time.Second)
	tool := tuios.Entry{Role: "assistant", Kind: "tool_call", At: ago(14 * time.Second)}
	for name, c := range map[string]struct {
		entries       []tuios.Entry
		m             mood
		over, stopped bool
		answer        string
	}{
		"at rest since the answer":          {[]tuios.Entry{q, a}, is("done", 15*time.Second), true, false, a.Text},
		"it works":                          {[]tuios.Entry{q, a}, is("working", 20*time.Second), false, false, a.Text},
		"it asks":                           {[]tuios.Entry{q, a}, is("needs_input", time.Second), false, false, a.Text},
		"the rest is from before":           {[]tuios.Entry{say("user", time.Second)}, is("idle", day), false, false, ""},
		"the end is not written yet":        {[]tuios.Entry{q, a, tool}, is("done", time.Second), false, false, a.Text},
		"it ended without a word":           {[]tuios.Entry{q, tool}, is("done", overLate), true, false, ""},
		"it never says whether it works":    {[]tuios.Entry{q, a}, is("unknown", day), true, false, a.Text},
		"the same, a moment after":          {[]tuios.Entry{say("user", 3*time.Second), say("assistant", time.Second)}, is("unknown", day), false, false, "assistant 1s"},
		"stopped by the person":             {[]tuios.Entry{q, {Role: "user", Kind: "interrupt", At: ago(time.Second)}}, is("idle", time.Second), true, true, ""},
		"an error, and it goes on":          {[]tuios.Entry{q, {Kind: "error", At: ago(17 * time.Second)}, a}, is("done", 15*time.Second), true, false, a.Text},
		"the last page starts in an answer": {[]tuios.Entry{say("assistant", 30*time.Second), q, a}, is("done", 15*time.Second), true, false, a.Text},
	} {
		turns := turnsOf(c.entries, c.m, now)
		if len(turns) != 1 || turns[0].over != c.over || turns[0].stopped != c.stopped || turns[0].answer != c.answer {
			t.Errorf("%s: %+v", name, turns)
		}
	}
	two := turnsOf([]tuios.Entry{q, a, say("user", time.Second)}, is("working", time.Second), now)
	if len(two) != 2 || !two[0].over || two[1].over || two[1].answer != "" {
		t.Errorf("the next prompt ends a turn: %+v", two)
	}
}

func TestSameText(t *testing.T) {
	long := strings.Repeat("word ", 2000)
	for name, c := range map[string]struct {
		sent, kept string
		want       bool
	}{
		"the same":            {"What now?", "What now?", true},
		"other spaces":        {"What\n  now?", "What now? ", true},
		"another":             {"What now?", "What then?", false},
		"more":                {"What now?", "What now? Really?", false},
		"less":                {"What now? Really?", "What now?", false},
		"nothing":             {"What now?", "", false},
		"cut":                 {long, long[:keptText+3], true},
		"cut, and another":    {long, "x " + long[:keptText+3], false},
		"a masked word":       {"use key abc123 now", "use key [redacted] now", true},
		"masked, and another": {"use key abc123 now", "use key [redacted] then", false},
		"masked over two":     {"a: b c d", "a: [redacted] d", true},
	} {
		if got := sameText(c.sent, c.kept); got != c.want {
			t.Errorf("%s: %v", name, got)
		}
	}
}

func TestReadingWithoutReadAgent(t *testing.T) {
	t.Parallel()
	table := older()
	table["get-agent-state"] = rec{"state": "working", "agent_state_at": time.Now().UnixNano()}
	table["agent-transcript"] = rec{"entries": []rec{
		{"role": "user", "kind": "text", "text": "The person spoke (note aaa).", "at": 1000}, {"role": "assistant", "kind": "text", "text": "One.", "at": 2000},
		{"role": "user", "kind": "text", "text": "The person spoke (note bbb).", "at": 3000}, {"role": "assistant", "kind": "text", "text": "Not all of two.", "at": 4000},
	}}
	table["list-queued"] = rec{"entries": []rec{{"id": "q1", "state": "waiting", "preview": "The person spoke (note bbb). R..."}, {"id": "q2", "state": "waiting", "preview": "The person spoke (note ccc). R..."}}}
	table["cancel-queued"] = rec{}
	d := startDaemon(t, table)
	l, g := startLive(t, d, newOffice())
	hears(g, "the room", func(w World) bool { s, _ := first(w); return len(s.Windows) == 1 })

	ctx, cancel := context.WithTimeout(t.Context(), 10*time.Second)
	defer cancel()
	if err := l.ReadAnswer(ctx, "r", "a"); err != nil {
		t.Fatal(err)
	}
	if a := hears(g, "the last answer", func(Answer) bool { return true }); a.Text != "One." || a.Question != "The person spoke (note aaa)." {
		t.Errorf("the last finished answer is %+v", a)
	}
	for mark, want := range map[string]string{"(note aaa)": "One.", "(note bbb)": "", "(note ccc)": ""} {
		if got, ok := l.Answer(ctx, "work", "a", mark); got != want || ok != (want != "") {
			t.Errorf("%s: %q %v", mark, got, ok)
		}
	}
	for _, p := range d.of("agent-transcript") {
		if p["human_nonce"] != "n" {
			t.Errorf("only the person may read it: %v", p)
		}
	}
	l.TakeBack(ctx, "work", "a", "ccc")
	if c := d.of("cancel-queued"); len(c) != 1 || c[0]["id"] != "q2" || c[0]["human_nonce"] != "n" {
		t.Errorf("taken back: %v", c)
	}
}
