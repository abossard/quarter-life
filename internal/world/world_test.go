package world

import (
	"os"
	"path/filepath"
	"reflect"
	"slices"
	"strings"
	"testing"
	"time"

	"quarterlife/internal/tuios"
)

func percent(f float64) *tuios.Context { return &tuios.Context{Percent: &f} }

func TestBuild(t *testing.T) {
	now := time.Unix(1000, 0)
	f := &facts{
		sessions: []tuios.Session{{ID: "s1", Name: "work", DisplayName: "Work\x1b[31m", Space: "tower", Accent: "blue", Created: 5}, {ID: "s2", Name: "empty"}},
		info:     map[string]tuios.SessionInfo{"work": {WorkspaceNames: map[string]string{"2": "tests", "7": ""}}},
		windows: map[string][]tuios.Window{"work": {
			{ID: "a", CustomName: "builder", Workspace: 1, Cwd: "/home/me/app", Width: 122, Height: 38, Focused: true,
				Processes: []tuios.Process{{Name: "bash"}, {PID: 9, Name: "claude", Cmdline: "claude --x"}}},
			{ID: "b", Title: "htop", Workspace: 3, Width: 82, Height: 26, Processes: []tuios.Process{{PID: 4, Name: "htop", Cmdline: "htop"}}},
			{ID: "c0123456-77", DisplayName: "Terminal c0123456", Workspace: 1, Processes: []tuios.Process{{Name: "-zsh"}}, ForegroundState: "shell"},
			{ID: "d", Workspace: 1, Exited: true, Processes: []tuios.Process{{Name: "make"}}},
		}},
		agents: map[string]tuios.Agent{"a": {Name: "builder", HarnessID: "claude-code", State: "needs_input", StateAt: 7e6, BlockedBy: "approval",
			NeedsYou: true, Message: "approve Edit: /home/me/app/src/x.go", Context: percent(41.6), Meta: map[string]string{"model": "opus", "now": "Edit: /home/me/app/src/x.go"},
			Subagents: []tuios.Subagent{
				{ID: "1", Type: "explore", State: "running"},
				{ID: "2", Description: "old", State: "completed", EndedAt: now.Add(-time.Minute).UnixNano()},
				{ID: "3", Description: "fresh", State: "failed", EndedAt: now.Add(-2 * time.Second).UnixNano()},
			}}},
		sizes: map[string][2]int{"b": {81, 25}},
	}
	b := builder{facts: f, cast: newCast(BuiltinRoster(), nobody{}), keeper: nobody{}, ages: newAges(nil), now: now}
	got, _ := b.build()
	if len(got) != 2 || got[0].Label != "Work[31m" || got[0].Accent != "#42a5f5" || got[0].Rank != 1 || got[0].Created != 5000 {
		t.Fatalf("session %+v", got[0])
	}
	if want := []Workspace{{1, ""}, {2, "tests"}, {3, ""}}; !reflect.DeepEqual(got[0].Workspaces, want) {
		t.Errorf("workspaces %+v", got[0].Workspaces)
	}
	if got[1].Windows == nil || got[1].Workspaces == nil {
		t.Error("lists are never null for the game")
	}
	w := got[0].Windows
	if kinds := []string{w[0].Kind, w[1].Kind, w[2].Kind, w[3].Kind}; !slices.Equal(kinds, []string{KindAgent, KindProcess, KindShell, KindShell}) {
		t.Errorf("kinds %v", kinds)
	}
	if w[2].Title != "shell" || w[3].Title != "shell" || w[1].Title != "htop" {
		t.Errorf("titles %q, %q, %q", w[1].Title, w[2].Title, w[3].Title)
	}
	if w[0].Cols != 120 || w[0].Rows != 36 || w[1].Cols != 81 || w[1].Rows != 25 || w[2].Cols < 1 {
		t.Errorf("sizes %+v", w)
	}
	if w[0].Process == nil || w[0].Process.PID != 9 {
		t.Errorf("a program under a shell counts: %+v", w[0].Process)
	}
	a := w[0].Agent
	if a.HarnessLabel != "Claude Code" || a.StateSince != 7 || a.ContextPercent != 42 || a.Model != "opus" || a.Avatar == "" {
		t.Errorf("agent %+v", a)
	}
	if a.Message != "approve Edit: src/x.go" || a.Now != "Edit: src/x.go" {
		t.Errorf("paths are told from the agent's folder: %q, %q", a.Message, a.Now)
	}
	if want := []Subagent{{"1", "explore", "working"}, {"3", "fresh", "errored"}}; !reflect.DeepEqual(a.Subagents, want) {
		t.Errorf("subagents %+v", a.Subagents)
	}
	if !b.next.Equal(now.Add(goneSubagent - 2*time.Second)) {
		t.Errorf("the next change is at %v", b.next)
	}
}

func TestLoadRoster(t *testing.T) {
	path := filepath.Join(t.TempDir(), "roster.json")
	write := func(s string) {
		if err := os.WriteFile(path, []byte(s), 0o600); err != nil {
			t.Fatal(err)
		}
	}
	write(`[{"id":"guard","gender":"f","harness":["crush"],"role":"guard","scale":1.02},{"gender":"m"}]`)
	if r, err := LoadRoster(path); err != nil || len(r) != 1 || r[0].ID != "guard" {
		t.Errorf("%+v, %v", r, err)
	}
	for _, bad := range []string{`{`, `[]`} {
		write(bad)
		if _, err := LoadRoster(path); err == nil {
			t.Errorf("%s is taken for a roster", bad)
		}
	}
}

func TestAccent(t *testing.T) {
	for in, want := range map[string]string{"Bright-Blue": "#4fc3f7", "#ABC": "#aabbcc", "#102030": "#102030"} {
		if got := accent(in, "x"); got != want {
			t.Errorf("%s: %s", in, got)
		}
	}
	a, b := accent("", "one"), accent("no such colour", "two")
	for _, c := range []string{a, b} {
		if _, ok := hexColor(c); !ok || len(c) != 7 {
			t.Errorf("%q is no colour", c)
		}
	}
	if a == b || a != accent("", "one") {
		t.Errorf("a session without a colour gets one of its own: %s, %s", a, b)
	}
}

func TestReduceKeepsOnlyColours(t *testing.T) {
	for in, want := range map[string]string{
		"plain":                                     "plain",
		"\x1b[31mred\x1b[0m":                        "\x1b[0;38;2;232;93;90mred\x1b[0m",
		"\x1b[38;5;196;1mx":                         "\x1b[0;1;38;2;255;0;0mx\x1b[0m",
		"\x1b[38:2::1:2:3mx\x1b[39my":               "\x1b[0;38;2;1;2;3mx\x1b[0my",
		"\x1b[48;2;9;8;7m  \x1b[0m":                 "\x1b[0;48;2;9;8;7m  \x1b[0m",
		"\x1b[7mx\x1b[27m":                          "\x1b[0;38;2;16;16;16;48;2;208;208;208mx\x1b[0m",
		"a\x1b[2J\x1b[5;5Hb\x1b[?25l":               "ab",
		"\x1b]0;title\x07a\x1b]52;c;aGk=\x1b\\b":    "ab",
		"\x1b]8;;https://x\x1b\\link\x1b]8;;\x1b\\": "link",
		"\x1bP1$r0m\x1b\\x\x1b(0y":                  "xy",
		"tail   \r\n\x1b[1m\n\n":                    "tail",
		"\x1b[8mpass\x1b[28mword":                   "    word",
		"evil\u202etxt\u200b\x00\x9bm":              "eviltxtm",
		"cut \x1b[38;5":                             "cut",
	} {
		if got := reduce(in); got != want {
			t.Errorf("%q: got %q, want %q", in, got, want)
		}
	}
}

func FuzzReduce(f *testing.F) {
	f.Add("\x1b[38;2;1;2;3mhi\x1b]0;x")
	f.Fuzz(func(t *testing.T, s string) {
		got := reduce(s)
		for rest := got; ; {
			i := strings.IndexByte(rest, 0x1b)
			if i < 0 {
				break
			}
			params, final, after := escape(rest[i:])
			if final != 'm' || strings.Trim(params, "0123456789;") != "" {
				t.Fatalf("%q lets %q through", s, rest[i:])
			}
			rest = after
		}
	})
}

func TestMail(t *testing.T) {
	base := tuios.Message{ID: 9, Kind: "message", From: "w1", FromLabel: "bench in tower", To: "w2", ToLabel: "builder", Subject: "Hi\nthere", Text: "a\tb\x07", ThreadID: 4, SentAt: 5e6}
	with := func(f func(*tuios.Message)) Mail {
		m := base
		f(&m)
		return newMail("s", m)
	}
	got := newMail("s", base)
	want := Mail{Type: "mail", ID: 9, Session: "s", Thread: 4, Kind: "message", From: Party{"agent", "w1", "bench in tower"},
		To: &Party{"agent", "w2", "builder"}, Subject: "Hi there", Text: "a    b", At: 5}
	if !reflect.DeepEqual(got, want) {
		t.Errorf("got %+v", got)
	}
	if m := with(func(m *tuios.Message) { m.ReplyTo = 4 }); m.Kind != "reply" || m.ReplyTo != 4 {
		t.Errorf("reply %+v", m)
	}
	if m := with(func(m *tuios.Message) { m.Kind, m.To, m.ReplyTo = "notice", "", 4 }); m.Kind != "notice" || m.To != nil {
		t.Errorf("notice %+v", m)
	}
	if m := with(func(m *tuios.Message) { m.To = "human" }); m.To.Kind != "human" {
		t.Errorf("to the person %+v", m.To)
	}
	for name, c := range map[string]struct {
		change func(*tuios.Message)
		want   Party
	}{
		"the person":        {func(m *tuios.Message) { m.From, m.VerifiedHuman = "human", true }, Party{"human", "", "you"}},
		"who says he is":    {func(m *tuios.Message) { m.From = "human" }, Party{"human", "", "someone at a shell"}},
		"the daemon":        {func(m *tuios.Message) { m.From, m.FromLabel = "", "tuios" }, Party{"system", "", "TUIOS"}},
		"another machine":   {func(m *tuios.Message) { m.Origin, m.OriginHost = "link", "attic" }, Party{"remote", "", "bench in tower on attic"}},
		"a shell elsewhere": {func(m *tuios.Message) { m.From, m.FromLabel = "", "" }, Party{"system", "", "a shell"}},
	} {
		if m := with(c.change); m.From != c.want {
			t.Errorf("%s: %+v", name, m.From)
		}
	}
}

// at is some desk.
var at = desk{Window: Window{ID: "w"}, session: "s", pane: "w"}

func TestHeldPromptIsShownWholeOrNotAllowed(t *testing.T) {
	edit := func(text string) tuios.Approval {
		return tuios.Approval{RequestID: "r", Summary: "approve Edit: /a/b.go", Tool: "Edit", Target: "/a/b.go", Options: []string{"once", "always", "deny"},
			AlwaysScope: []string{"Edit(/a/**)"}, Edit: &tuios.Edit{Tool: "Edit", Path: "/a/b.go", Hunks: []tuios.Hunk{{Old: "x\n", New: text}}},
			Risk: []tuios.Risk{{Rule: "env file", Why: "holds secrets"}}}
	}
	p := heldPrompt(at, edit("y\n"), true).msg
	if want := []string{"Edit /a/b.go", "", "- x", "+ y", "", "Always allow covers: Edit(/a/**)"}; !slices.Equal(p.Lines, want) {
		t.Errorf("lines %q", p.Lines)
	}
	if !p.CanAnswer || !slices.Equal(p.Actions, []string{"approve", "approve_always", "deny"}) || p.Risk[0].Rule != "env file" || p.RequestID != "r" {
		t.Errorf("prompt %+v", p)
	}
	for name, text := range map[string]string{
		"too long":          strings.Repeat("line\n", reviewLines+1),
		"hidden characters": "if admin\u202e {",
	} {
		p := heldPrompt(at, edit(text), true).msg
		if p.CanAnswer || p.WhyNot == "" || !slices.Equal(p.Actions, []string{"deny"}) || len(p.Lines) > reviewLines+3 {
			t.Errorf("%s: %+v", name, p)
		}
	}
	if p := heldPrompt(at, edit("y"), false).msg; p.CanAnswer || p.WhyNot != notHuman {
		t.Errorf("without a presence: %+v", p)
	}
	long := heldPrompt(at, edit(strings.Repeat("é", 250)), true).msg
	if !long.CanAnswer || strings.Count(strings.Join(long.Lines, ""), "é") != 250 {
		t.Errorf("a long line is folded, not cut: %q", long.Lines)
	}
}

func TestScreenPrompt(t *testing.T) {
	peek := tuios.Peek{Blocked: true, Found: true, Answerable: true, Kind: "approval", Message: "Do it?", PromptID: "p", Lines: []string{" Do it?"},
		Options: []tuios.Option{{N: 1, Label: "Yes"}}, Actions: []string{"approve", "deny"}}
	if p := screenPrompt(at, peek, nil, true).msg; !p.CanAnswer || p.WhyNot != "" || p.Kind != "approval" || p.PromptID != "p" {
		t.Errorf("%+v", p)
	}
	yes, no := true, false
	for what, c := range map[string]struct {
		change func(*tuios.Peek)
		want   string
	}{
		"partial":                      {func(p *tuios.Peek) { p.Partial = &yes }, unsure},
		"whole":                        {func(p *tuios.Peek) { p.Partial, p.Lines = &no, []string{strings.Repeat("é", 400)} }, ""},
		"an older TUIOS, cut message":  {func(p *tuios.Peek) { p.Message = "Do it? (not all shown)" }, unsure},
		"an older TUIOS, cut line":     {func(p *tuios.Peek) { p.Lines = []string{strings.Repeat("é", 400)} }, unsure},
		"an older TUIOS, a long line":  {func(p *tuios.Peek) { p.Lines = []string{strings.Repeat("é", 399)} }, ""},
		"an older TUIOS, nothing said": {func(*tuios.Peek) {}, ""},
	} {
		q := peek
		c.change(&q)
		if p := screenPrompt(at, q, nil, true).msg; !p.CanAnswer || p.WhyNot != c.want {
			t.Errorf("%s: %+v", what, p)
		}
	}
	unknown := peek
	unknown.Answerable, unknown.Reason, unknown.Kind = false, "no rule", "odd"
	if p := screenPrompt(at, unknown, nil, true).msg; p.CanAnswer || p.WhyNot != "no rule" || p.Kind != "question" {
		t.Errorf("%+v", p)
	}
	unknown.Found = false
	if p := screenPrompt(at, unknown, nil, true).msg; p.CanAnswer || !strings.Contains(p.WhyNot, "Type into the terminal") {
		t.Errorf("%+v", p)
	}
	hides := peek
	hides.Lines = []string{"rm \u200b-rf /"}
	if p := screenPrompt(at, hides, nil, true).msg; p.CanAnswer || !slices.Equal(p.Actions, []string{"deny"}) {
		t.Errorf("hidden characters: %+v", p)
	}
}

func TestAnswerOnScreen(t *testing.T) {
	gemini := `
╭──────────────────────╮
│ > fix the sluice     │
╰──────────────────────╯

✦ Reading
  ⎿ 3 matches

✦ I found it in moat.tf.
  I will write a test first.

╭──────────────────────╮
│ > Type your message  │
╰──────────────────────╯
 ~/keep    no sandbox`
	opencode := `
┃ fix the sluice

▣ I found it.

  ▣ Build
 ┃
 ┃ Ask anything
 ┃
 ╹▀▀▀▀▀▀▀▀▀▀
  ~/keep   ctrl+p commands`
	later := `
❯ who are you

● I am the reviewer.

❯ Review the gate

● It is fine.

────────────
❯
────────────`
	for _, c := range []struct{ name, screen, question, want string }{
		{"another turn followed", later, "who are you", "I am the reviewer."},
		{"the last turn", later, "", "It is fine."},
		{"gemini", gemini, "fix the sluice", "I found it in moat.tf.\nI will write a test first."},
		{"gemini, last answer", gemini, "", "I found it in moat.tf.\nI will write a test first."},
		{"opencode", opencode, "fix the sluice", "▣ I found it."},
		{"the question scrolled away", gemini, "something else entirely", ""},
	} {
		if got := answerOnScreen(c.screen, c.question); got != c.want {
			t.Errorf("%s: %q", c.name, got)
		}
	}
}

func TestShortPath(t *testing.T) {
	for _, c := range [][3]string{{"approve Edit: /a/b/c.go", "/a/b", "approve Edit: c.go"}, {"/etc/x", "/", "/etc/x"}, {"/a/bc", "/a/b", "/a/bc"}, {"x", "", "x"}} {
		if got := shortPath(c[0], c[1]); got != c[2] {
			t.Errorf("%q from %q: %q", c[0], c[1], got)
		}
	}
}
