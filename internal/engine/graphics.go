package engine

import (
	"bytes"
	"context"
	"errors"
	"io"
	"os"
	"path/filepath"
	"strings"
	"sync/atomic"
	"time"
)

// ErrBlind means that the graphics card gave up while the game ran. The game goes on, and the window stays black.
var ErrBlind = errors.New("the graphics card stopped drawing")

// GraphicsChoices are the values of --graphics.
var GraphicsChoices = []string{"full", "plain"}

const (
	// With Metal, Godot waits a second for each picture that does not come, and says so. Now and then one is late, for example
	// when a place is seen for the first time. When macOS has shut the card for the game, none comes any more.
	lateLine    = "timeout waiting for fence"
	lateEnough  = 10
	lateWithin  = 30 * time.Second
	lostLine    = "Vulkan device was lost" // Godot ends itself after that.
	longestLine = 400
)

// RunSeeing is Run, and it ends the game with ErrBlind when the graphics card gave up.
func (l Launch) RunSeeing(ctx context.Context) error {
	ctx, stop := context.WithCancel(ctx)
	defer stop()
	var blind atomic.Bool
	l.Log = &eye{out: l.Log, now: time.Now, blind: func() {
		blind.Store(true)
		stop()
	}}
	err := l.Run(ctx)
	if blind.Load() {
		return ErrBlind
	}
	return err
}

// eye passes on what the game prints and finds out whether there are still pictures.
type eye struct {
	out   io.Writer
	line  []byte
	late  []time.Time
	now   func() time.Time
	blind func()
}

func (e *eye) Write(b []byte) (int, error) {
	for _, c := range b {
		if c != '\n' {
			if len(e.line) < longestLine {
				e.line = append(e.line, c)
			}
			continue
		}
		e.read(e.line)
		e.line = e.line[:0]
	}
	return e.out.Write(b)
}

func (e *eye) read(line []byte) {
	// Only what the engine itself reports. A line of the game may quote what somebody wrote in a terminal.
	line = bytes.TrimSpace(stripColors(line))
	what, ok := bytes.CutPrefix(line, []byte("ERROR: "))
	switch {
	case !ok:
	case bytes.HasPrefix(what, []byte(lostLine)):
		e.blind()
	case bytes.Equal(what, []byte(lateLine)):
		now := e.now()
		e.late = append(e.late, now)
		if len(e.late) > lateEnough {
			e.late = e.late[1:]
		}
		if len(e.late) == lateEnough && now.Sub(e.late[0]) <= lateWithin {
			e.blind()
		}
	}
}

func blindFile() (string, error) {
	dir, err := CacheDir()
	return filepath.Join(dir, "graphics-plain"), err
}

// WasBlind says since when the game is started with plainer graphics on this machine. A new Godot gets a new try.
func WasBlind() (since string, ok bool) {
	path, err := blindFile()
	if err != nil {
		return "", false
	}
	b, err := os.ReadFile(path)
	if err != nil {
		return "", false
	}
	version, since, _ := strings.Cut(strings.TrimSpace(string(b)), " ")
	return since, version == GodotVersion && since != ""
}

// SetBlind notes that the full graphics did not work here, or forgets it.
func SetBlind(yes bool) error {
	path, err := blindFile()
	if err != nil {
		return err
	}
	if !yes {
		if err := os.Remove(path); err != nil && !errors.Is(err, os.ErrNotExist) {
			return err
		}
		return nil
	}
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		return err
	}
	return os.WriteFile(path, []byte(GodotVersion+" "+time.Now().Format("2 January 2006")+"\n"), 0o644)
}
