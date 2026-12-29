package tuios

import (
	"context"
	"encoding/binary"
	"errors"
	"net"
	"os"
	"path/filepath"
	"runtime"
	"slices"
	"sync/atomic"
	"testing"
	"time"
)

func listenAt(t *testing.T, path string) {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(path), 0o700); err != nil {
		t.Fatal(err)
	}
	l, err := net.Listen("unix", path)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = l.Close() })
}

func TestFindSocket(t *testing.T) {
	if runtime.GOOS == "windows" {
		t.Skip("the folders differ")
	}
	dir := t.TempDir()
	usual := filepath.Join(dir, "tuios", "tuios.sock")
	t.Setenv("XDG_RUNTIME_DIR", dir)
	t.Setenv("TUIOS_SERVER", "")
	t.Setenv("TUIOS_SOCKET", "")

	got, err := FindSocket()
	if !errors.Is(err, ErrNoDaemon) || got != usual {
		t.Fatalf("without a daemon: %q, %v", got, err)
	}

	pane := filepath.Join(dir, "pane.sock")
	listenAt(t, pane)
	t.Setenv("TUIOS_SOCKET", pane)
	if got, err := FindSocket(); err != nil || got != pane {
		t.Errorf("inside a pane: %q, %v", got, err)
	}

	listenAt(t, usual)
	if got, err := FindSocket(); err != nil || got != usual {
		t.Errorf("the usual place comes first: %q, %v", got, err)
	}

	named := filepath.Join(dir, "tuios", "servers", "work", "tuios.sock")
	listenAt(t, named)
	t.Setenv("TUIOS_SERVER", "work")
	if got, err := FindSocket(); err != nil || got != named {
		t.Errorf("a named server: %q, %v", got, err)
	}
	t.Setenv("TUIOS_SERVER", "../work")
	if _, err := FindSocket(); err == nil {
		t.Error("a server name must not lead out of the folder")
	}
}

func TestCallKeepsWhatTheDaemonSays(t *testing.T) {
	busy := 2
	d := startFake(t, func(verb string, p map[string]any) (any, *Error) {
		switch verb {
		case "busy":
			if busy--; busy >= 0 {
				return nil, &Error{Code: "busy", Message: "later"}
			}
			return map[string]any{"n": 7}, nil
		case "no":
			return nil, &Error{Code: "window_not_found", Message: "no such window", Hint: &Hint{Available: []string{"a"}}}
		}
		return map[string]any{"echo": p["x"]}, nil
	})
	c := New(d.path)
	defer c.Close()
	ctx := context.Background()

	var out struct{ Echo string }
	if err := c.Call(ctx, "echo", Params{"x": "hi"}, &out); err != nil || out.Echo != "hi" {
		t.Errorf("echo: %+v, %v", out, err)
	}
	err := c.Call(ctx, "no", nil, nil)
	var e *Error
	if Code(err) != "window_not_found" || !errors.As(err, &e) || !slices.Equal(e.Hint.Available, []string{"a"}) {
		t.Errorf("refusal: %v", err)
	}
	var n struct{ N int }
	if err := c.Call(ctx, "busy", nil, &n); err != nil || n.N != 7 {
		t.Errorf("busy is tried again: %+v, %v", n, err)
	}

	d.stop()
	err = c.Call(ctx, "echo", nil, nil)
	if err == nil || Code(err) != "" {
		t.Errorf("without a daemon: %v", err)
	}
	if err := c.Call(ctx, "echo", nil, nil); !errors.Is(err, ErrNoDaemon) {
		t.Errorf("without a daemon, once more: %v", err)
	}
}

// TestOlderDaemon has one that knows fewer verbs and parameters. It names one unknown parameter at a time, as TUIOS does.
func TestOlderDaemon(t *testing.T) {
	var newer atomic.Bool
	d := startFake(t, func(verb string, p map[string]any) (any, *Error) {
		if newer.Load() {
			return map[string]any{"new": true}, nil
		}
		if verb == "read" {
			return nil, &Error{Code: "unknown_verb", Message: "unknown verb read"}
		}
		for _, name := range []string{"color", "guard", "size"} {
			if _, given := p[name]; given {
				return nil, &Error{Code: "invalid_params", Message: "verb list has no parameter " + name, Hint: &Hint{Param: name, Accepted: []string{"session"}}}
			}
		}
		if p["mode"] == "odd" {
			return nil, &Error{Code: "invalid_params", Message: "mode odd is not one of these", Hint: &Hint{Param: "mode", Accepted: []string{"even"}}}
		}
		return map[string]any{"new": false}, nil
	})
	c := New(d.path)
	defer c.Close()
	ctx := t.Context()
	p := Params{"session": "a", "color": Optional(true), "size": Optional(3)}

	if err := c.Call(ctx, "list", p, nil); err != nil {
		t.Fatalf("the parameters that may be missing: %v", err)
	}
	if n := len(d.of("list")); n != 3 {
		t.Errorf("it took %d calls to leave two parameters out", n)
	}
	if err := c.Call(ctx, "list", p, nil); err != nil {
		t.Fatal(err)
	}
	calls := d.of("list")
	if last := calls[len(calls)-1]; len(calls) != 4 || len(last) != 1 || last["session"] != "a" {
		t.Errorf("the second time: %d calls, the last with %v", len(calls), last)
	}

	// What nobody marked is never left out, and a value that is wrong is not a parameter that is missing.
	if err := c.Call(ctx, "list", Params{"guard": 1}, nil); Code(err) != "invalid_params" {
		t.Errorf("a parameter that is needed: %v", err)
	}
	if err := c.Call(ctx, "list", Params{"mode": Optional("odd")}, nil); Code(err) != "invalid_params" {
		t.Errorf("a wrong value: %v", err)
	}

	for range 2 {
		if err := c.Call(ctx, "read", nil, nil); Code(err) != "unknown_verb" {
			t.Errorf("a verb that is missing: %v", err)
		}
	}
	if n := len(d.of("read")); n != 1 {
		t.Errorf("the missing verb was asked for %d times", n)
	}

	newer.Store(true)
	c.Forget()
	var out struct{ New bool }
	if err := c.Call(ctx, "read", nil, &out); err != nil || !out.New {
		t.Errorf("the verb after the daemon changed: %v", err)
	}
	if err := c.Call(ctx, "list", p, nil); err != nil {
		t.Fatal(err)
	}
	calls = d.of("list")
	if last := calls[len(calls)-1]; last["color"] != true || last["size"] != 3.0 {
		t.Errorf("the parameters after the daemon changed: %v", last)
	}
}

func TestCallEndsWithItsContext(t *testing.T) {
	stuck := make(chan struct{})
	d := startFake(t, func(string, map[string]any) (any, *Error) { <-stuck; return nil, nil })
	defer close(stuck)
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Millisecond)
	defer cancel()
	if err := New(d.path).Call(ctx, "slow", nil, nil); !errors.Is(err, context.DeadlineExceeded) {
		t.Errorf("got %v", err)
	}
}

// heard collects what a Link tells.
type heard struct {
	ups    chan [2]bool // human, fresh
	downs  chan error
	events chan Event
}

func newHeard() *heard {
	return &heard{ups: make(chan [2]bool, 8), downs: make(chan error, 8), events: make(chan Event, 64)}
}

func (h *heard) Up(_ Hello, human, fresh bool) { h.ups <- [2]bool{human, fresh} }
func (h *heard) Down(err error)                { h.downs <- err }
func (h *heard) Event(ev Event)                { h.events <- ev }

func next[T any](t *testing.T, what string, c <-chan T) T {
	t.Helper()
	select {
	case v := <-c:
		return v
	case <-time.After(10 * time.Second):
		t.Fatalf("no %s came", what)
		panic("unreachable")
	}
}

func TestLinkResumes(t *testing.T) {
	boot := "boot-1"
	answer := func(verb string, p map[string]any) (any, *Error) {
		switch verb {
		case "attach-presence":
			return map[string]any{"human_nonce": "secret"}, nil
		case "subscribe":
			return map[string]any{"seq": 10, "boot_id": boot}, nil
		}
		return map[string]any{"protocol": 1}, nil
	}
	d := startFake(t, answer)
	l, h := NewLink(d.path), newHeard()
	ctx, cancel := context.WithCancel(context.Background())
	ended := make(chan struct{})
	go func() { l.Run(ctx, h); close(ended) }()

	if up := next(t, "up", h.ups); up != [2]bool{true, true} {
		t.Fatalf("human and fresh: %v", up)
	}
	if l.Nonce() != "secret" {
		t.Errorf("nonce %q", l.Nonce())
	}
	d.send(t, 0, map[string]any{"seq": 12, "type": "agent-state", "window": "w"})
	if ev := next(t, "event", h.events); ev.Type != "agent-state" || ev.Window != "w" {
		t.Errorf("event %+v", ev)
	}
	d.send(t, 0, map[string]any{"type": "gap", "dropped": 3})
	if ev := next(t, "gap", h.events); ev.Type != "gap" {
		t.Errorf("event %+v", ev)
	}

	// The same daemon loses the connection: the link asks for what came since.
	d.stop()
	next(t, "down", h.downs)
	if l.Nonce() != "" {
		t.Error("the nonce belongs to a presence that is gone")
	}
	d.listen(t)
	if up := next(t, "second up", h.ups); up != [2]bool{true, false} {
		t.Errorf("a resumed link is not fresh: %v", up)
	}
	subs := d.of("subscribe")
	if again := subs[len(subs)-2]; again["after_seq"] != 12.0 || again["boot_id"] != "boot-1" {
		t.Errorf("resumed from %v", again)
	}

	// Another daemon at the same place has other events.
	d.stop()
	next(t, "down", h.downs)
	d.mu.Lock()
	boot = "boot-2"
	d.mu.Unlock()
	d.listen(t)
	if up := next(t, "third up", h.ups); up != [2]bool{true, true} {
		t.Errorf("a new daemon is fresh: %v", up)
	}
	cancel()
	next(t, "end", ended)
}

func TestLinkWithoutPresenceOrKnownEvents(t *testing.T) {
	d := startFake(t, func(verb string, p map[string]any) (any, *Error) {
		switch verb {
		case "attach-presence":
			return nil, &Error{Code: "forbidden", Message: "started inside a pane"}
		case "subscribe":
			for _, v := range p["types"].([]any) {
				if v == "attention" {
					return nil, &Error{Code: "invalid_params", Hint: &Hint{Accepted: []string{"agent-state", "output"}}}
				}
			}
			return map[string]any{"seq": 1, "boot_id": "b"}, nil
		}
		return map[string]any{}, nil
	})
	h := newHeard()
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	go NewLink(d.path).Run(ctx, h)
	if up := next(t, "up", h.ups); up != [2]bool{false, true} {
		t.Errorf("human and fresh: %v", up)
	}
	var last []any
	for _, p := range d.of("subscribe") {
		if slices.Contains(p["types"].([]any), any("agent-state")) {
			last = p["types"].([]any)
		}
	}
	if !slices.Equal(last, []any{"agent-state"}) {
		t.Errorf("only the known events are asked for: %v", last)
	}
}

func TestParseSnapshot(t *testing.T) {
	head := binary.BigEndian.AppendUint64(nil, 1)
	head = binary.BigEndian.AppendUint16(head, 120)
	head = binary.BigEndian.AppendUint16(head, 36)
	for screen, want := range map[string]Pane{
		"\x1b[1;1Hhello\x1b[3;7H\x1b[?25h":        {120, 36, 6, 2, true},
		"\x1b[?25h\x1b[3;7H\x1b[?25l":             {120, 36, 6, 2, false},
		"text that moves the cursor to no place…": {Cols: 120, Rows: 36},
	} {
		if got, err := parseSnapshot(append(slices.Clone(head), screen...)); err != nil || got != want {
			t.Errorf("%q: %+v, %v", screen, got, err)
		}
	}
	if _, err := parseSnapshot(head[:5]); err == nil {
		t.Error("a short snapshot is an error")
	}
}
