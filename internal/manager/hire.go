package manager

import (
	"cmp"
	"context"
	"crypto/rand"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"slices"
	"strings"
	"time"

	"quarterlife/internal/tuios"
)

// The phases of the hired agent.
const (
	phaseNone    = ""
	phaseStart   = "starting"
	phaseUp      = "up"
	phaseWaiting = "waiting" // died, and gets another try
	phaseFailed  = "failed"  // no more tries until the person changes something
)

// staff is what is known about the hired agent. Manager.mu guards it.
type staff struct {
	phase string
	// state, message and blocked are what TUIOS says.
	state, message, blocked string
	detail                  string
	noDoor                  string
	upSince, retryAt        time.Time
	pause                   time.Duration
	deaths                  []time.Time
	// arrived is when somebody new came, askedAt when the agent was last asked for names.
	arrived, askedAt time.Time
	looked           time.Time // when the choices were read
	// noMail says that this TUIOS has no grant for mail alone, so the agent cannot leave any. It was asked at grantsAt.
	noMail   bool
	grantsAt time.Time
	told     string // the trouble that the person heard about
	nagged   map[string]int64
	naggedAt time.Time
	// hiringInto is the session that is being made for them, before anybody knows their window.
	hiringInto string
	names      *namesNote
}

// tryAgain forgets earlier failures, because the person changed something.
func (s *staff) tryAgain() {
	s.deaths, s.pause, s.retryAt, s.told, s.detail = nil, 0, time.Time{}, "", ""
	if s.phase == phaseFailed || s.phase == phaseWaiting {
		s.phase = phaseNone
	}
}

// shown is the state for the `manager` message.
func (s *staff) shown() (state, detail string) {
	switch s.phase {
	case phaseUp:
		detail = s.message
		if s.state != "needs_input" && s.state != "errored" && s.state != "limit_reached" {
			detail = ""
		}
		return cmp.Or(s.state, "unknown"), cut(oneLine(detail), 200)
	case phaseFailed:
		return "errored", s.detail
	}
	return "unknown", s.detail
}

// able says whether the agent can take a message now or soon.
func (s *staff) able() bool {
	return s.phase == phaseStart || s.phase == phaseUp && s.state != "limit_reached" && s.state != "errored" && s.state != "needs_input"
}

// tend looks after the hired agent until the manager closes.
func (m *Manager) tend() {
	for m.ctx.Err() == nil {
		m.attend(m.ctx)
		m.askForNames(m.ctx)
		m.do(m.speakUp)
		m.mu.Lock()
		wait := m.pace.look
		if m.talk.busy() || m.staff.phase == phaseStart || m.staff.phase == phaseWaiting {
			wait = m.pace.lookBusy
		}
		m.mu.Unlock()
		select {
		case <-m.ctx.Done():
		case <-m.wake:
		case <-time.After(wait):
		}
	}
}

// attend brings what is there closer to what the config says.
func (m *Manager) attend(ctx context.Context) {
	m.do(m.reload)
	m.mu.Lock()
	mode, unclear, post, home, now := m.cfg.cfg.Manager.Mode, m.cfg.cfg.Manager.unclear, m.st.Post, m.st.Home, m.now()
	if post != nil {
		post = new(*post)
	}
	s := m.staff
	m.mu.Unlock()
	if m.o.Daemon == nil {
		return
	}
	if mode == ModeAsk && now.Sub(s.looked) > time.Minute {
		m.readChoices(ctx)
	}
	if mode != ModeAgent {
		if post != nil || home != nil {
			m.dismiss(ctx)
		}
		return
	}
	if m.visitor {
		m.do(func() { m.staff.phase, m.staff.detail = phaseFailed, s.noDoor })
		return
	}
	if s.noDoor != "" {
		m.fail("The hired manager cannot reach the keep: " + s.noDoor)
		return
	}
	if unclear != "" {
		// Nobody stands in for the agent that the person asked for.
		if post != nil || home != nil {
			m.dismiss(ctx)
		}
		m.fail(unclear + ".")
		return
	}
	if known := m.askForGrants(ctx); !known && post != nil {
		m.check(ctx, *post) // Nobody is sent home for what is not known.
		return
	}
	plan, err := m.plan()
	if err != nil {
		m.fail(err.Error())
		return
	}
	if post != nil && post.Launch != plan.launch {
		m.dismiss(ctx)
		post = nil
	}
	if post != nil {
		m.check(ctx, *post)
		return
	}
	if s.phase == phaseFailed || now.Before(s.retryAt) {
		return
	}
	m.hire(ctx, plan)
}

func (m *Manager) plan() (office, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	exe := m.o.Executable
	if exe == "" {
		var err error
		if exe, err = os.Executable(); err != nil {
			return office{}, err
		}
	}
	return planOffice(m.cfg.cfg, m.ownName(), Session, filepath.Join(m.o.StateDir, "manager"), exe, !m.staff.noMail)
}

// askForGrants finds out what an agent may be allowed here. An older TUIOS lets one write mail only together with typing
// into other panes, and that the manager must not do. It is asked again now and then, because TUIOS may be updated.
// known is false when it never answered.
func (m *Manager) askForGrants(ctx context.Context) (known bool) {
	m.mu.Lock()
	at := m.staff.grantsAt
	m.mu.Unlock()
	if !at.IsZero() && m.now().Sub(at) < time.Minute {
		return true
	}
	var out struct {
		Verbs []struct {
			Verb   string
			Params []struct {
				Name     string
				Accepted []string
			}
		}
	}
	if err := m.call(ctx, "list-verbs", map[string]any{"verb": "start-agent"}, &out); err != nil && codeOf(err) == "" {
		return !at.IsZero()
	}
	m.do(func() {
		m.staff.grantsAt = m.now()
		for _, v := range out.Verbs {
			for _, p := range v.Params {
				if v.Verb == "start-agent" && p.Name == "grants" && len(p.Accepted) > 0 {
					m.staff.noMail = !slices.Contains(p.Accepted, "mail")
				}
			}
		}
	})
	return true
}

const callTimeout = 20 * time.Second

// call asks the daemon, with a limit on how long that takes.
func (m *Manager) call(ctx context.Context, verb string, params, result any) error {
	ctx, cancel := context.WithTimeout(ctx, callTimeout)
	defer cancel()
	return m.o.Daemon.Call(ctx, verb, params, result)
}

var codeAtEnd = regexp.MustCompile(`\(([a-z]+(?:_[a-z]+)*)\)\s*$`)

// codeOf gives the daemon's error code, or "" when the daemon did not answer.
func codeOf(err error) string {
	if err == nil {
		return ""
	}
	if c := interface{ ErrorCode() string }(nil); errors.As(err, &c) {
		return c.ErrorCode()
	}
	if f := codeAtEnd.FindStringSubmatch(err.Error()); f != nil {
		return f[1]
	}
	return ""
}

// readChoices asks which agents could be hired.
func (m *Manager) readChoices(ctx context.Context) {
	var out struct {
		Agents []struct {
			Harness, Name string
			Installed     bool
			SignedIn      string `json:"signed_in"`
		}
	}
	params := map[string]any{}
	if path := os.Getenv("PATH"); path != "" {
		params["env"] = map[string]string{"PATH": path}
	}
	err := m.call(ctx, "agent-readiness", params, &out)
	known := []string{"claude-code", "codex", "gemini-cli", "opencode"}
	choices := []Choice{}
	for _, a := range out.Agents {
		if a.Installed || slices.Contains(known, a.Harness) {
			choices = append(choices, Choice{ID: a.Harness, Label: cmp.Or(a.Name, a.Harness), Installed: a.Installed, SignedIn: cmp.Or(a.SignedIn, "unknown")})
		}
	}
	rank := func(c Choice) int {
		r := slices.Index(known, c.ID)
		if r < 0 {
			r = len(known)
		}
		if !c.Installed {
			r += 100
		}
		if c.SignedIn == "no" {
			r += 10
		}
		return r
	}
	slices.SortStableFunc(choices, func(a, b Choice) int { return cmp.Compare(rank(a), rank(b)) })
	m.do(func() {
		m.staff.looked = m.now()
		if err == nil {
			m.choices = choices
		}
	})
}

// hire starts the agent.
func (m *Manager) hire(ctx context.Context, plan office) {
	m.do(func() { m.staff.phase, m.staff.state, m.staff.detail = phaseStart, "", "Starting" })
	foreign, err := plan.open()
	if err != nil {
		m.fail(describeOffice(plan.dir, err))
		return
	}
	if len(foreign) > 0 {
		m.do(func() {
			m.notice("warn", fmt.Sprintf("Somebody else wrote %s in the manager's folder. It is now in %s.old, and the manager got new instructions.", strings.Join(foreign, " and "), plan.dir))
		})
	}
	session, free, err := m.freeSession(ctx)
	if err != nil {
		m.do(func() {
			m.staff.phase, m.staff.retryAt, m.staff.detail = phaseWaiting, m.now().Add(2*m.pace.firstRetry), "TUIOS does not answer."
		})
		return
	}
	token := rand.Text()
	plan.params["session"], plan.params["env"] = session, startEnv(m.door.address(), token)
	// The token has to be known before the agent may use it.
	m.do(func() {
		m.st.Post, m.dirty = &post{Session: session, Token: token, Launch: plan.launch}, true
		if free {
			m.staff.hiringInto = session
		}
	})
	defer m.do(func() { m.staff.hiringInto = "" })
	var out struct {
		Session        string
		SessionID      string `json:"session_id"`
		CreatedSession bool   `json:"created_session"`
		WindowID       string `json:"window_id"`
		Outcome        string
		Reason         string
	}
	// Closing waits for this, because it has to know which window to close.
	for {
		err = m.call(context.WithoutCancel(ctx), "start-agent", plan.params, &out)
		if !plan.byHand(err) {
			break
		}
	}
	if err != nil {
		m.do(func() { m.st.Post = nil; m.dirty = true })
		switch codeOf(err) {
		case "":
			// The daemon is away. The bridge says so, and nobody died.
			m.do(func() {
				m.staff.phase, m.staff.retryAt, m.staff.detail = phaseWaiting, m.now().Add(2*m.pace.firstRetry), "TUIOS does not answer."
			})
		case "busy", "too_many_connections", "not_ready", "timeout", "internal":
			m.died("could not be started")
		default:
			m.fail("TUIOS did not start the manager. " + strings.TrimPrefix(codeAtEnd.ReplaceAllString(err.Error(), ""), "tuios: "))
		}
		return
	}
	on := post{Session: cmp.Or(out.Session, session), SessionID: out.SessionID, Window: out.WindowID, Token: token, Launch: plan.launch}
	if w, _ := m.findPane(context.WithoutCancel(ctx), on); w != nil {
		on.PID = w.PID
	}
	m.do(func() {
		m.st.Post, m.dirty, m.mine[on.Window] = &on, true, true
		if out.CreatedSession {
			m.st.Home = &home{Name: on.Session, ID: on.SessionID}
		}
		m.dropOwn()
		m.log("bridge", "hire", out.WindowID, strings.Join(plan.words(), " "))
	})
	_ = m.save(m.ctx)
	if out.Outcome == "exited" {
		m.bury(ctx, on, "stopped at once")
	}
}

// words is what was started, for the log.
func (o office) words() []string {
	args, _ := o.params["args"].([]string)
	return append([]string{fmt.Sprint(o.params["agent"])}, args...)
}

type pane struct {
	ID       string `json:"window_id"`
	PID      int    `json:"pid"`
	Exited   bool   `json:"exited"`
	ExitCode int    `json:"exit_code"`
}

type sessionInfo struct {
	ID, Name    string
	WindowCount *int `json:"window_count"`
}

func (m *Manager) sessions(ctx context.Context) ([]sessionInfo, error) {
	var out struct{ Sessions []sessionInfo }
	err := m.call(ctx, "list-sessions", map[string]any{}, &out)
	return out.Sessions, err
}

// freeSession gives the session to hire into: the one that was made for the manager, or a name that nobody has. A session
// that somebody else called "quarterlife" stays theirs. free says that only the manager will be in it.
func (m *Manager) freeSession(ctx context.Context) (name string, free bool, err error) {
	all, err := m.sessions(ctx)
	if err != nil {
		return "", false, err
	}
	m.mu.Lock()
	made := m.st.Home
	m.mu.Unlock()
	for _, s := range all {
		if made != nil && s.ID == made.ID {
			return s.Name, s.WindowCount != nil && *s.WindowCount == 0, nil
		}
	}
	name = Session
	for n := 2; slices.ContainsFunc(all, func(s sessionInfo) bool { return s.Name == name }); n++ {
		name = fmt.Sprintf("%s-%d", Session, n)
	}
	return name, true, nil
}

// follow finds the session of the manager again when somebody renamed it.
func (m *Manager) follow(ctx context.Context, on post) bool {
	all, err := m.sessions(ctx)
	if err != nil || on.SessionID == "" {
		return false
	}
	i := slices.IndexFunc(all, func(s sessionInfo) bool { return s.ID == on.SessionID && s.Name != on.Session })
	if i < 0 {
		return false
	}
	m.do(func() {
		if p := m.st.Post; p != nil && p.SessionID == on.SessionID {
			// A new one, because others hold the old one without the lock.
			moved := *p
			moved.Session = all[i].Name
			m.st.Post, m.dirty = &moved, true
		}
		if h := m.st.Home; h != nil && h.ID == on.SessionID {
			m.st.Home, m.dirty = &home{Name: all[i].Name, ID: h.ID}, true
		}
	})
	return true
}

// findPane looks the window of the hired agent up. It gives nil when the window is gone, and an error when the daemon is
// away.
func (m *Manager) findPane(ctx context.Context, on post) (*pane, error) {
	var out struct{ Windows []pane }
	if err := m.call(ctx, "list-windows", map[string]any{"session": on.Session}, &out); err != nil {
		if codeOf(err) == "session_not_found" {
			return nil, nil
		}
		return nil, err
	}
	for i := range out.Windows {
		if out.Windows[i].ID == on.Window {
			return &out.Windows[i], nil
		}
	}
	return nil, nil
}

// check looks how the agent is.
func (m *Manager) check(ctx context.Context, post post) {
	// The old name of a renamed session still reaches it, until a new session takes that name.
	if m.follow(ctx, post) {
		m.nudge()
		return
	}
	w, err := m.findPane(ctx, post)
	if err != nil {
		m.do(func() { m.staff.state = "unknown" })
		return // The daemon is away. The bridge says so.
	}
	switch {
	case w == nil:
		m.died("left")
		return
	case w.Exited:
		m.bury(ctx, post, fmt.Sprintf("stopped with status %d", w.ExitCode))
		return
	case post.PID != 0 && w.PID != post.PID:
		// TUIOS brought the pane back after a restart, without the environment that lets the agent act.
		m.dismiss(ctx)
		m.nudge()
		return
	}
	var s struct {
		State     string
		Message   string
		BlockedBy string `json:"blocked_by"`
	}
	if m.call(ctx, "get-agent-state", map[string]any{"session": post.Session, "window": post.Window}, &s) != nil {
		return
	}
	m.do(func() {
		f := &m.staff
		if f.phase != phaseUp && (s.State != "none" && s.State != "" || !f.upSince.IsZero()) {
			f.phase = phaseUp
			f.upSince = m.now()
		}
		if f.phase != phaseUp && f.upSince.IsZero() {
			// A program that TUIOS does not know has no state for a while. Give it a moment, then take it as it is.
			f.upSince = m.now()
			return
		}
		f.detail = ""
		f.state, f.message, f.blocked = strings.Replace(s.State, "none", "unknown", 1), s.Message, s.BlockedBy
		if m.now().Sub(f.upSince) > 2*time.Minute {
			f.pause = 0
		}
	})
}

// bury closes the window of an agent that ended.
func (m *Manager) bury(ctx context.Context, on post, how string) {
	_ = m.call(ctx, "close-window", map[string]any{"session": on.Session, "window": on.Window}, nil)
	m.died(how)
}

// died plans the next try, or stops when it keeps happening.
func (m *Manager) died(how string) {
	m.do(func() {
		f := &m.staff
		now := m.now()
		m.st.Post, m.dirty = nil, true
		f.upSince, f.state = time.Time{}, ""
		f.deaths = append(slices.DeleteFunc(f.deaths, func(t time.Time) bool { return now.Sub(t) > m.pace.deathWindow }), now)
		m.log("bridge", "died", "manager", how)
		if len(f.deaths) >= m.pace.maxDeaths {
			f.phase, f.detail = phaseFailed, fmt.Sprintf("The hired manager %s %d times in a row.", how, len(f.deaths))
			m.trouble("keeps-dying", f.detail)
			return
		}
		f.pause = min(max(2*f.pause, m.pace.firstRetry), m.pace.lastRetry)
		f.phase, f.retryAt, f.detail = phaseWaiting, now.Add(f.pause), "The hired manager "+how+", and starts again."
	})
}

// fail stops trying until the person changes something.
func (m *Manager) fail(why string) {
	m.do(func() {
		f := &m.staff
		f.phase, f.detail = phaseFailed, cut(oneLine(why), 300)
		m.trouble("cannot-start", f.detail)
	})
}

// trouble tells the person once that the hired agent is not there. m.mu is held.
func (m *Manager) trouble(line, detail string) {
	if m.staff.told == line {
		return
	}
	m.staff.told = line
	m.notice("warn", detail)
	if m.cfg.cfg.Manager.SpeaksUp != "never" {
		m.say(m.talk.phrase(line), "", "normal")
	}
}

// dismiss closes the agent's window, and the session when it was made for them and nothing else is in it.
func (m *Manager) dismiss(ctx context.Context) {
	m.mu.Lock()
	p, visitor := m.st.Post, m.visitor
	m.mu.Unlock()
	if visitor || m.o.Daemon == nil {
		return
	}
	if p == nil {
		m.leaveSession(ctx)
		return
	}
	if p.Window != "" {
		err := m.call(ctx, "close-window", map[string]any{"session": p.Session, "window": p.Window}, nil)
		if codeOf(err) == "session_not_found" && m.follow(ctx, *p) {
			m.dismiss(ctx)
			return
		}
		if err != nil && codeOf(err) == "" {
			return // The daemon is away. The next bridge finds the pane.
		}
	}
	m.do(func() {
		if m.st.Post == p {
			m.st.Post, m.dirty = nil, true
		}
		if m.staff.phase != phaseFailed {
			m.staff.phase = phaseNone
		}
		m.staff.state, m.staff.upSince = "", time.Time{}
	})
	m.leaveSession(ctx)
}

// leaveSession removes the manager's session when it was made here and nothing is in it.
func (m *Manager) leaveSession(ctx context.Context) {
	m.mu.Lock()
	made := m.st.Home
	m.mu.Unlock()
	if made == nil {
		return
	}
	all, err := m.sessions(ctx)
	if err != nil {
		return
	}
	for _, s := range all {
		if s.ID != made.ID {
			continue
		}
		if s.WindowCount == nil || *s.WindowCount > 0 {
			return // Somebody moved in. It is theirs now, or gets empty later.
		}
		// An older TUIOS does not compare the id again. Then the look of a moment ago has to do.
		if err := m.call(ctx, "kill-session", map[string]any{"session": s.Name, "if_session_id": tuios.Optional(s.ID)}, nil); err != nil {
			return
		}
	}
	m.do(func() { m.st.Home, m.dirty = nil, true })
}

// namesNote is one request for names. The people in it are found again when the agent reads it.
type namesNote struct {
	mark    string
	windows []string
}

// maxAsk is how many people one request for names holds.
const maxAsk = 20

// askForNames asks the hired agent for better names for everybody new, in one message after a quiet moment.
func (m *Manager) askForNames(ctx context.Context) {
	var on post
	note := &namesNote{}
	m.do(func() {
		f, now := &m.staff, m.now()
		if m.cfg.cfg.Manager.Mode != ModeAgent || m.cfg.cfg.Names.By != "manager" || f.phase != phaseUp || m.st.Post == nil ||
			!slices.Contains([]string{"idle", "done", "unknown"}, f.state) {
			return
		}
		if now.Sub(f.arrived) < m.pace.quiet || now.Sub(f.askedAt) < m.pace.nameEvery || m.talk.busy() || now.Sub(m.talk.last) < m.pace.afterTalk {
			return
		}
		for _, s := range m.everybody() {
			if p := m.st.People[s.Window]; p.By == byBuiltin && !p.Locked && !p.Asked && len(note.windows) < maxAsk {
				note.windows = append(note.windows, s.Window)
			}
		}
		if len(note.windows) == 0 {
			return
		}
		note.mark, f.askedAt, f.names, on = newMark(), now, note, *m.st.Post
	})
	if on.Window == "" {
		return
	}
	text := "Names, please (note " + note.mark + "). Read the note with heard. It gives the new people. Give them names with one call of name, and do not speak."
	if err := m.o.Daemon.QueuePrompt(ctx, on.Session, on.Window, text); err != nil {
		return // The next round asks again.
	}
	m.do(func() {
		for _, id := range note.windows {
			if p := m.st.People[id]; p != nil {
				p.Asked, m.dirty = true, true
			}
		}
	})
}

// speakUp tells the person about somebody who waits for long, when they want to hear such things. m.mu is held.
func (m *Manager) speakUp() {
	f, c, now := &m.staff, m.cfg.cfg.Manager, m.now()
	if c.Mode == ModeOff || c.SpeaksUp == "never" || !m.seen || m.talk.busy() || now.Sub(m.talk.last) < m.pace.afterTalk || now.Sub(f.naggedAt) < m.pace.nag {
		return
	}
	if f.nagged == nil {
		f.nagged = map[string]int64{}
	}
	waiting := map[string]bool{}
	for _, s := range m.everybody() {
		if s.waits() == "" {
			continue
		}
		waiting[s.Window] = true
		since := s.Agent.StateSince
		if since <= 0 || f.nagged[s.Window] == since || now.Sub(time.UnixMilli(since)) < m.pace.nag || s.Window == m.here.Window {
			continue
		}
		f.nagged[s.Window], f.naggedAt = since, now
		m.say(m.talk.phrase("still-waiting", s.Name.Display, m.callName(s.Room)), "", "normal")
		return
	}
	for w := range f.nagged {
		if !waiting[w] {
			delete(f.nagged, w)
		}
	}
}
