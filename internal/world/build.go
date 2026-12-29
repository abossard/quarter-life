package world

import (
	"cmp"
	"math"
	"slices"
	"strconv"
	"strings"
	"time"

	"quarterlife/internal/tuios"
)

const (
	maxName    = 80
	maxCmdline = 200
	maxMessage = 240
	maxPath    = 400
	// goneSubagent is how long a finished subagent stays, so that the game can show how it ended.
	goneSubagent = 6 * time.Second
	// frame is what tuios takes off a window's size for its border.
	frame = 2
)

// harnessLabels are the display names of the harnesses that tuios knows.
var harnessLabels = map[string]string{
	"aider": "Aider", "amp": "Amp", "antigravity": "Antigravity", "claude-code": "Claude Code", "cline": "Cline",
	"codex": "Codex", "copilot": "GitHub Copilot", "crush": "Crush", "cursor-agent": "Cursor Agent", "devin": "Devin",
	"droid": "Droid", "gemini-cli": "Gemini CLI", "goose": "goose", "grok": "Grok", "hermes": "Hermes",
	"kilo": "Kilo Code", "kimi": "Kimi", "kiro": "Kiro", "letta": "Letta", "maki": "Maki", "omh": "Oh My Hermes",
	"omp": "oh-my-pi", "opencode": "opencode", "pi": "Pi", "qoder": "Qoder", "qwen": "Qwen Code", "rovo": "Rovo CLI",
	"vibe": "Mistral Vibe",
}

// shells are the programs that only offer a prompt.
var shells = map[string]bool{
	"sh": true, "bash": true, "zsh": true, "fish": true, "dash": true, "ksh": true, "tcsh": true, "csh": true,
	"nu": true, "elvish": true, "xonsh": true, "ash": true, "pwsh": true, "powershell": true, "cmd": true,
	"pwsh.exe": true, "powershell.exe": true, "cmd.exe": true, "login": true,
}

// facts is what the daemon last said, by session name.
type facts struct {
	sessions []tuios.Session
	info     map[string]tuios.SessionInfo
	windows  map[string][]tuios.Window
	agents   map[string]tuios.Agent // by window id
	sizes    map[string][2]int      // columns and rows of a pane, by window id, where they are known exactly
}

func (f *facts) sessionOf(window string) string {
	for _, s := range f.sessions {
		if slices.ContainsFunc(f.windows[s.Name], func(w tuios.Window) bool { return w.ID == window }) {
			return s.Name
		}
	}
	return ""
}

func (f *facts) cwdOf(window string) string {
	for _, w := range f.windows[f.sessionOf(window)] {
		if w.ID == window {
			return w.Cwd
		}
	}
	return ""
}

// build makes the sessions of a World. next is when something in it expires, or zero.
func build(f *facts, c *cast, now time.Time) (sessions []Session, next time.Time) {
	sessions = make([]Session, 0, len(f.sessions))
	live := map[string]bool{}
	for i, s := range f.sessions {
		out := Session{
			ID: s.ID, Name: s.Name, Label: cmp.Or(line(s.DisplayName, maxName), line(s.Name, maxName)),
			Space: line(s.Space, maxName), Accent: accent(s.Accent, s.Name), Rank: i + 1, Dir: line(s.Dir, maxPath),
			Created: s.Created * 1000, Attached: s.Attached,
			Windows: make([]Window, 0, len(f.windows[s.Name])),
		}
		ids := make([]string, 0, len(f.windows[s.Name]))
		for _, w := range f.windows[s.Name] {
			ids = append(ids, w.ID)
			live[w.ID] = true
		}
		spaces := map[int]bool{}
		for _, w := range f.windows[s.Name] {
			win, expires := buildWindow(f, c, s, w, ids, now)
			if !expires.IsZero() && (next.IsZero() || expires.Before(next)) {
				next = expires
			}
			spaces[win.Workspace] = true
			out.Windows = append(out.Windows, win)
		}
		out.Workspaces = buildWorkspaces(f.info[s.Name].WorkspaceNames, spaces)
		sessions = append(sessions, out)
	}
	c.keep(live)
	return sessions, next
}

func buildWorkspaces(names map[string]string, used map[int]bool) []Workspace {
	out := []Workspace{}
	for n := range 9 {
		name := line(names[strconv.Itoa(n+1)], maxName)
		if used[n+1] || name != "" {
			out = append(out, Workspace{N: n + 1, Name: name})
		}
	}
	return out
}

func buildWindow(f *facts, c *cast, s tuios.Session, w tuios.Window, siblings []string, now time.Time) (Window, time.Time) {
	out := Window{
		ID: w.ID, Session: s.ID, Workspace: max(w.Workspace, 1), Cwd: line(w.Cwd, maxPath),
		Title: cmp.Or(given(w.CustomName, w.ID), given(w.DisplayName, w.ID), given(w.Title, w.ID)),
		Cols:  max(w.Width-frame, 1), Rows: max(w.Height-frame, 1), Focused: w.Focused, Exited: w.Exited, Kind: KindShell,
	}
	if size, ok := f.sizes[w.ID]; ok {
		out.Cols, out.Rows = size[0], size[1]
	}
	if p, ok := program(w); ok && !w.Exited {
		out.Kind = KindProcess
		out.Process = &p
		out.Title = cmp.Or(out.Title, p.Name)
	}
	out.Title = cmp.Or(out.Title, "shell")
	if w.Exited {
		return out, time.Time{}
	}
	a, ok := f.agents[w.ID]
	if !ok || a.Exited {
		return out, time.Time{}
	}
	agent, expires := buildAgent(a, now)
	agent.Name = cmp.Or(given(a.Name, w.ID), agent.HarnessLabel)
	l := c.of(w.ID, a.HarnessID, siblings)
	agent.Avatar, agent.Voice = l.avatar, l.voice
	agent.Message, agent.Now = shortPath(agent.Message, w.Cwd), shortPath(agent.Now, w.Cwd)
	out.Kind, out.Agent = KindAgent, &agent
	return out, expires
}

// given is the name of a window, or "" when it is only the one that tuios makes up from the id.
func given(name, id string) string {
	if start, ok := strings.CutPrefix(name, "Terminal "); ok && start != "" && strings.HasPrefix(id, start) {
		return ""
	}
	return line(name, maxName)
}

// program is the first program in the foreground that is not a shell. A window that was started with a
// command of its own runs it under a shell, so the daemon's word for the state is not enough.
func program(w tuios.Window) (Process, bool) {
	for _, p := range w.Processes {
		if shells[strings.TrimPrefix(p.Name, "-")] {
			continue
		}
		return Process{Name: line(p.Name, maxName), Cmdline: cmp.Or(line(p.Cmdline, maxCmdline), line(p.Name, maxName)), PID: p.PID}, true
	}
	if w.ForegroundState == "program" && len(w.Processes) > 0 {
		p := w.Processes[0] // A script.
		return Process{Name: line(p.Name, maxName), Cmdline: line(p.Cmdline, maxCmdline), PID: p.PID}, true
	}
	return Process{}, false
}

var agentStates = map[string]bool{
	"working": true, "needs_input": true, "idle": true, "done": true, "errored": true, "limit_reached": true,
}

func buildAgent(a tuios.Agent, now time.Time) (Agent, time.Time) {
	out := Agent{
		Harness: a.HarnessID, HarnessLabel: harnessLabel(a.HarnessID),
		State: "unknown", StateSince: a.StateAt / int64(time.Millisecond), Message: line(a.Message, maxMessage),
		BlockedBy: a.BlockedBy, NeedsYou: a.NeedsYou, Unread: a.Unread, Queued: a.Queued, FinishedUnread: a.FinishedUnread,
		Subagents: []Subagent{}, Model: line(a.Meta["model"], maxName), ContextPercent: -1, Now: line(a.Meta["now"], maxMessage),
	}
	if agentStates[a.State] {
		out.State = a.State
	}
	if a.Context != nil && a.Context.Percent != nil {
		out.ContextPercent = int(math.Round(*a.Context.Percent))
	}
	var next time.Time
	for _, s := range a.Subagents {
		sub := Subagent{ID: s.ID, Name: cmp.Or(line(s.Description, maxName), line(s.Type, maxName), "helper"), State: "working"}
		if s.State != "running" {
			expires := time.Unix(0, s.EndedAt).Add(goneSubagent)
			if !expires.After(now) {
				continue
			}
			if next.IsZero() || expires.Before(next) {
				next = expires
			}
			sub.State = map[string]string{"failed": "errored"}[s.State]
			sub.State = cmp.Or(sub.State, "done")
		}
		out.Subagents = append(out.Subagents, sub)
	}
	return out, next
}

func harnessLabel(id string) string {
	if label, ok := harnessLabels[id]; ok {
		return label
	}
	if line(id, maxName) == "" {
		return "Agent"
	}
	r := []rune(line(id, maxName))
	return strings.ToUpper(string(r[:1])) + string(r[1:])
}
