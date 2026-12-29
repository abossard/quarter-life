package world

import (
	"cmp"
	"math"
	"path"
	"slices"
	"strconv"
	"strings"
	"time"

	"quarterlife/internal/manager"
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
	sessions  []tuios.Session
	info      map[string]tuios.SessionInfo
	windows   map[string][]tuios.Window
	agents    map[string]tuios.Agent // by window id
	holds     []tuios.Hold
	sizes     map[string][2]int  // columns and rows of a pane, by window id, where they are known exactly
	commands  map[string]Command // the last one that finished, by window id
	recording map[string]bool    // by window id
	found     found
}

func (f *facts) sessionOf(window string) string {
	for _, s := range f.sessions {
		if slices.ContainsFunc(f.windows[s.Name], func(w tuios.Window) bool { return w.ID == window }) {
			return s.Name
		}
	}
	return ""
}

func (f *facts) windowsOf(session string) []string {
	ids := make([]string, 0, len(f.windows[session]))
	for _, w := range f.windows[session] {
		ids = append(ids, w.ID)
	}
	return ids
}

func (f *facts) cwdOf(window string) string {
	for _, w := range f.windows[f.sessionOf(window)] {
		if w.ID == window {
			return w.Cwd
		}
	}
	return ""
}

// builder makes the sessions of a World from the facts.
type builder struct {
	*facts
	cast   *cast
	keeper Keeper
	ages   *ages
	now    time.Time
	next   time.Time // when something in the world expires, or zero
}

// build returns the world without the manager, and the manager's agent, who is told about on their own.
func (b *builder) build() (sessions []Session, own *Agent) {
	sessions = make([]Session, 0, len(b.sessions))
	live := map[string]bool{}
	_, desk, _ := b.keeper.Pane()
	for _, s := range b.sessions {
		all := b.windowsOf(s.Name)
		for _, w := range b.windows[s.Name] {
			if a, ok := b.agents[w.ID]; ok && w.ID == desk && !w.Exited {
				agent := b.buildAgent(a)
				agent.Name = cmp.Or(b.keeper.Status().Name, agent.HarnessLabel)
				agent.Since, agent.StateSince = b.ages.times(a, s.Created*1000)
				own = &agent
			}
		}
		if b.keeper.OwnSession(s.Name, all) {
			continue
		}
		out := Session{
			ID: s.ID, Name: s.Name, Label: cmp.Or(line(s.DisplayName, maxName), line(s.Name, maxName)),
			Space: line(s.Space, maxName), Accent: accent(s.Accent, s.Name), Rank: len(sessions) + 1, Dir: line(s.Dir, maxPath),
			Created: s.Created * 1000, Attached: s.Attached, Branch: line(s.Branch, maxName),
			Windows: make([]Window, 0, len(all)),
			Tasks:   buildTasks(b.found.tasks, s.Name, b.nameOf, b.gameID),
			Ports:   buildPorts(b.found.ports, s.Name, b.keeper.OwnWindow),
			Dirty:   b.found.trees[s.Name].Changes > 0,
			Look:    b.keeper.LookOf(s.Name),
		}
		if t := s.Worktree; t != nil {
			out.Branch = cmp.Or(out.Branch, line(t.Branch, maxName))
			out.Base, out.Group, out.Worktree = line(t.Base, maxName), line(t.Group, maxName), !t.Main
		}
		room := slices.DeleteFunc(all, b.keeper.OwnWindow)
		spaces := map[int]bool{}
		for _, w := range b.windows[s.Name] {
			if b.keeper.OwnWindow(w.ID) {
				continue
			}
			live[w.ID] = true
			win := b.buildWindow(s, w, room)
			if win.Branch == out.Branch {
				win.Branch = "" // Only what is different.
			}
			spaces[win.Workspace] = true
			out.Windows = append(out.Windows, win)
		}
		out.Workspaces = buildWorkspaces(b.info[s.Name].WorkspaceNames, spaces)
		sessions = append(sessions, out)
	}
	b.cast.keep(live)
	return sessions, own
}

func (b *builder) gameID(pane string) string {
	if _, own, ok := b.keeper.Pane(); ok && own == pane {
		return manager.Window
	}
	return pane
}

// nameOf is what TUIOS calls the agent in a window, or the window.
func (b *builder) nameOf(window string) string {
	if a, ok := b.agents[window]; ok {
		return cmp.Or(given(a.Name, window), harnessLabel(a.HarnessID))
	}
	for _, w := range b.windows[b.sessionOf(window)] {
		if w.ID == window {
			return cmp.Or(titleOf(w), "shell")
		}
	}
	return ""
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

func (b *builder) buildWindow(s tuios.Session, w tuios.Window, room []string) Window {
	out := Window{
		ID: w.ID, Session: s.ID, Workspace: max(w.Workspace, 1), Cwd: line(w.Cwd, maxPath), Title: titleOf(w),
		Cols: max(w.Width-frame, 1), Rows: max(w.Height-frame, 1), Focused: w.Focused, Exited: w.Exited, Kind: KindShell,
		Checkpoints: b.found.checkpoints[w.ID], Recording: b.recording[w.ID] && !w.Exited, Hold: b.holdOf(w.ID),
	}
	if c, ok := b.commands[w.ID]; ok {
		out.Command = &c
	}
	for _, summary := range s.Windows {
		if summary.ID == w.ID {
			out.Branch = line(summary.Branch, maxName)
		}
	}
	if size, ok := b.sizes[w.ID]; ok {
		out.Cols, out.Rows = size[0], size[1]
	}
	if p, ok := program(w); ok && !w.Exited {
		out.Kind = KindProcess
		out.Process = &p
		out.Title = cmp.Or(out.Title, p.Name)
	}
	out.Title = cmp.Or(out.Title, "shell")
	a, ok := b.agents[w.ID]
	if w.Exited || !ok || a.Exited {
		return out
	}
	agent := b.buildAgent(a)
	agent.Since, agent.StateSince = b.ages.times(a, s.Created*1000)
	agent.Name = cmp.Or(given(a.Name, w.ID), agent.HarnessLabel)
	agent.Message, agent.Now = shortPath(agent.Message, w.Cwd), shortPath(agent.Now, w.Cwd)
	if out.Hold != nil {
		agent.HeldBy = out.Hold.By
	}
	name := b.keeper.NameOf(manager.Person{Window: w.ID, Session: s.ID, SessionName: s.Name, Real: agent.Name, Harness: a.HarnessID, Task: b.taskOf(w, agent)})
	agent.DisplayName, agent.Title, agent.Pronouns = name.Display, name.Title, name.Pronouns
	l := b.cast.of(w.ID, name.Pronouns, room)
	agent.Avatar, agent.Voice = l.avatar, l.voice
	out.Kind, out.Agent = KindAgent, &agent
	return out
}

// taskOf is what somebody works on, so that they get a name and a title that fit.
func (b *builder) taskOf(w tuios.Window, a Agent) string {
	for _, t := range b.found.tasks {
		if t.Holder != nil && t.Holder.Window == w.ID && lanes[t.Stage] != "done" {
			return line(t.Title, maxMessage)
		}
	}
	return strings.TrimSpace(a.Message + " " + a.Now)
}

// holdOf is the oldest hold that somebody in a window keeps.
func (b *builder) holdOf(window string) *Hold {
	for _, h := range b.holds {
		if h.Holder == window && window != "" {
			return &Hold{Name: line(h.Name, maxName), By: cmp.Or(b.nameOf(window), line(h.Label, maxName)), Reason: line(h.Reason, maxMessage),
				Since: h.TakenAt / int64(time.Millisecond), Until: h.ExpiresAt / int64(time.Millisecond)}
		}
	}
	return nil
}

func titleOf(w tuios.Window) string {
	return cmp.Or(given(w.CustomName, w.ID), given(w.DisplayName, w.ID), given(w.Title, w.ID))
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
	if w.ForegroundState == "" && len(w.Processes) == 0 && !w.AtPrompt {
		return olderProgram(w)
	}
	return Process{}, false
}

// olderProgram is for a TUIOS that does not list the processes in the foreground. It names the program that it saw there
// last, but never a shell, and a script looks like one. A shell that marks its commands says what it was told to run.
func olderProgram(w tuios.Window) (Process, bool) {
	told := toldToRun(w.RunningCmdline)
	name := w.ForegroundCmd
	if shells[strings.TrimPrefix(name, "-")] {
		name = ""
	}
	if name = cmp.Or(name, told); name == "" {
		return Process{}, false
	}
	p := Process{Name: line(name, maxName)}
	p.Cmdline = p.Name
	if told != "" {
		p.Cmdline = line(w.RunningCmdline, maxCmdline)
	}
	return p, true
}

// toldToRun is the name of the program in a command line, or "" when it only starts another shell. That one tells
// nothing about what runs in it.
func toldToRun(cmdline string) string {
	words := strings.Fields(cmdline)
	for len(words) > 0 && (strings.Contains(words[0], "=") || slices.Contains([]string{"exec", "command", "env", "nohup", "time"}, words[0])) {
		words = words[1:]
	}
	if len(words) > 1 && shells[path.Base(words[0])] {
		words = words[1:] // A script, unless it is a flag.
	}
	if len(words) == 0 || strings.HasPrefix(words[0], "-") || shells[path.Base(words[0])] {
		return ""
	}
	return path.Base(words[0])
}

var agentStates = map[string]bool{
	"working": true, "needs_input": true, "idle": true, "done": true, "errored": true, "limit_reached": true,
}

func (b *builder) buildAgent(a tuios.Agent) Agent {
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
	if a.Parent != nil && !a.Parent.Gone {
		out.Parent = b.gameID(a.Parent.Window)
	}
	for _, s := range a.Subagents {
		sub := Subagent{ID: s.ID, Name: cmp.Or(line(s.Description, maxName), line(s.Type, maxName), "helper"), State: "working"}
		if s.State != "running" {
			expires := time.Unix(0, s.EndedAt).Add(goneSubagent)
			if !expires.After(b.now) {
				continue
			}
			if b.next.IsZero() || expires.Before(b.next) {
				b.next = expires
			}
			sub.State = map[string]string{"failed": "errored"}[s.State]
			sub.State = cmp.Or(sub.State, "done")
		}
		out.Subagents = append(out.Subagents, sub)
	}
	return out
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
