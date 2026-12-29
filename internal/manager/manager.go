// Package manager is the keep's manager: names, looks, the built-in manager, and the hired agent. See docs/MANAGER.md.
//
// One Manager belongs to one TUIOS daemon. The bridge opens it, passes on what the game asks (Handle) and shows it
// what the game hears (Observe). The hired agent acts through the same verbs, by `quarterlife ctl` and `quarterlife mcp`.
package manager

import (
	"bytes"
	"cmp"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"maps"
	"os"
	"path/filepath"
	"slices"
	"strconv"
	"sync"
	"time"
)

// ErrOff is returned when the manager is switched off.
var ErrOff = errors.New("the manager is off")

// Session is what the TUIOS session of the manager is called when nobody else has that name, and Window the name of
// their window. OwnSession and OwnWindow say what is really theirs.
const (
	Session = "quarterlife"
	Window  = "manager"
)

// Daemon is the part of TUIOS that the manager needs. The bridge gives it.
type Daemon interface {
	// Call runs one verb as the person's own client. The error of a refusal has the daemon's code: by a method
	// ErrorCode() string, or at the end of its text, as in "no such window (window_not_found)".
	Call(ctx context.Context, verb string, params any, result any) error
	// World is the last `world` message. What OwnSession and OwnWindow name may be in it or not.
	World() json.RawMessage
	// QueuePrompt types text into a pane as the person.
	QueuePrompt(ctx context.Context, session, window, text string) error
	// Answer is what the agent in a pane answered to the prompt that has mark in it. ok is false until it finished.
	Answer(ctx context.Context, session, window, mark string) (answer string, ok bool)
	// OnScreen is what the screen of an agent at rest shows as its answer to prompt, or "" when that is not clear.
	OnScreen(ctx context.Context, session, window, prompt string) string
	// TakeBack drops the prompts with mark in them that were not typed yet.
	TakeBack(ctx context.Context, session, window, mark string)
}

// Options says how to open a Manager.
type Options struct {
	// ConfigDir holds config.json, StateDir holds keep.json, the change log and the manager's folder. They are the
	// folders of Quarter-Life itself. Empty means the ones of the XDG base directories.
	ConfigDir, StateDir string
	// RuntimeDir holds the socket for `ctl` and `mcp`. Empty means $XDG_RUNTIME_DIR/quarterlife, or a private folder in the temporary one.
	RuntimeDir string
	// DaemonKey tells daemons apart in the saved state, such as the path of the daemon's socket. Empty means "default".
	DaemonKey string
	Daemon    Daemon
	// Emit sends one bridge message (`manager`, `manager_says`, `look`, `guide_to`, `notice`) to the game. It must not block.
	// It is called from other goroutines too, and may be called before Open returns.
	Emit func(message any)
	// Renamed tells the bridge that names changed, so that it sends the agents again.
	Renamed func(windows []string)
	// Executable is the quarterlife program, for `ctl` and `mcp`.
	Executable string
	// NoHire says why this bridge must not hire an agent, whatever the config says, such as because it runs in a pane itself.
	NoHire string
}

// Name is what a person is called in the keep.
type Name struct {
	Display  string `json:"display_name"`
	Title    string `json:"title"`
	Pronouns string `json:"pronouns"`
	Locked   bool   `json:"locked"`
}

// Person is what naming may know about somebody. It has no looks on purpose.
type Person struct {
	Window, Session, SessionName, Real, Harness, Task, Pronouns string
}

// Manager is safe for concurrent use. It never calls the bridge back while it holds its lock, so the bridge may
// call any method from Emit, Renamed and World.
type Manager struct {
	o     Options
	pace  pace
	state stateFile

	ctx  context.Context
	stop context.CancelFunc
	wg   sync.WaitGroup

	mu       sync.Mutex
	cfg      configFile
	st       *daemonState
	rooms    []*keepRoom
	seen     bool                 // a world was observed
	present  map[string]time.Time // when each window with an agent was last seen
	roomOf   map[string]string    // the session of each of them, before a world shows it
	here     place
	dirty    bool // the state has to be saved
	last     change
	mine     map[string]bool // every window that the hired agent had since Open
	names    []string        // whose names changed and were not passed on yet
	journal  journal
	outbox   []func()
	flushing bool
	status   []byte // the last `manager` message, as it was sent
	choices  []Choice
	saveErr  string
	// guest says that another bridge looks after this daemon. The saved state and the hired agent are theirs.
	guest bool
	// visitor says that no agent is hired or sent home here: a guest is one, and so is a bridge that must not hire.
	visitor bool
	unlock  func()
	saving  sync.Mutex

	talk  talk
	staff staff
	door  *door
	wake  chan struct{}
}

// change is what changed last, for "undo that": a room by its session id, or a person.
type change struct {
	room, window string
	at           time.Time
}

// pace holds every wait, so that tests can hurry.
type pace struct {
	look, lookBusy, save, oneMoment, stillOnIt, giveUp, forget time.Duration
	quiet, nameEvery, afterTalk, firstRetry, lastRetry         time.Duration
	deathWindow                                                time.Duration
	maxDeaths                                                  int
	nag                                                        time.Duration
}

var normalPace = pace{
	look: 4 * time.Second, lookBusy: 800 * time.Millisecond, save: 250 * time.Millisecond,
	oneMoment: 5 * time.Second, stillOnIt: 50 * time.Second, giveUp: 4 * time.Minute, forget: 15 * time.Minute,
	quiet: 8 * time.Second, nameEvery: time.Minute, afterTalk: 25 * time.Second,
	firstRetry: 2 * time.Second, lastRetry: time.Minute, deathWindow: 10 * time.Minute, maxDeaths: 5,
	nag: 3 * time.Minute,
}

// Open reads the config and the saved state. The hired agent starts in the background.
// A broken config is no error: the game gets a notice, and the built-in manager works.
func Open(ctx context.Context, o Options) (*Manager, error) { return open(ctx, o, normalPace, true) }

func open(ctx context.Context, o Options, p pace, doors bool) (*Manager, error) {
	if err := o.fill(); err != nil {
		return nil, err
	}
	ctx, stop := context.WithCancel(ctx)
	m := &Manager{o: o, pace: p, ctx: ctx, stop: stop, present: map[string]time.Time{}, roomOf: map[string]string{}, mine: map[string]bool{}, wake: make(chan struct{}, 1),
		state: stateFile{path: filepath.Join(o.StateDir, "keep.json"), daemon: o.DaemonKey},
		cfg:   configFile{path: filepath.Join(o.ConfigDir, "config.json"), cfg: defaultConfig()},
	}
	// Only one bridge may look after the saved names and rooms of a daemon.
	unlock, busy, err := holdState(o.StateDir, o.DaemonKey)
	if err == nil {
		m.unlock = unlock
	}
	m.guest, m.visitor = busy, busy || o.NoHire != ""
	st, note, err := m.state.load()
	if err != nil {
		stop()
		m.letGo()
		return nil, fmt.Errorf("names and rooms: %w", err)
	}
	m.st = st
	m.talk.last = m.now() // Nobody is greeted with news in the first moment.
	if st.Post != nil && st.Post.Window == "" {
		st.Post = nil // The last bridge ended while the agent started.
	}
	if st.Post != nil {
		m.mine[st.Post.Window] = true
	}
	if note != "" {
		m.emit(Notice{Type: "notice", Level: "warn", Text: note})
	}
	m.reload()
	if st.OwnName == "" {
		r := makeName(seedOf("manager", o.DaemonKey), general, m.cfg.cfg.Manager.Pronouns, newCompany())
		st.OwnName = firstOf(r.Display) + " " + ownSurnames[seedOf(o.DaemonKey)%uint64(len(ownSurnames))]
		m.dirty = true
	}
	if m.guest {
		m.staff.noDoor = errTaken.Error()
		m.notice("warn", "Another Quarter-Life looks after this TUIOS already. Names and rooms that change here are not saved.")
	} else if m.visitor {
		m.staff.noDoor = o.NoHire
	} else if doors {
		if m.door, err = openDoor(m, o.RuntimeDir, o.DaemonKey); err != nil {
			// Everything but the hired agent works without it.
			m.staff.noDoor = err.Error()
		}
	}
	m.tell()
	m.wg.Go(m.keepSaving)
	m.wg.Go(m.tend)
	m.flush()
	return m, nil
}

// holdState takes the lock on the saved state of one daemon.
func holdState(dir, daemon string) (unlock func(), busy bool, err error) {
	if err := os.MkdirAll(dir, 0o700); err != nil {
		return nil, false, err
	}
	return lockFile(filepath.Join(dir, "bridge-"+strconv.FormatUint(seedOf(daemon), 36)+".lock"))
}

func (m *Manager) letGo() {
	if m.unlock != nil {
		m.unlock()
		m.unlock = nil
	}
}

func (o *Options) fill() error {
	if o.Emit == nil {
		o.Emit = func(any) {}
	}
	if o.Renamed == nil {
		o.Renamed = func([]string) {}
	}
	if o.DaemonKey == "" {
		o.DaemonKey = "default"
	}
	for _, d := range []struct {
		at       *string
		env, def string
	}{{&o.ConfigDir, "XDG_CONFIG_HOME", ".config"}, {&o.StateDir, "XDG_STATE_HOME", ".local/state"}} {
		if *d.at != "" {
			continue
		}
		base := os.Getenv(d.env)
		if !filepath.IsAbs(base) {
			home, err := os.UserHomeDir()
			if err != nil {
				return err
			}
			base = filepath.Join(home, d.def)
		}
		*d.at = filepath.Join(base, "quarterlife")
	}
	if o.RuntimeDir == "" {
		if base := os.Getenv("XDG_RUNTIME_DIR"); filepath.IsAbs(base) {
			o.RuntimeDir = filepath.Join(base, "quarterlife")
		} else {
			o.RuntimeDir = filepath.Join(os.TempDir(), fmt.Sprintf("quarterlife-%d", os.Getuid()))
		}
	}
	return nil
}

func (m *Manager) now() time.Time { return time.Now() }

// do runs f with the lock, and then what f left for the outside.
func (m *Manager) do(f func()) {
	func() {
		m.mu.Lock()
		defer m.mu.Unlock()
		f()
		m.tell()
	}()
	m.flush()
}

// flush does what waits in the outbox, in order. It returns at once when another call does so already.
func (m *Manager) flush() {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.flushing {
		return
	}
	m.flushing = true
	defer func() { m.flushing = false }()
	for len(m.outbox)+len(m.names) > 0 {
		if windows := m.names; len(windows) > 0 {
			m.names = nil
			m.outbox = append(m.outbox, func() { m.o.Renamed(windows) })
		}
		out := m.outbox
		m.outbox = nil
		func() {
			m.mu.Unlock()
			defer m.mu.Lock()
			for _, f := range out {
				f()
			}
		}()
	}
}

// emit sends a message to the game once the lock is free. m.mu is held, as for all that follow.
func (m *Manager) emit(message any) {
	m.outbox = append(m.outbox, func() { m.o.Emit(message) })
}

// renamed tells the bridge about a name, together with all others that change at the same moment.
func (m *Manager) renamed(window string) {
	if !slices.Contains(m.names, window) {
		m.names = append(m.names, window)
	}
}

const (
	maxLog = 1 << 20
	oldLog = 4 // how many full ones are kept
	// joinFor is how long further changes of the same thing by the hired agent wait for the last one of them.
	joinFor = time.Minute
)

// entry is one line of changes.log.
type entry struct {
	At     string `json:"at"`
	By     string `json:"by"`
	Did    string `json:"did"`
	To     string `json:"to"`
	Detail string `json:"detail"`
	// Times says that the line stands for several changes, of which it has the last.
	Times int `json:"times,omitempty"`
}

// journal holds back what the hired agent does over and over, so that it does not push the rest out of the log.
type journal struct {
	held map[string]*heldEntry
}

type heldEntry struct {
	entry
	since time.Time
}

// log keeps who changed what.
func (m *Manager) log(by, what, target, detail string) {
	now := m.now()
	e := entry{At: now.UTC().Format(time.RFC3339), By: by, Did: what, To: cut(oneLine(target), 80), Detail: cut(oneLine(detail), 2000)}
	if by == byManager {
		key := what + " " + target
		if h := m.journal.held[key]; h != nil && now.Sub(h.since) < joinFor {
			e.Times = h.Times + 1
			h.entry = e
			return
		}
		if m.journal.held == nil {
			m.journal.held = map[string]*heldEntry{}
		}
		m.writeHeld(key)
		m.journal.held[key] = &heldEntry{since: now}
	}
	m.write(e)
}

// settleLog writes what waited long enough, or everything.
func (m *Manager) settleLog(everything bool) {
	m.mu.Lock()
	for key, h := range m.journal.held {
		if everything || m.now().Sub(h.since) >= joinFor {
			m.writeHeld(key)
		}
	}
	m.mu.Unlock()
	m.flush()
}

func (m *Manager) writeHeld(key string) {
	if h := m.journal.held[key]; h != nil && h.Times > 0 {
		m.write(h.entry)
	}
	delete(m.journal.held, key)
}

func (m *Manager) write(e entry) {
	line, err := json.Marshal(e)
	if err != nil {
		return
	}
	m.outbox = append(m.outbox, func() {
		path := filepath.Join(m.o.StateDir, "changes.log")
		if info, err := os.Stat(path); err == nil && info.Size() > maxLog {
			for n := oldLog - 1; n > 0; n-- {
				_ = os.Rename(fmt.Sprintf("%s.%d", path, n), fmt.Sprintf("%s.%d", path, n+1))
			}
			_ = os.Rename(path, path+".1")
		}
		if os.MkdirAll(m.o.StateDir, 0o700) != nil {
			return
		}
		f, err := os.OpenFile(path, os.O_APPEND|os.O_CREATE|os.O_WRONLY|openNow, 0o600)
		if err != nil {
			return
		}
		_, _ = f.Write(append(line, '\n'))
		_ = f.Close()
	})
}

func (m *Manager) notice(level, text string) {
	m.emit(Notice{Type: "notice", Level: level, Text: text})
}

// tell sends the `manager` message when it changed.
func (m *Manager) tell() {
	s := m.current()
	raw, err := json.Marshal(s)
	if err != nil || bytes.Equal(raw, m.status) {
		return
	}
	m.status = raw
	m.emit(s)
}

func (m *Manager) current() Status {
	c := m.cfg.cfg.Manager
	s := Status{Type: "manager", Mode: c.Mode, Window: Window, Name: m.ownName(), Pronouns: c.Pronouns, Avatar: c.Avatar, Voice: c.Voice, State: "idle", Choices: m.choices}
	s.Settings = PageSettings{Model: c.Model, Effort: c.Effort, Personality: c.Personality, Language: c.Language, SpeaksUp: c.SpeaksUp, Instructions: c.Instructions, MayRestyle: m.cfg.cfg.Rooms.ManagerMayRestyle}
	if c.Mode == ModeAgent {
		s.Harness = c.runs()
		s.State, s.Detail = m.staff.shown()
	}
	return s
}

func (m *Manager) ownName() string {
	if n := m.cfg.cfg.Manager.Name; n != "" {
		return n
	}
	return m.st.OwnName
}

// Status is the current `manager` message, for a game that just connected.
func (m *Manager) Status() Status {
	m.mu.Lock()
	defer m.mu.Unlock()
	return m.current()
}

// Config is the config as it is now.
func (m *Manager) Config() Config {
	m.mu.Lock()
	defer m.mu.Unlock()
	c := m.cfg.cfg
	c.Manager.Command = slices.Clone(c.Manager.Command)
	return c
}

// Pane is where the hired agent sits, for `watch`, `peek`, `respond`, `term` and `interrupt` with window "manager".
// ok is false while nobody is hired.
func (m *Manager) Pane() (session, window string, ok bool) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.st.Post == nil || m.st.Post.Window == "" {
		return "", "", false
	}
	return m.st.Post.Session, m.st.Post.Window, true
}

// OwnWindow says whether a window is, or was, the desk of the hired agent. The world leaves it out.
func (m *Manager) OwnWindow(id string) bool {
	m.mu.Lock()
	defer m.mu.Unlock()
	return m.mine[id]
}

// OwnSession says whether a session with these windows holds nothing but the manager, so that the world leaves it out.
// The name alone says nothing: anybody may call a session "quarterlife", and that one is a room like any other.
func (m *Manager) OwnSession(name string, windows []string) bool {
	m.mu.Lock()
	defer m.mu.Unlock()
	return m.ownSession(name, windows)
}

func (m *Manager) ownSession(name string, windows []string) bool {
	if name != "" && name == m.staff.hiringInto {
		return true
	}
	if len(windows) == 0 {
		return m.st.Home != nil && m.st.Home.Name == name
	}
	return !slices.ContainsFunc(windows, func(id string) bool { return !m.mine[id] })
}

// NameOf gives the name of a person; a stable built-in one until the manager chose.
func (m *Manager) NameOf(p Person) Name {
	if p.Window == Window {
		s := m.Status()
		return Name{Display: s.Name, Title: "Manager", Pronouns: s.Pronouns}
	}
	var n Name
	m.do(func() { n = m.nameOf(p).Name })
	return n
}

func (m *Manager) nameOf(p Person) *person {
	if q := m.st.People[p.Window]; q != nil {
		m.present[p.Window] = m.now()
		if q.Job == general && q.By == byBuiltin {
			// Somebody who came with nothing to do gets a title that fits, once, when their work shows.
			if j := jobOf(p); j != general {
				c := m.companyOf(p)
				q.Job, q.Title = j, makeName(seedOf(p.Window), j, q.Pronouns, c).Title
				m.dirty = true
				m.renamed(p.Window)
			}
		}
		return q
	}
	j := jobOf(p)
	wish, err := cleanPronouns(p.Pronouns)
	if err != nil {
		wish = ""
	}
	q := &person{Name: makeName(seedOf(p.Window), j, wish, m.companyOf(p)), By: byBuiltin, Job: j, Seen: m.now().UnixMilli()}
	if p.Window == "" {
		return q
	}
	m.st.People[p.Window] = q
	m.present[p.Window] = m.now()
	m.staff.arrived = m.now()
	m.dirty = true
	return q
}

func (m *Manager) companyOf(p Person) *company {
	c := newCompany()
	rooms := map[string]string{}
	for _, r := range m.rooms {
		for _, w := range r.Windows {
			rooms[w.ID] = r.ID
		}
	}
	for id, q := range m.st.People {
		if id == p.Window {
			continue
		}
		if _, ok := m.present[id]; ok {
			room, known := rooms[id]
			if !known {
				room = m.roomOf[id]
			}
			c.add(q.Name, room != "" && room == p.Session)
		} else {
			c.reserve(q.Name)
		}
	}
	c.reserve(Name{Display: m.ownName()})
	m.roomOf[p.Window] = p.Session
	return c
}

// FaceOf gives the saved face of somebody who has a name.
func (m *Manager) FaceOf(window string) (f Face, ok bool) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if p := m.st.People[window]; p != nil && p.Face != nil {
		return *p.Face, true
	}
	return Face{}, false
}

// KeepFace saves the face of somebody next to their name.
func (m *Manager) KeepFace(window string, f Face) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if p := m.st.People[window]; p != nil {
		p.Face, m.dirty = &f, true
	}
}

// Rooms hears the names of the sessions by id, before anybody asks how their rooms look. What is kept about a room goes
// along when its session gets another name.
func (m *Manager) Rooms(names map[string]string) {
	m.do(func() {
		moved := map[string]*roomState{}
		for name, s := range m.st.Rooms {
			if now := names[s.ID]; s.ID != "" && now != "" && now != name {
				delete(m.st.Rooms, name)
				moved[now], m.dirty = s, true
			}
		}
		maps.Copy(m.st.Rooms, moved)
		for id, name := range names {
			if s := m.st.Rooms[name]; s != nil && s.ID != id {
				s.ID, m.dirty = id, true
			}
		}
		// The next world may take a moment, and until then somebody may change a room.
		for _, r := range m.rooms {
			r.Name = cmp.Or(names[r.ID], r.Name)
		}
	})
}

// LookOf gives the saved look of a session, or nil.
func (m *Manager) LookOf(sessionName string) json.RawMessage {
	m.mu.Lock()
	defer m.mu.Unlock()
	s := m.st.Rooms[sessionName]
	if s == nil || s.Look.empty() {
		return nil
	}
	raw, err := json.Marshal(s.Look)
	if err != nil {
		return nil
	}
	return raw
}

// Handle answers a game request: look_set, look_undo, name_set, manager_set, or say with window "manager".
// ok is false when the request is not the manager's. An error has a method ErrorCode for the `result`, or is ErrOff.
func (m *Manager) Handle(ctx context.Context, kind string, message json.RawMessage) (data any, ok bool, err error) {
	var do func(*object) (any, error)
	switch kind {
	case "look_set":
		do = m.handleLook
	case "look_undo":
		do = m.handleUndo
	case "name_set":
		do = m.handleName
	case "manager_set":
		do = m.handleConfig
	case "say":
		do = m.handleSay
	default:
		return nil, false, nil
	}
	o, err := parseObject(message)
	if err != nil {
		return nil, true, refuse("bad_request", "This is not a JSON object.")
	}
	if kind == "say" && o.text("window") != Window {
		return nil, false, nil
	}
	m.catchUp()
	var where place
	if json.Unmarshal(orNull(o.vals["here"]), &where) == nil && where.Session != "" {
		m.do(func() { m.here = where })
	}
	data, err = do(o)
	return data, true, err
}

func orNull(raw json.RawMessage) json.RawMessage {
	if len(raw) == 0 {
		return json.RawMessage("null")
	}
	return raw
}

func (m *Manager) handleLook(o *object) (data any, err error) {
	m.do(func() {
		var r *keepRoom
		if r, err = m.findRoom(o.text("session")); err != nil {
			return
		}
		// A look of null takes everything back. That is far from a request that forgot to say what it wants.
		if !o.has("look") {
			err = refuse("bad_request", "look_set needs a look.")
			return
		}
		patch := o.vals["look"]
		if string(o.vals["preview"]) != "true" {
			data, err = result(m.changeLook(r, patch, byPerson))
			return
		}
		var look Look
		var notes []string
		if look, notes, err = m.lookOf(r.Name).merge(patch); err == nil {
			data = &lookResult{Room: r.shown(), Look: look, Notes: notes}
		}
	})
	return data, err
}

// result keeps a nil *lookResult from becoming an any that is not nil.
func result(r *lookResult, err error) (any, error) {
	if err != nil {
		return nil, err
	}
	return r, nil
}

func (m *Manager) handleUndo(o *object) (data any, err error) {
	m.do(func() {
		var r *keepRoom
		if r, err = m.findRoom(o.text("session")); err == nil {
			data, err = result(m.undoLook(r, byPerson))
		}
	})
	return data, err
}

func (m *Manager) handleName(o *object) (data any, err error) {
	m.do(func() {
		window := o.text("window")
		if window == Window {
			err = m.cfg.patch("manager", o.ownPatch())
			return
		}
		var n Name
		if p := m.st.People[window]; p != nil {
			n = p.Name
		} else if i := slices.IndexFunc(m.everybody(), func(s someone) bool { return s.Window == window }); i >= 0 {
			n = m.st.People[window].Name
		} else {
			err = refuse("no_such_person", "Nobody is there.")
			return
		}
		if s := o.text("pronouns"); s != "" {
			if n.Pronouns, err = cleanPronouns(s); err != nil {
				err = refuse("bad_name", "Those %s.", err)
				return
			}
		}
		if o.has("locked") && json.Unmarshal(o.vals["locked"], &n.Locked) != nil {
			err = refuse("bad_request", "locked is true or false.")
			return
		}
		if err = m.rename(window, n, o, byPerson); err == nil {
			data = m.st.People[window].Name
		}
	})
	return data, err
}

// ownPatch turns a name_set for the manager into a change of the config.
func (o *object) ownPatch() json.RawMessage {
	out := newObject()
	if v, ok := o.vals["display_name"]; ok {
		out.set("name", v)
	}
	if o.text("pronouns") != "" {
		out.set("pronouns", o.vals["pronouns"])
	}
	raw, _ := json.Marshal(out)
	return raw
}

// patchPage takes a change from the settings page. What the manager may do to rooms has a section of its own in the file.
func (m *Manager) patchPage(partial json.RawMessage) error {
	o, err := parseObject(partial)
	if err != nil || !o.has("may_restyle") {
		return m.cfg.patch("manager", partial)
	}
	rooms := newObject()
	rooms.set("manager_may_restyle", o.vals["may_restyle"])
	raw, _ := json.Marshal(rooms)
	if err := m.cfg.patch("rooms", raw); err != nil || len(o.keys) == 1 {
		return err
	}
	o.remove("may_restyle")
	raw, _ = json.Marshal(o)
	return m.cfg.patch("manager", raw)
}

func (m *Manager) handleConfig(o *object) (data any, err error) {
	m.do(func() {
		if err = m.patchPage(orNull(o.vals["manager"])); err != nil {
			return
		}
		m.staff.tryAgain()
		m.log(byPerson, "config", "manager", string(o.vals["manager"]))
		data = m.current()
	})
	m.nudge()
	return data, err
}

// reload reads the config again when somebody edited the file. m.mu is held.
func (m *Manager) reload() {
	if !m.cfg.load() {
		return
	}
	if text := m.cfg.complaint(); text != "" {
		m.notice("warn", text)
	}
	m.staff.tryAgain()
}

// nudge wakes the goroutine that looks after the hired agent.
func (m *Manager) nudge() {
	select {
	case m.wake <- struct{}{}:
	default:
	}
}

// keepSaving writes the state a moment after it changed.
func (m *Manager) keepSaving() {
	t := time.NewTicker(m.pace.save)
	defer t.Stop()
	for {
		select {
		case <-m.ctx.Done():
			return
		case <-t.C:
			_ = m.save(m.ctx)
			m.settleLog(false)
		}
	}
}

func (m *Manager) save(ctx context.Context) error {
	m.saving.Lock() // Else an older state could be written over a newer one.
	defer m.saving.Unlock()
	var raw json.RawMessage
	var err error
	m.mu.Lock()
	if m.dirty && !m.guest {
		m.dirty = false
		m.st.trim()
		raw, err = json.Marshal(m.st)
	}
	m.mu.Unlock()
	if raw == nil || err != nil {
		return err
	}
	note, err := m.state.save(ctx, raw)
	m.do(func() {
		if note != "" {
			m.notice("warn", note)
		}
		text := ""
		if err != nil {
			m.dirty, text = true, "Names and rooms could not be saved: "+err.Error()
		}
		if text != m.saveErr && text != "" && m.ctx.Err() == nil {
			m.notice("error", text)
		}
		m.saveErr = text
	})
	return err
}

// Close stops what the manager started and saves.
func (m *Manager) Close() error {
	m.stop()
	if m.door != nil {
		m.door.close()
	}
	m.wg.Wait()
	ctx, cancel := context.WithTimeout(context.WithoutCancel(m.ctx), 5*time.Second)
	defer cancel()
	m.dismiss(ctx)
	m.settleLog(true)
	err := m.save(context.WithoutCancel(m.ctx))
	m.letGo()
	return err
}
