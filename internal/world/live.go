package world

import (
	"cmp"
	"context"
	"errors"
	"maps"
	"reflect"
	"slices"
	"sync"
	"sync/atomic"
	"time"

	"quarterlife/internal/tuios"
)

const (
	settle       = 40 * time.Millisecond  // Events come in groups, so wait a moment before asking.
	minRefresh   = 100 * time.Millisecond // The least time between two rounds of questions.
	worldEvery   = 250 * time.Millisecond // At most 4 world frames a second.
	reconcile    = 20 * time.Second       // Accent, space and order of sessions change without an event.
	callTimeout  = 10 * time.Second
	promptRepeek = 400 * time.Millisecond
	// agentRefresh is how old the list of agents may get while some of them draw. Most of what changes in it
	// comes with an event, but a new message in the same state does not.
	agentRefresh = 2 * time.Second
)

// Live follows a TUIOS daemon and tells the game about it.
type Live struct {
	client *tuios.Client
	link   *tuios.Link

	mu    sync.Mutex // guards dirty
	dirty dirty
	wake  chan struct{}

	drawn   atomic.Bool // a pane drew something since the agents were asked about
	pulse   pulse
	screens *screens
	typing  chan keystrokes

	// Only the goroutine of Run uses these.
	facts    facts
	cast     *cast
	cursors  map[string]uint64 // last mail told, by session name
	mailBase uint64
	items    map[string][]tuios.Attention // open Inbox items, by window id
	peeked   map[string]time.Time

	out       sync.Mutex // guards what follows, and the order of what the game hears
	sink      func(Message)
	status    Tuios
	rev       int
	sent      []Session
	lastWorld time.Time
	prompts   map[string]*openPrompt // by window id
}

// dirty is what has to be asked again.
type dirty struct {
	everything bool
	baseline   bool // take the mail that is there as old
	sessions   bool
	agents     bool
	inbox      bool
	info       map[string]bool // session names
	windows    map[string]bool // session names
	mail       map[string]bool // session names
	prompts    map[string]bool // window ids; true sends the prompt even when it did not change
	sizes      map[string][2]int
}

func newDirty() dirty {
	return dirty{info: map[string]bool{}, windows: map[string]bool{}, mail: map[string]bool{},
		prompts: map[string]bool{}, sizes: map[string][2]int{}}
}

// New returns a Live for the daemon at socket. Run starts it.
func New(socket string, roster Roster) *Live {
	l := &Live{
		client: tuios.New(socket), link: tuios.NewLink(socket), dirty: newDirty(), wake: make(chan struct{}, 1),
		typing: make(chan keystrokes, 256), cast: newCast(roster), cursors: map[string]uint64{},
		items: map[string][]tuios.Attention{}, peeked: map[string]time.Time{}, prompts: map[string]*openPrompt{},
		sent:  []Session{},
		facts: facts{info: map[string]tuios.SessionInfo{}, windows: map[string][]tuios.Window{}, sizes: map[string][2]int{}},
	}
	l.pulse.ch = make(chan struct{})
	l.screens = newScreens(l)
	return l
}

// Run follows the daemon until ctx ends.
func (l *Live) Run(ctx context.Context) {
	defer l.client.Close()
	var wg sync.WaitGroup
	defer wg.Wait()
	wg.Go(func() { l.link.Run(ctx, l) })
	wg.Go(func() { l.screens.run(ctx) })
	wg.Go(func() { l.typeKeys(ctx) })

	slow := time.NewTicker(reconcile)
	defer slow.Stop()
	drew := time.NewTicker(agentRefresh)
	defer drew.Stop()
	again := time.NewTimer(time.Hour) // For what is due without an event.
	defer again.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case <-slow.C:
			l.mark(func(d *dirty) { d.sessions = true })
			continue
		case <-drew.C:
			if l.drawn.Swap(false) {
				l.mark(func(d *dirty) { d.agents = true })
			}
			continue
		case <-l.wake:
		case <-again.C:
		}
		if !sleep(ctx, settle) {
			return
		}
		if l.connected() {
			d := l.take()
			if err := l.refresh(ctx, d); err != nil && ctx.Err() == nil {
				// Most likely the daemon went away. What was not asked has to be asked again.
				time.AfterFunc(time.Second, func() {
					l.mark(func(n *dirty) { n.everything, n.baseline = true, n.baseline || d.baseline })
				})
				continue
			}
		}
		again.Reset(l.publish(time.Now()))
		if !sleep(ctx, minRefresh-settle) {
			return
		}
	}
}

func sleep(ctx context.Context, d time.Duration) bool {
	select {
	case <-ctx.Done():
		return false
	case <-time.After(d):
		return true
	}
}

func (l *Live) mark(f func(*dirty)) {
	l.mu.Lock()
	f(&l.dirty)
	l.mu.Unlock()
	select {
	case l.wake <- struct{}{}:
	default:
	}
}

func (l *Live) take() dirty {
	l.mu.Lock()
	defer l.mu.Unlock()
	d := l.dirty
	l.dirty = newDirty()
	return d
}

// Join sets where messages for the game go. Before any of them, it calls first with what a new game has to
// know, in order. Neither function may block.
func (l *Live) Join(first func(Tuios, []Message), sink func(Message)) {
	l.out.Lock()
	defer l.out.Unlock()
	now := []Message{l.worldLocked()}
	for _, id := range slices.Sorted(maps.Keys(l.prompts)) {
		now = append(now, l.prompts[id].msg)
	}
	if !l.status.Connected {
		now = append(now, NewNotice("warn", "There is no TUIOS daemon to show. Waiting for one."))
	}
	first(l.status, now)
	l.sink = sink
}

// Leave takes the sink away and forgets which panes were watched.
func (l *Live) Leave() {
	l.out.Lock()
	l.sink = nil
	l.out.Unlock()
	l.screens.watch(nil)
}

func (l *Live) connected() bool {
	l.out.Lock()
	defer l.out.Unlock()
	return l.status.Connected
}

func (l *Live) emit(m Message) {
	l.out.Lock()
	defer l.out.Unlock()
	l.emitLocked(m)
}

func (l *Live) emitLocked(m Message) {
	if l.sink != nil {
		l.sink(m)
	}
}

func (l *Live) worldLocked() World {
	return World{Type: "world", Rev: l.rev, Sessions: l.sent}
}

// place finds a window that the game knows and the name of its session.
func (l *Live) place(window string) (session string, w Window, err error) {
	l.out.Lock()
	defer l.out.Unlock()
	for _, s := range l.sent {
		for _, w := range s.Windows {
			if w.ID == window {
				return s.Name, w, nil
			}
		}
	}
	return "", Window{}, &Fault{Code: "window_not_found", Message: "That workstation is gone."}
}

// Voice returns the voice of the agent in a window.
func (l *Live) Voice(window string) (int, bool) {
	_, w, err := l.place(window)
	if err != nil || w.Agent == nil {
		return 0, false
	}
	return w.Agent.Voice, true
}

// Up is called by the link.
func (l *Live) Up(hello tuios.Hello, human, fresh bool) {
	l.out.Lock()
	was := l.status
	l.status = Tuios{Connected: true, Version: line(hello.DaemonVersion, maxName), Human: human}
	switch {
	case !was.Connected && was.Version != "":
		l.tellStatusLocked("info", "The TUIOS daemon is back.")
	case !was.Connected:
		l.tellStatusLocked("info", "Connected to TUIOS "+l.status.Version+".")
	}
	l.out.Unlock()
	l.mark(func(d *dirty) { d.everything, d.baseline = true, d.baseline || fresh })
	l.screens.redraw("")
}

// Down is called by the link.
func (l *Live) Down(error) {
	l.out.Lock()
	defer l.out.Unlock()
	was := l.status.Connected
	l.status.Connected, l.status.Human = false, false
	if was {
		l.tellStatusLocked("error", "Lost the TUIOS daemon. Looking for it.")
	}
}

func (l *Live) tellStatusLocked(level, text string) {
	n, status := NewNotice(level, text), l.status
	n.Tuios = &status
	l.emitLocked(n)
}

// Event is called by the link. It only notes what to ask again, so it never holds the daemon up.
func (l *Live) Event(ev tuios.Event) {
	if ev.Host != "" {
		return // From a linked machine, whose sessions are not in this keep.
	}
	switch ev.Type {
	case "output":
		l.screens.touch(ev.Window)
		l.drawn.Store(true)
		if l.asking(ev.Window) {
			l.mark(func(d *dirty) { d.prompts[ev.Window] = d.prompts[ev.Window] })
		}
	case "transcript":
		l.pulse.beat()
	case "agent-activity", "agent-seen", "agent-meta":
		l.mark(func(d *dirty) { d.agents = true })
	case "agent-state":
		l.mark(func(d *dirty) {
			d.agents, d.inbox = true, true
			d.windows[ev.Session] = true
			d.prompts[ev.Window] = d.prompts[ev.Window]
		})
	case "agent-message":
		l.mark(func(d *dirty) { d.agents, d.mail[ev.Session] = true, true })
	case "attention":
		l.mark(func(d *dirty) { d.agents, d.inbox = true, true })
	case "session-created", "session-closed", "session-labelled", "client-session-changed":
		l.mark(func(d *dirty) { d.sessions, d.agents = true, true })
	case "workspace-renamed":
		l.mark(func(d *dirty) { d.info[ev.Session] = true })
	case "layout-changed", "window-moved":
		l.screens.redraw(ev.Window)
		l.mark(func(d *dirty) { d.sessions, d.windows[ev.Session] = true, true })
	case "window-created", "window-closed", "window-exit":
		l.mark(func(d *dirty) { d.agents, d.inbox, d.windows[ev.Session] = true, true, true })
	case "gap":
		l.screens.redraw("")
		if ev.Reason != "not_retained" {
			l.mark(func(d *dirty) { d.everything = true })
		}
	default:
		if ev.Session != "" {
			l.mark(func(d *dirty) { d.windows[ev.Session] = true })
		}
	}
}

func (l *Live) call(ctx context.Context, verb string, params tuios.Params, out any) error {
	ctx, cancel := context.WithTimeout(ctx, callTimeout)
	defer cancel()
	return l.client.Call(ctx, verb, params, out)
}

// refresh asks the daemon about what changed. It fails only when the daemon cannot be reached.
func (l *Live) refresh(ctx context.Context, d dirty) error {
	f := &l.facts
	if d.everything || d.sessions {
		var out struct {
			Sessions []tuios.Session `json:"sessions"`
		}
		if err := l.call(ctx, "list-sessions", nil, &out); err != nil {
			return err
		}
		f.sessions = out.Sessions
		l.forgetSessions()
	}
	for _, s := range f.sessions {
		if _, known := f.windows[s.Name]; d.everything || d.windows[s.Name] || !known {
			var out struct {
				Windows []tuios.Window `json:"windows"`
			}
			err := l.call(ctx, "list-windows", tuios.Params{"session": s.Name, "foreground": true}, &out)
			if tuios.Code(err) != "" {
				// It closed in between.
				l.mark(func(d *dirty) { d.sessions = true })
				continue
			}
			if err != nil {
				return err
			}
			l.forgetSizes(f.windows[s.Name], out.Windows)
			f.windows[s.Name] = out.Windows
		}
		if _, known := f.info[s.Name]; d.everything || d.info[s.Name] || !known {
			var out tuios.SessionInfo
			err := l.call(ctx, "session-info", tuios.Params{"session": s.Name}, &out)
			if err != nil && tuios.Code(err) == "" {
				return err
			}
			f.info[s.Name] = out
		}
	}
	maps.Copy(f.sizes, d.sizes)
	if d.everything || d.agents {
		var out struct {
			Agents []tuios.Agent `json:"agents"`
		}
		if err := l.call(ctx, "list-agents", tuios.Params{"all_sessions": true}, &out); err != nil {
			return err
		}
		f.agents = make(map[string]tuios.Agent, len(out.Agents))
		for _, a := range out.Agents {
			f.agents[a.WindowID] = a
		}
		l.pulse.beat()
	}
	l.publish(time.Now())
	if err := l.refreshMail(ctx, d); err != nil {
		return err
	}
	return l.refreshPrompts(ctx, d)
}

func (l *Live) forgetSessions() {
	live := map[string]bool{}
	for _, s := range l.facts.sessions {
		live[s.Name] = true
	}
	gone := func(name string) bool { return !live[name] }
	maps.DeleteFunc(l.facts.windows, func(name string, _ []tuios.Window) bool { return gone(name) })
	maps.DeleteFunc(l.facts.info, func(name string, _ tuios.SessionInfo) bool { return gone(name) })
	maps.DeleteFunc(l.cursors, func(name string, _ uint64) bool { return gone(name) })
}

// forgetSizes drops the exact sizes of windows that were resized or closed since.
func (l *Live) forgetSizes(old, now []tuios.Window) {
	for _, was := range old {
		i := slices.IndexFunc(now, func(w tuios.Window) bool { return w.ID == was.ID })
		if i < 0 || now[i].Width != was.Width || now[i].Height != was.Height {
			delete(l.facts.sizes, was.ID)
			l.screens.redraw(was.ID)
		}
	}
}

// publish tells the game what is different from what it was told, and returns when it has to be called again.
func (l *Live) publish(now time.Time) time.Duration {
	sessions, expires := build(&l.facts, l.cast, now)
	wait := time.Hour
	if !expires.IsZero() {
		wait = max(expires.Sub(now), minRefresh)
	}
	l.out.Lock()
	defer l.out.Unlock()
	if sameStructure(l.sent, sessions) {
		for i := range sessions {
			for j := range sessions[i].Windows {
				l.tellWindowLocked(l.sent[i].Windows[j], sessions[i].Windows[j])
			}
		}
		l.sent = sessions
		return wait
	}
	if early := worldEvery - now.Sub(l.lastWorld); early > 0 {
		return min(wait, early)
	}
	l.sent, l.lastWorld = sessions, now
	l.rev++
	l.emitLocked(l.worldLocked())
	return wait
}

func (l *Live) tellWindowLocked(old, now Window) {
	if reflect.DeepEqual(old, now) {
		return
	}
	a, b := old, now
	a.Agent, b.Agent = nil, nil
	sameWindow := reflect.DeepEqual(a, b)
	if !reflect.DeepEqual(old.Agent, now.Agent) && (sameWindow || now.Agent == nil) {
		l.emitLocked(AgentChange{Type: "agent", Window: now.ID, Session: now.Session, Agent: now.Agent})
	}
	if !sameWindow {
		l.emitLocked(WindowChange{Type: "window", Window: now})
	}
}

// sameStructure reports whether two worlds have the same sessions with the same windows in the same order.
func sameStructure(a, b []Session) bool {
	return slices.EqualFunc(a, b, func(x, y Session) bool {
		if !slices.EqualFunc(x.Windows, y.Windows, func(v, w Window) bool { return v.ID == w.ID }) {
			return false
		}
		x.Windows, y.Windows = nil, nil
		return reflect.DeepEqual(x, y)
	})
}

// pulse wakes everyone who waits for an agent to get on.
type pulse struct {
	mu sync.Mutex
	ch chan struct{}
}

func (p *pulse) beat() {
	p.mu.Lock()
	defer p.mu.Unlock()
	close(p.ch)
	p.ch = make(chan struct{})
}

func (p *pulse) next() <-chan struct{} {
	p.mu.Lock()
	defer p.mu.Unlock()
	return p.ch
}

// AsFault turns the error of a request into what the game is told.
func AsFault(err error) *Fault {
	var f *Fault
	if errors.As(err, &f) {
		return f
	}
	var e *tuios.Error
	if errors.As(err, &e) {
		return &Fault{Code: e.Code, Message: cmp.Or(line(e.Message, maxMessage), e.Code)}
	}
	switch {
	case errors.Is(err, tuios.ErrNoDaemon):
		return &Fault{Code: "no_daemon", Message: "The TUIOS daemon is not running."}
	case errors.Is(err, context.DeadlineExceeded):
		return &Fault{Code: "timeout", Message: "TUIOS did not answer in time."}
	case errors.Is(err, context.Canceled):
		return &Fault{Code: "cancelled", Message: "The request was cancelled."}
	}
	return &Fault{Code: "internal", Message: "The request failed: " + line(err.Error(), maxMessage)}
}
