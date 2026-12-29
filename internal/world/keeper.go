package world

import (
	"context"
	"encoding/json"
	"sync"

	"quarterlife/internal/manager"
	"quarterlife/internal/tuios"
	"quarterlife/internal/voice"
)

// Keeper gives what TUIOS does not know: names, looks, and who of all these people is the manager. It is a
// *manager.Manager, or nobody.
type Keeper interface {
	NameOf(p manager.Person) manager.Name
	FaceOf(window string) (f manager.Face, ok bool)
	KeepFace(window string, f manager.Face)
	Rooms(names map[string]string)
	LookOf(sessionName string) json.RawMessage
	OwnSession(name string, windows []string) bool
	OwnWindow(id string) bool
	Pane() (session, window string, ok bool)
	Status() manager.Status
	Observe(message any)
	Handle(ctx context.Context, kind string, message json.RawMessage) (data any, ok bool, err error)
}

// nobody keeps the keep when the manager could not be opened. Everybody goes by the name that TUIOS has.
type nobody struct{}

func (nobody) NameOf(manager.Person) manager.Name      { return manager.Name{} }
func (nobody) FaceOf(string) (manager.Face, bool)      { return manager.Face{}, false }
func (nobody) KeepFace(string, manager.Face)           {}
func (nobody) Rooms(map[string]string)                 {}
func (nobody) LookOf(string) json.RawMessage           { return nil }
func (nobody) OwnSession(string, []string) bool        { return false }
func (nobody) OwnWindow(string) bool                   { return false }
func (nobody) Pane() (session, window string, ok bool) { return "", "", false }
func (nobody) Observe(any)                             {}
func (nobody) Status() manager.Status {
	return manager.Status{Type: "manager", Mode: manager.ModeOff, Window: manager.Window, State: "idle", Voice: ownVoice}
}
func (nobody) Handle(context.Context, string, json.RawMessage) (any, bool, error) {
	return nil, true, manager.ErrOff
}

// ownVoice in a manager's config means that the bridge picks one.
const ownVoice = -1

// Employ sets who keeps the keep. Call it before Run and before a game joins.
func (l *Live) Employ(k Keeper) { l.keeper, l.cast.keeper = k, k }

// gameID is what the game calls a window: the manager's is "manager", whatever pane they are in.
func (l *Live) gameID(pane string) string {
	if _, own, ok := l.keeper.Pane(); ok && own == pane {
		return manager.Window
	}
	return pane
}

// paneID is the way back.
func (l *Live) paneID(window string) string {
	if window == manager.Window {
		_, own, _ := l.keeper.Pane()
		return own
	}
	return window
}

// desk is a window that the game knows, with what TUIOS calls it.
type desk struct {
	Window
	session string // by name
	pane    string
}

// place finds the desk for a request.
func (l *Live) place(window string) (desk, error) {
	if window == manager.Window {
		session, pane, ok := l.keeper.Pane()
		if !ok {
			return desk{}, &Fault{Code: "nobody_hired", Message: "There is nobody at the manager's desk. No agent is hired."}
		}
		l.out.Lock()
		defer l.out.Unlock()
		return desk{Window: Window{ID: window, Agent: l.own}, session: session, pane: pane}, nil
	}
	l.out.Lock()
	defer l.out.Unlock()
	for _, s := range l.sent {
		for _, w := range s.Windows {
			if w.ID == window {
				return desk{Window: w, session: s.Name, pane: w.ID}, nil
			}
		}
	}
	return desk{}, &Fault{Code: "window_not_found", Message: "That workstation is gone."}
}

// Voice returns the voice of the manager, or of the agent in a window.
func (l *Live) Voice(window string) (int, bool) {
	if window == manager.Window {
		return voiceOfManager(l.keeper.Status()), true
	}
	at, err := l.place(window)
	if err != nil || at.Agent == nil {
		return 0, false
	}
	return at.Agent.Voice, true
}

func voiceOfManager(s manager.Status) int {
	if s.Voice > ownVoice {
		return s.Voice
	}
	return voice.Voices(genderOf(s.Pronouns))[0]
}

// Order passes a request to the manager: look_set, look_undo, name_set, manager_set, or say with window "manager".
func (l *Live) Order(ctx context.Context, kind string, message json.RawMessage) (any, error) {
	data, ok, err := l.keeper.Handle(ctx, kind, message)
	if err == nil && !ok {
		err = &Fault{Code: "bad_request", Message: "The manager does not know this request."}
	}
	return data, err
}

// post holds what the manager sends to the game until it is passed on. They may send from anywhere, also while the
// bridge calls them, so sending takes no other lock.
type post struct {
	mu   sync.Mutex
	in   []Message
	wake chan struct{}
}

// Tell sends a message of the manager to the game. It does not block.
func (l *Live) Tell(message any) {
	m, ok := message.(Message)
	if !ok {
		return
	}
	l.post.mu.Lock()
	l.post.in = append(l.post.in, m)
	l.post.mu.Unlock()
	select {
	case l.post.wake <- struct{}{}:
	default:
	}
	if _, ok := m.(manager.LookChange); ok {
		l.mark(func(*dirty) {}) // The next world has it too.
	}
}

// Renamed is for the manager to say that names changed.
func (l *Live) Renamed([]string) { l.mark(func(*dirty) {}) }

func (l *Live) deliver(ctx context.Context) {
	for {
		select {
		case <-ctx.Done():
			return
		case <-l.post.wake:
		}
		l.post.mu.Lock()
		in := l.post.in
		l.post.in = nil
		l.post.mu.Unlock()
		for _, m := range in {
			l.emit(m)
		}
	}
}

// Call runs a verb for the manager. Their own time limit counts.
func (l *Live) Call(ctx context.Context, verb string, params, result any) error {
	var p tuios.Params
	switch given := params.(type) {
	case nil:
	case map[string]any:
		p = given
	default:
		raw, err := json.Marshal(given)
		if err != nil {
			return err
		}
		if err := json.Unmarshal(raw, &p); err != nil {
			return err
		}
	}
	return l.client.Call(ctx, verb, p, result)
}

// World is the last world message.
func (l *Live) World() json.RawMessage {
	l.out.Lock()
	w := l.worldLocked()
	l.out.Unlock()
	raw, err := json.Marshal(w)
	if err != nil {
		return nil
	}
	return raw
}

// QueuePrompt types text into a pane as the person, once its agent is at rest.
func (l *Live) QueuePrompt(ctx context.Context, session, pane, text string) error {
	_, err := l.queuePrompt(ctx, session, pane, text)
	return err
}
