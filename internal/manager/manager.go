// Package manager is the keep's manager: names, looks, the built-in manager, and the hired agent. See docs/MANAGER.md.
package manager

import (
	"context"
	"encoding/json"
	"errors"
)

// ErrOff is returned when the manager is switched off.
var ErrOff = errors.New("the manager is off")

// Daemon is the part of TUIOS that the manager needs. The bridge gives it.
type Daemon interface {
	// Call runs one verb as the person's own client.
	Call(ctx context.Context, verb string, params any, result any) error
	// World is the last `world` message, without the manager's own session.
	World() json.RawMessage
	// QueuePrompt types text into a pane as the person.
	QueuePrompt(ctx context.Context, session, window, text string) error
}

// Options says how to open a Manager.
type Options struct {
	ConfigDir, StateDir string
	Daemon              Daemon
	// Emit sends one bridge message (`manager`, `manager_says`, `look`, `guide_to`) to the game. It must not block.
	Emit func(message any)
	// Renamed tells the bridge that names changed, so that it sends the agents again.
	Renamed func(windows []string)
	// Executable is the quarterlife program, for `ctl` and `mcp`.
	Executable string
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

// Manager is safe for concurrent use.
type Manager struct{}

// Open reads the config and the saved state. The hired agent starts in the background.
func Open(ctx context.Context, o Options) (*Manager, error) { return &Manager{}, nil }

// Handle answers a game request: look_set, look_undo, name_set, manager_set, or say with window "manager".
// ok is false when the request is not the manager's.
func (m *Manager) Handle(ctx context.Context, kind string, message json.RawMessage) (data any, ok bool, err error) {
	return nil, false, nil
}

// NameOf gives the name of a person; a stable built-in one until the manager chose.
func (m *Manager) NameOf(p Person) Name { return Name{} }

// LookOf gives the saved look of a session, or nil.
func (m *Manager) LookOf(sessionName string) json.RawMessage { return nil }

// OwnSession says whether a session is the manager's own, which the world leaves out.
func (m *Manager) OwnSession(name string) bool { return name == "quarterlife" }

// Observe gives the manager every message that goes to the game, to know what goes on.
func (m *Manager) Observe(message any) {}

// Close stops what the manager started and saves.
func (m *Manager) Close() error { return nil }
