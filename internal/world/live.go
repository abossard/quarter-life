package world

import (
	"cmp"
	"context"
	"errors"
	"fmt"
	"maps"
	"reflect"
	"slices"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"quarterlife/internal/manager"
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
	// askAnyway is how often to ask again for the windows of a session that the daemon refused to list.
	askAnyway = 5 * time.Second
)

// Live follows a TUIOS daemon and tells the game about it.
type Live struct {
	client *tuios.Client
	link   *tuios.Link

	mu    sync.Mutex // guards what follows
	dirty dirty
	// stirred are sessions where something may have started or ended, with how many more times to look. Only for a daemon
	// that does not say so itself.
	stirred map[string]int
	wake    chan struct{}

	drawn   atomic.Bool // a pane drew something since the agents were asked about
	pulse   pulse
	screens *screens
	errands *errands
	ages    *ages
	typing  chan keystrokes
	post    post
	keeper  Keeper
	report  func(string) // tells the person who started the bridge

	// Only the goroutine of Run uses these.
	facts     facts
	cast      *cast
	letters   map[string]letterbox         // by session id, also of those that are gone: they may come back
	mailKnown bool                         // the mail that was there at first is known
	mailFrom  int64                        // what was sent before that is old
	items     map[string][]tuios.Attention // open Inbox items, by window id as in the game
	peeked    map[string]time.Time
	ownPane   string          // the manager's
	unread    map[string]bool // sessions, by name, whose windows the daemon refused to list

	out       sync.Mutex // guards what follows, and the order of what the game hears
	sink      func(Message)
	status    Tuios
	rev       int
	sent      []Session
	own       *Agent // the hired manager
	lastWorld time.Time
	prompts   map[string]*openPrompt // by window id as in the game
	refusals  map[string]bool        // the verbs and codes that were reported
	trouble   string                 // what is wrong with the world that the game sees
}

// dirty is what has to be asked again.
type dirty struct {
	everything bool
	baseline   bool // the daemon may be a new one
	sessions   bool
	agents     bool
	inbox      bool
	info       map[string]bool // session names
	windows    map[string]bool // session names
	mail       map[string]bool // session names
	prompts    map[string]bool // window ids as in the game; true sends the prompt even when it did not change
	sizes      map[string][2]int
	commands   []finished
	recording  map[string]bool // window ids, when all of them were asked for
}

// finished is a command that ended in a shell.
type finished struct {
	window string
	Command
	ms int64
}

func newDirty() dirty {
	return dirty{info: map[string]bool{}, windows: map[string]bool{}, mail: map[string]bool{},
		prompts: map[string]bool{}, sizes: map[string][2]int{}}
}

// New returns a Live for the daemon at socket. Run starts it. past is nil for everything but a demo.
func New(socket string, roster Roster, past Past) *Live {
	l := &Live{
		client: tuios.New(socket), link: tuios.NewLink(socket), dirty: newDirty(), stirred: map[string]int{}, wake: make(chan struct{}, 1),
		report: func(string) {}, unread: map[string]bool{}, refusals: map[string]bool{},
		typing: make(chan keystrokes, 256), keeper: nobody{}, letters: map[string]letterbox{},
		items: map[string][]tuios.Attention{}, peeked: map[string]time.Time{}, prompts: map[string]*openPrompt{},
		sent:  []Session{},
		facts: facts{info: map[string]tuios.SessionInfo{}, windows: map[string][]tuios.Window{}, sizes: map[string][2]int{}, commands: map[string]Command{}, recording: map[string]bool{}},
		ages:  newAges(past),
		post:  post{wake: make(chan struct{}, 1)},
	}
	l.pulse.ch = make(chan struct{})
	l.screens, l.errands, l.cast = newScreens(l), newErrands(l), newCast(roster, l.keeper)
	return l
}

// Run follows the daemon until ctx ends. The manager has to be closed before that, because they leave through the daemon.
func (l *Live) Run(ctx context.Context) {
	defer l.client.Close()
	var wg sync.WaitGroup
	defer wg.Wait()
	wg.Go(func() { l.link.Run(ctx, l) })
	wg.Go(func() { l.screens.run(ctx) })
	wg.Go(func() { l.typeKeys(ctx) })
	wg.Go(func() { l.errands.run(ctx) })
	wg.Go(func() { l.deliver(ctx) })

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
			l.lookAround()
			continue
		case <-l.wake:
		case <-again.C:
		}
		if !sleep(ctx, settle) {
			return
		}
		var d dirty
		if l.connected() {
			d = l.take()
			if err := l.refresh(ctx, d); err != nil && ctx.Err() == nil {
				// Most likely the daemon went away. What was not asked has to be asked again.
				time.AfterFunc(time.Second, func() {
					l.mark(func(n *dirty) { n.everything, n.baseline = true, n.baseline || d.baseline })
				})
				continue
			}
		}
		again.Reset(l.publish(time.Now()))
		l.ring(d.commands)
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

// stir notes that programs may have changed in a session. TUIOS says so with an event. An older one does not, and
// notices it only up to a second later, so that one is asked again twice.
func (l *Live) stir(session string) {
	if session == "" || l.link.Hears("window-foreground") {
		return
	}
	l.mu.Lock()
	defer l.mu.Unlock()
	l.stirred[session] = 2
}

func (l *Live) lookAround() {
	l.mu.Lock()
	names := slices.Collect(maps.Keys(l.stirred))
	for _, name := range names {
		if l.stirred[name]--; l.stirred[name] <= 0 {
			delete(l.stirred, name)
		}
	}
	l.mu.Unlock()
	if len(names) > 0 {
		l.mark(func(d *dirty) {
			for _, name := range names {
				d.windows[name] = true
			}
		})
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
	now := []Message{l.worldLocked(), l.keeper.Status()}
	for _, id := range slices.Sorted(maps.Keys(l.prompts)) {
		now = append(now, l.prompts[id].msg)
	}
	if !l.status.Connected {
		now = append(now, NewNotice("warn", "There is no TUIOS daemon to show. Waiting for one."))
	} else if l.trouble != "" {
		now = append(now, NewNotice("warn", l.trouble))
	}
	first(l.status, now)
	l.sink = sink
	l.errands.round()
}

// Leave takes the sink away and forgets which panes were watched.
func (l *Live) Leave() {
	l.out.Lock()
	l.sink = nil
	l.out.Unlock()
	l.screens.watch(nil)
}

// watched says whether a game is there.
func (l *Live) watched() bool {
	l.out.Lock()
	defer l.out.Unlock()
	return l.sink != nil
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

// Up is called by the link.
func (l *Live) Up(hello tuios.Hello, human, fresh bool) {
	l.client.Forget() // It may be another version.
	l.out.Lock()
	was := l.status
	l.status = Tuios{Connected: true, Version: line(hello.DaemonVersion, maxName), Human: human}
	if was.Version != l.status.Version {
		clear(l.refusals)
	}
	switch {
	case !was.Connected && was.Version != "":
		l.tellStatusLocked("info", "The TUIOS daemon is back.")
	case !was.Connected:
		l.tellStatusLocked("info", "Connected to TUIOS "+l.status.Version+".")
	}
	l.out.Unlock()
	l.mark(func(d *dirty) { d.everything, d.baseline = true, d.baseline || fresh })
	l.screens.redraw("")
	l.errands.anew()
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
	id := l.gameID(ev.Window)
	switch ev.Type {
	case "output":
		l.screens.touch(id)
		l.drawn.Store(true)
		l.stir(ev.Session)
		if l.asking(id) {
			l.mark(func(d *dirty) { d.prompts[id] = d.prompts[id] })
		}
	case "transcript":
		l.pulse.beat()
	case "agent-activity", "agent-seen", "agent-meta":
		l.mark(func(d *dirty) { d.agents = true })
		l.errands.sometime(errand{verb: askPorts}, 5*time.Second) // Agents start servers too.
	case "agent-state":
		l.mark(func(d *dirty) {
			d.agents, d.inbox = true, true
			d.windows[ev.Session] = true
			d.prompts[id] = d.prompts[id]
		})
		if ev.State != "working" {
			// A turn is over, and TUIOS takes a checkpoint of what it changed.
			l.mark(func(d *dirty) { d.sessions = true })
			l.errands.soon(errand{verb: askWorktrees}, time.Second)
			for _, in := range []time.Duration{time.Second, 5 * time.Second} { // In a big tree it takes a moment.
				l.errands.soon(errand{askCheckpoints, ev.Session, ev.Window}, in)
			}
		}
	case "agent-message":
		l.mark(func(d *dirty) { d.agents, d.mail[ev.Session] = true, true })
	case "attention":
		l.mark(func(d *dirty) { d.agents, d.inbox = true, true })
	case "hold-changed":
		l.mark(func(d *dirty) { d.agents = true }) // The holds come with the agents.
	case "task-claimed", "task-finished", "task-changed":
		l.errands.soon(errand{verb: askTasks}, 0)
	case "session-created", "session-closed", "session-labelled", "client-session-changed", "worktree-removed":
		l.mark(func(d *dirty) { d.sessions, d.agents = true, true })
		l.errands.soon(errand{verb: askWorktrees}, time.Second)
		l.errands.soon(errand{verb: askTasks}, 0)
	case "workspace-renamed":
		l.mark(func(d *dirty) { d.info[ev.Session] = true })
	case "layout-changed", "window-moved":
		l.screens.redraw(id)
		l.mark(func(d *dirty) { d.sessions, d.windows[ev.Session] = true, true })
	case "window-created", "window-closed", "window-exit":
		l.mark(func(d *dirty) { d.agents, d.inbox, d.windows[ev.Session] = true, true, true })
		l.errands.soon(errand{verb: askPorts}, time.Second)
	case "command-finished":
		done := finished{window: ev.Window, ms: ev.DurationMS, Command: Command{Line: line(ev.Cmdline, maxCmdline), Exit: ev.ExitCode, Ended: time.Now().UnixMilli()}}
		l.mark(func(d *dirty) {
			d.windows[ev.Session], d.sessions = true, true // It may have gone to another branch.
			d.commands = append(d.commands, done)
		})
		l.stir(ev.Session)
		l.errands.soon(errand{verb: askPorts}, 500*time.Millisecond)
		l.errands.soon(errand{verb: askWorktrees}, time.Second)
	case "command-started", "window-foreground":
		l.mark(func(d *dirty) { d.windows[ev.Session] = true })
		l.stir(ev.Session)
		// A server takes a moment before it listens, and a slow one some more.
		l.errands.soon(errand{verb: askPorts}, 1500*time.Millisecond)
		l.errands.soon(errand{verb: askPorts}, 6*time.Second)
	case "gap":
		l.screens.redraw("")
		if ev.Reason != "not_retained" {
			l.mark(func(d *dirty) { d.everything = true })
			l.errands.round()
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

// callSlow is for what can take git or a big file a while.
func (l *Live) callSlow(ctx context.Context, verb string, params tuios.Params, out any) error {
	ctx, cancel := context.WithTimeout(ctx, 2*time.Minute)
	defer cancel()
	return l.client.Call(ctx, verb, params, out)
}

// Report sets who hears, in words, that something of the keep may be missing. Call it before Run. f may be called from
// several goroutines.
func (l *Live) Report(f func(string)) { l.report = f }

// ordinary refusals say that something closed in between, or that there is nothing to know.
var ordinary = []string{"session_not_found", "window_not_found", "not_repo", "no_transcript", "unsupported_harness"}

// refused reports a refusal that no request of the game led to, once for each verb and code. Without it a part of the
// keep would stay empty, and nobody would know why.
func (l *Live) refused(verb string, err error) {
	var e *tuios.Error
	if !errors.As(err, &e) || slices.Contains(ordinary, e.Code) {
		return
	}
	l.out.Lock()
	known := l.refusals[verb+" "+e.Code]
	l.refusals[verb+" "+e.Code] = true
	l.out.Unlock()
	if !known {
		l.report(fmt.Sprintf("TUIOS refused %s, so something of the keep may be missing: %s (%s)", verb, line(e.Message, maxMessage), line(e.Code, maxName)))
	}
}

// admit tells the game which rooms it cannot trust, when that changed.
func (l *Live) admit() {
	var rooms []string
	for _, s := range l.facts.sessions {
		if l.unread[s.Name] && !l.keeper.OwnSession(s.Name, l.facts.windowsOf(s.Name)) {
			rooms = append(rooms, line(cmp.Or(s.DisplayName, s.Name), maxName))
		}
	}
	text := ""
	if len(rooms) > 0 {
		text = "TUIOS does not say who is in " + strings.Join(rooms, ", ") + ". What you see there may be wrong."
	}
	l.out.Lock()
	defer l.out.Unlock()
	if text != l.trouble && text != "" {
		l.emitLocked(NewNotice("warn", text))
	}
	l.trouble = text
}

// refresh asks the daemon about what changed. It fails when the daemon cannot be reached, or does not say who is there.
func (l *Live) refresh(ctx context.Context, d dirty) error {
	f := &l.facts
	if d.everything || d.sessions {
		var out struct {
			Sessions []tuios.Session `json:"sessions"`
		}
		if err := l.call(ctx, "list-sessions", nil, &out); err != nil {
			l.refused("list-sessions", err)
			return err
		}
		was := map[string]string{}
		for _, s := range f.sessions {
			was[s.Name] = s.ID
		}
		f.sessions = out.Sessions
		l.forgetSessions()
		for _, s := range f.sessions {
			if was[s.Name] != s.ID {
				// What is known under this name is of another session, and an event may have given this one its old name.
				delete(f.windows, s.Name)
				delete(f.info, s.Name)
				d.mail[s.Name] = true
			}
		}
	}
	if d.recording != nil {
		f.recording = d.recording
	}
	for _, s := range f.sessions {
		if _, known := f.windows[s.Name]; d.everything || d.windows[s.Name] || !known {
			var out struct {
				Windows []tuios.Window `json:"windows"`
			}
			err := l.call(ctx, "list-windows", tuios.Params{"session": s.Name, "foreground": tuios.Optional(true)}, &out)
			switch tuios.Code(err) {
			case "":
			case "session_not_found":
				// It closed in between.
				l.mark(func(d *dirty) { d.sessions = true })
				continue
			default:
				l.refused("list-windows", err)
				l.unread[s.Name] = true
				time.AfterFunc(askAnyway, func() { l.mark(func(d *dirty) { d.windows[s.Name] = true }) })
				continue
			}
			if err != nil {
				return err
			}
			delete(l.unread, s.Name)
			l.forgetSizes(f.windows[s.Name], out.Windows)
			for _, w := range out.Windows {
				f.recording[w.ID] = w.Recording
			}
			f.windows[s.Name] = out.Windows
		}
		if _, known := f.info[s.Name]; d.everything || d.info[s.Name] || !known {
			var out tuios.SessionInfo
			err := l.call(ctx, "session-info", tuios.Params{"session": s.Name}, &out)
			if err != nil && tuios.Code(err) == "" {
				return err
			}
			l.refused("session-info", err)
			f.info[s.Name] = out
		}
	}
	l.admit()
	maps.Copy(f.sizes, d.sizes)
	if err := l.refreshCommands(ctx, d); err != nil {
		return err
	}
	if d.everything || d.agents {
		var out struct {
			Agents []tuios.Agent `json:"agents"`
			Holds  []tuios.Hold  `json:"holds"`
		}
		if err := l.call(ctx, "list-agents", tuios.Params{"all_sessions": true}, &out); err != nil {
			l.refused("list-agents", err)
			return err
		}
		f.agents = make(map[string]tuios.Agent, len(out.Agents))
		for _, a := range out.Agents {
			f.agents[a.WindowID] = a
		}
		f.holds = out.Holds
		for _, a := range l.ages.see(f.agents, func() map[string]int64 { return l.turnedUp(ctx) }, time.Now().UnixMilli()) {
			l.errands.soon(errand{askTranscript, a.Session, a.WindowID}, 0)
		}
		if d.everything {
			for _, a := range out.Agents {
				l.errands.soon(errand{askCheckpoints, a.Session, a.WindowID}, 0)
			}
		}
		l.pulse.beat()
	}
	l.publish(time.Now())
	if err := l.refreshMail(ctx, d); err != nil {
		return err
	}
	return l.refreshPrompts(ctx, d)
}

// refreshCommands notes how the last command in each shell ended. After the start that comes with an event.
func (l *Live) refreshCommands(ctx context.Context, d dirty) error {
	if d.everything {
		var out struct {
			Commands []tuios.Command `json:"commands"`
		}
		err := l.call(ctx, "command-history", nil, &out)
		if err != nil && tuios.Code(err) == "" {
			return err
		}
		l.refused("command-history", err)
		for _, c := range slices.Backward(out.Commands) { // The newest comes first.
			l.facts.commands[c.Window] = Command{Line: line(c.Cmdline, maxCmdline), Exit: c.Exit, Ended: c.At + c.DurationMS}
		}
	}
	for _, c := range d.commands {
		l.facts.commands[c.window] = c.Command
	}
	lives := map[string]bool{}
	for _, all := range l.facts.windows {
		for _, w := range all {
			lives[w.ID] = true
		}
	}
	maps.DeleteFunc(l.facts.commands, func(id string, _ Command) bool { return !lives[id] })
	maps.DeleteFunc(l.facts.recording, func(id string, _ bool) bool { return !lives[id] })
	l.errands.forget(lives)
	return nil
}

// ring tells the game about commands that just finished.
func (l *Live) ring(commands []finished) {
	for _, c := range commands {
		if _, err := l.place(c.window); err == nil {
			l.emit(CommandDone{Type: "command", Window: c.window, Line: c.Line, Exit: c.Exit, MS: c.ms, At: c.Ended})
		}
	}
}

func (l *Live) forgetSessions() {
	live := map[string]bool{}
	for _, s := range l.facts.sessions {
		live[s.Name] = true
	}
	gone := func(name string) bool { return !live[name] }
	maps.DeleteFunc(l.facts.windows, func(name string, _ []tuios.Window) bool { return gone(name) })
	maps.DeleteFunc(l.facts.info, func(name string, _ tuios.SessionInfo) bool { return gone(name) })
	maps.DeleteFunc(l.unread, func(name string, _ bool) bool { return gone(name) })
}

// forgetSizes drops the exact sizes of windows that were resized or closed since.
func (l *Live) forgetSizes(old, now []tuios.Window) {
	for _, was := range old {
		i := slices.IndexFunc(now, func(w tuios.Window) bool { return w.ID == was.ID })
		if i < 0 || now[i].Width != was.Width || now[i].Height != was.Height {
			delete(l.facts.sizes, was.ID)
			l.screens.redraw(l.gameID(was.ID))
		}
	}
}

// publish tells the game and the manager what is different from what they were told, and returns when it has to be called again.
func (l *Live) publish(now time.Time) time.Duration {
	l.facts.found = l.errands.known()
	b := builder{facts: &l.facts, cast: l.cast, keeper: l.keeper, ages: l.ages, now: now}
	sessions, own := b.build()
	wait := time.Hour
	if !b.next.IsZero() {
		wait = max(b.next.Sub(now), minRefresh)
	}
	_, pane, _ := l.keeper.Pane()
	news, early := l.compare(sessions, own, now)
	if pane != l.ownPane {
		l.ownPane = pane
		l.screens.redraw(manager.Window)
	}
	for _, m := range news {
		l.keeper.Observe(m) // Without a lock, because they may answer at once.
	}
	if early > 0 {
		return min(wait, early)
	}
	return wait
}

// compare sends what is different and returns it. early is how long the next world has to wait.
func (l *Live) compare(sessions []Session, own *Agent, now time.Time) (news []Message, early time.Duration) {
	l.out.Lock()
	defer l.out.Unlock()
	l.own = own
	if sameStructure(l.sent, sessions) {
		for i := range sessions {
			for j := range sessions[i].Windows {
				news = append(news, changes(l.sent[i].Windows[j], sessions[i].Windows[j])...)
			}
		}
		l.sent = sessions
	} else {
		if early = worldEvery - now.Sub(l.lastWorld); early > 0 {
			return nil, early
		}
		l.sent, l.lastWorld = sessions, now
		l.rev++
		news = []Message{l.worldLocked()}
	}
	for _, m := range news {
		l.emitLocked(m)
	}
	return news, 0
}

func changes(old, now Window) (news []Message) {
	if reflect.DeepEqual(old, now) {
		return nil
	}
	a, b := old, now
	a.Agent, b.Agent = nil, nil
	sameWindow := reflect.DeepEqual(a, b)
	if !reflect.DeepEqual(old.Agent, now.Agent) && (sameWindow || now.Agent == nil) {
		news = append(news, AgentChange{Type: "agent", Window: now.ID, Session: now.Session, Agent: now.Agent})
	}
	if !sameWindow {
		news = append(news, WindowChange{Type: "window", Window: now})
	}
	return news
}

// sameStructure reports whether two worlds have the same sessions with the same windows in the same order. A new look
// comes with a message of its own.
func sameStructure(a, b []Session) bool {
	return slices.EqualFunc(a, b, func(x, y Session) bool {
		if !slices.EqualFunc(x.Windows, y.Windows, func(v, w Window) bool { return v.ID == w.ID }) {
			return false
		}
		x.Windows, y.Windows, x.Look, y.Look = nil, nil, nil, nil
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
	var refused *manager.Refusal
	if errors.As(err, &refused) {
		return &Fault{Code: refused.Code, Message: line(refused.Error(), maxMessage)}
	}
	switch {
	case errors.Is(err, manager.ErrOff):
		return &Fault{Code: "manager_off", Message: "The manager is off."}
	case errors.Is(err, tuios.ErrNoDaemon):
		return &Fault{Code: "no_daemon", Message: "The TUIOS daemon is not running."}
	case errors.Is(err, context.DeadlineExceeded):
		return &Fault{Code: "timeout", Message: "TUIOS did not answer in time."}
	case errors.Is(err, context.Canceled):
		return &Fault{Code: "cancelled", Message: "The request was cancelled."}
	}
	return &Fault{Code: "internal", Message: "The request failed: " + line(err.Error(), maxMessage)}
}
