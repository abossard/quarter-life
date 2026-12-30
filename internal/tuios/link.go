package tuios

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"slices"
	"sync"
	"time"
)

// keptEvents tell about the structure of the world. The daemon keeps them, so a reconnect resumes them.
var keptEvents = []string{
	"window-created", "window-closed", "window-exit", "window-retitled", "window-focused", "window-moved",
	"window-foreground", "window-cwd", "workspace-renamed", "session-created", "session-closed", "session-labelled",
	"client-session-changed", "agent-state", "agent-seen", "agent-meta", "agent-message", "attention",
	"command-started", "command-finished", "prompt", "task-claimed", "task-finished", "task-changed", "hold-changed",
	"worktree-removed",
}

// passingEvents are not kept by the daemon. They run on a stream of their own, because a resume that
// names one is always answered with a gap.
var passingEvents = []string{"output", "agent-activity", "transcript", "layout-changed"}

const (
	streamQueue  = 4096
	firstBackoff = 200 * time.Millisecond
	maxBackoff   = 5 * time.Second
	setupTimeout = 10 * time.Second
	pingEvery    = 30 * time.Second
)

// Handler hears what a Link learns. Event may be called from two goroutines at once.
type Handler interface {
	// Up is called when the link stands. fresh is false when every event since the last Up follows.
	Up(hello Hello, human, fresh bool)
	// Down is called when the link breaks, and once for each time that Run starts with no daemon.
	Down(err error)
	// Event is called for each event. A "gap" event means that some are missing.
	Event(ev Event)
}

// Link keeps a presence and an event stream open, and opens them again when the daemon goes away.
type Link struct {
	path string

	mu    sync.Mutex
	nonce string
	heard []string // the kept events that the daemon has

	seq    uint64
	bootID string
}

// NewLink returns a link to the daemon at path.
func NewLink(path string) *Link { return &Link{path: path} }

// Nonce proves to the daemon that a call comes from the person. It is empty when the daemon refused a presence.
func (l *Link) Nonce() string {
	l.mu.Lock()
	defer l.mu.Unlock()
	return l.nonce
}

func (l *Link) setNonce(n string) {
	l.mu.Lock()
	l.nonce = n
	l.mu.Unlock()
}

// Hears says whether the daemon sends events of a type. An older one does not have them all.
func (l *Link) Hears(event string) bool {
	l.mu.Lock()
	defer l.mu.Unlock()
	return slices.Contains(l.heard, event)
}

// Run holds the link until ctx ends.
func (l *Link) Run(ctx context.Context, h Handler) {
	pause := firstBackoff
	told := false
	for ctx.Err() == nil {
		stood, err := l.hold(ctx, h)
		if ctx.Err() != nil {
			return
		}
		if stood {
			pause, told = firstBackoff, false
		}
		if !told {
			h.Down(err)
			told = true
		}
		select {
		case <-ctx.Done():
			return
		case <-time.After(pause):
		}
		pause = min(pause*2, maxBackoff)
	}
}

// hold sets the link up and returns when any part of it breaks. stood says that Up was called.
func (l *Link) hold(ctx context.Context, h Handler) (stood bool, err error) {
	setup, cancel := context.WithTimeout(ctx, setupTimeout)
	defer cancel()
	presence, err := Dial(setup, l.path)
	if err != nil {
		return false, err
	}
	defer presence.Close()
	hello, err := Greet(setup, presence)
	if err != nil {
		return false, err
	}
	nonce, err := Attach(setup, presence)
	if err != nil {
		return false, err
	}
	l.setNonce(nonce)
	defer l.setNonce("")

	kept, fresh, err := l.subscribeKept(setup)
	if err != nil {
		return false, err
	}
	defer kept.Close()
	passing, _, _, err := subscribe(setup, l.path, passingEvents, nil)
	if err != nil {
		return false, err
	}
	defer passing.Close()

	h.Up(hello, nonce != "", fresh)
	failed := make(chan error, 3)
	var wg sync.WaitGroup
	defer wg.Wait()
	wg.Go(func() {
		failed <- read(kept, func(ev Event) {
			if ev.Seq > 0 {
				l.seq = ev.Seq // Only this goroutine and, after it ended, hold use it.
			}
			h.Event(ev)
		})
	})
	wg.Go(func() { failed <- read(passing, h.Event) })
	// Runs before wg.Wait, so that the readers see their connections close.
	defer func() {
		_ = kept.Close()
		_ = passing.Close()
	}()

	ping := time.NewTicker(pingEvery)
	defer ping.Stop()
	for {
		select {
		case <-ctx.Done():
			return true, ctx.Err()
		case err := <-failed:
			return true, err
		case <-ping.C:
			// The daemon says nothing on this connection, so only a call shows that the presence still stands.
			alive, cancel := context.WithTimeout(ctx, setupTimeout)
			_, err := Greet(alive, presence)
			cancel()
			if err != nil {
				return true, err
			}
		}
	}
}

// Greet does the handshake.
func Greet(ctx context.Context, conn *Conn) (Hello, error) {
	var hello Hello
	err := conn.Call(ctx, "hello", Params{"client": "quarterlife", "protocol": Protocol}, &hello)
	if Code(err) == "protocol_mismatch" {
		return hello, fmt.Errorf("this quarterlife speaks version %d of the TUIOS protocol and the daemon does not: %w", Protocol, err)
	}
	return hello, err
}

// Attach makes conn a presence of the person, for as long as it is open. It returns their nonce, or "" when
// the daemon does not take this process for the person.
func Attach(ctx context.Context, conn *Conn) (string, error) {
	var out struct {
		Nonce string `json:"human_nonce"`
	}
	err := conn.Call(ctx, "attach-presence", nil, &out)
	if Code(err) != "" {
		return "", nil
	}
	return out.Nonce, err
}

// Human says whether the daemon at path takes this process for the person. It does not take a program in one of its panes.
// With an error nobody knows, because the daemon did not answer.
func Human(ctx context.Context, path string) (bool, error) {
	ctx, cancel := context.WithTimeout(ctx, setupTimeout)
	defer cancel()
	conn, err := Dial(ctx, path)
	if err != nil {
		return false, err
	}
	defer conn.Close()
	if _, err := Greet(ctx, conn); err != nil {
		return false, err
	}
	nonce, err := Attach(ctx, conn)
	return nonce != "", err
}

func (l *Link) subscribeKept(ctx context.Context) (conn *Conn, fresh bool, err error) {
	var from Params
	if l.bootID != "" {
		from = Params{"after_seq": l.seq, "boot_id": l.bootID}
	}
	conn, heard, ack, err := subscribe(ctx, l.path, keptEvents, from)
	if from != nil && Code(err) == "invalid_params" {
		// The daemon cannot place the old position.
		from = nil
		conn, heard, ack, err = subscribe(ctx, l.path, keptEvents, nil)
	}
	if err != nil {
		return nil, false, err
	}
	l.mu.Lock()
	l.heard = heard
	l.mu.Unlock()
	fresh = from == nil || ack.BootID != l.bootID
	if fresh {
		l.seq, l.bootID = ack.Seq, ack.BootID
	}
	return conn, fresh, nil
}

// Follow calls f for each event of the given types until ctx ends or the daemon goes away.
func Follow(ctx context.Context, path string, types []string, f func(Event)) error {
	conn, _, _, err := subscribe(ctx, path, types, nil)
	if err != nil {
		return err
	}
	defer conn.Close()
	stop := context.AfterFunc(ctx, func() { _ = conn.Close() })
	defer stop()
	return read(conn, f)
}

type ack struct {
	Seq    uint64 `json:"seq"`
	BootID string `json:"boot_id"`
}

// subscribe opens a stream of events. heard are those of the types that the daemon has.
func subscribe(ctx context.Context, path string, types []string, from Params) (conn *Conn, heard []string, a ack, err error) {
	for {
		conn, err := Dial(ctx, path)
		if err != nil {
			return nil, nil, a, err
		}
		p := Params{"types": types, "queue": streamQueue}
		for k, v := range from {
			p[k] = v
		}
		err = conn.Call(ctx, "subscribe", p, &a)
		if err == nil {
			return conn, types, a, nil
		}
		_ = conn.Close()
		// An older daemon names the event types that it knows.
		var refused *Error
		if !errors.As(err, &refused) || refused.Hint == nil || len(refused.Hint.Accepted) == 0 {
			return nil, nil, a, err
		}
		known := slices.DeleteFunc(slices.Clone(types), func(t string) bool { return !slices.Contains(refused.Hint.Accepted, t) })
		if len(known) == 0 || len(known) == len(types) {
			return nil, nil, a, err
		}
		types = known
	}
}

// read passes events on until the stream ends.
func read(conn *Conn, f func(Event)) error {
	for {
		line, err := conn.readLine()
		if errors.Is(err, io.EOF) {
			return errors.New("the TUIOS daemon closed the connection")
		}
		if err != nil {
			return err
		}
		var ev Event
		if err := json.Unmarshal(line, &ev); err != nil {
			return fmt.Errorf("event stream: %w", err)
		}
		if ev.Type == "subscription-ended" {
			return errors.New("the TUIOS daemon ended the event stream")
		}
		f(ev)
	}
}
