package engine

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"strings"
	"sync"
	"sync/atomic"
	"time"
)

const (
	projectFile = "project.godot"
	importStamp = "quarterlife.stamp"
	// importSilence is how long an import may say nothing before it counts as stuck.
	importSilence = 10 * time.Minute
	stopGrace     = 5 * time.Second
	// leaving is the line that the game prints when the person quits.
	leaving = "QUARTERLIFE LEAVES"
)

// leaveGrace is how long the game may take to end after that. It gives up on its own much sooner, see game/core/leave.gd.
var leaveGrace = 20 * time.Second

// FindGame returns the folder of the Godot project. It looks at explicit, $QUARTERLIFE_GAME, next to the
// program, in ../share/quarterlife, and in the current folder and those above it.
func FindGame(explicit string) (string, error) {
	for _, dir := range []string{explicit, os.Getenv("QUARTERLIFE_GAME")} {
		if dir == "" {
			continue
		}
		if !isGame(dir) {
			return "", fmt.Errorf("%s has no %s", dir, projectFile)
		}
		return filepath.Abs(dir)
	}
	var candidates []string
	if exe, err := os.Executable(); err == nil {
		if real, err := filepath.EvalSymlinks(exe); err == nil {
			exe = real
		}
		bin := filepath.Dir(exe)
		candidates = append(candidates, filepath.Join(bin, "game"), filepath.Join(bin, "..", "game"),
			filepath.Join(bin, "..", "share", "quarterlife", "game"))
	}
	if dir, err := os.Getwd(); err == nil {
		for {
			candidates = append(candidates, filepath.Join(dir, "game"))
			up := filepath.Dir(dir)
			if up == dir {
				break
			}
			dir = up
		}
	}
	for _, dir := range candidates {
		if isGame(dir) {
			return filepath.Abs(dir)
		}
	}
	return "", errors.New("the game's files were not found; name the folder that holds " + projectFile + " with --game")
}

func isGame(dir string) bool {
	st, err := os.Stat(filepath.Join(dir, projectFile))
	return err == nil && st.Mode().IsRegular()
}

// NeedsImport reports whether files of the game changed since the last import.
func NeedsImport(game string) (bool, error) {
	now, err := fingerprint(game)
	if err != nil {
		return false, err
	}
	was, err := os.ReadFile(filepath.Join(game, ".godot", importStamp))
	return err != nil || string(was) != now, nil
}

// fingerprint covers the name, size and time of every file of the project.
func fingerprint(game string) (string, error) {
	h := sha256.New()
	fmt.Fprintln(h, GodotVersion)
	err := filepath.WalkDir(game, func(path string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		if d.IsDir() {
			if d.Name() == ".godot" {
				return filepath.SkipDir
			}
			return nil
		}
		st, err := d.Info()
		if err != nil {
			return err
		}
		rel, err := filepath.Rel(game, path)
		if err != nil {
			return err
		}
		fmt.Fprintln(h, rel, st.Size(), st.ModTime().UnixNano())
		return nil
	})
	return hex.EncodeToString(h.Sum(nil)), err
}

// importLook is how often an import is asked how far it is.
var importLook = 500 * time.Millisecond

// Import lets Godot turn the game's files into what it can load. The first time takes minutes.
func Import(ctx context.Context, godot, game string, log io.Writer, progress Progress) error {
	probe := filepath.Join(game, ".godot")
	if err := os.MkdirAll(probe, 0o755); err != nil {
		return fmt.Errorf("the game has to be prepared once, and its folder cannot be written: %w", err)
	}
	todo, err := findChores(game)
	if err != nil {
		return err
	}
	ctx, cancel := context.WithCancelCause(ctx)
	defer cancel(nil)
	stuck := time.AfterFunc(importSilence, func() { cancel(errors.New("Godot said nothing for " + importSilence.String())) }) //nolint:staticcheck // A name.
	defer stuck.Stop()

	cmd := exec.CommandContext(ctx, godot, "--headless", "--path", game, "--import")
	cmd.Env = cleanEnv(os.Environ())
	cmd.WaitDelay = stopGrace
	out := lifeSign{log, func() { stuck.Reset(importSilence) }}
	cmd.Stdout, cmd.Stderr = &out, &out
	show := func(f float64) {
		if todo.all > 0 {
			progress("Preparing the keep", f)
		}
	}
	ended := make(chan struct{})
	var wg sync.WaitGroup
	wg.Go(func() {
		for every := time.NewTicker(importLook); ; {
			show(todo.look())
			select {
			case <-every.C:
			case <-ended:
				every.Stop()
				return
			}
		}
	})
	err = cmd.Run()
	close(ended)
	wg.Wait()
	if cause := context.Cause(ctx); cause != nil {
		return fmt.Errorf("the import was stopped: %w", cause)
	}
	if err != nil {
		return fmt.Errorf("Godot could not import the game: %w", err) //nolint:staticcheck // A name.
	}
	show(1)
	now, err := fingerprint(game)
	if err != nil {
		return err
	}
	return os.WriteFile(filepath.Join(probe, importStamp), []byte(now), 0o644)
}

// lifeSign writes to a log and says each time that somebody did. A log that cannot be written stops nobody.
type lifeSign struct {
	log   io.Writer
	heard func()
}

func (s *lifeSign) Write(b []byte) (int, error) {
	s.heard()
	_, _ = s.log.Write(b)
	return len(b), nil
}

var colorCode = regexp.MustCompile(`\x1b\[[0-9;]*m`)

func stripColors(b []byte) []byte { return colorCode.ReplaceAll(b, nil) }

// Launch says how to start the game.
type Launch struct {
	Godot, Game string
	URL, Token  string
	Fixture     string // a scene to play instead of a bridge
	Windowed    bool
	Quality     string // low, medium or high; empty leaves the player's own choice
	Plain       bool   // draw with OpenGL as in a browser, for a graphics card that gives up on the rest
	Log         io.Writer
	Started     func(pid int) // is told the number of the process; may be nil
}

// Qualities are the values that Launch.Quality takes.
var Qualities = []string{"low", "medium", "high"}

// Run starts the game and waits until it has ended. When the person quits and the game hangs on the way out, that is no
// error: there is nothing left to lose. Ctrl+C is none either.
func (l Launch) Run(ctx context.Context) error {
	ctx, stop := context.WithCancel(ctx)
	defer stop()
	var left atomic.Bool
	out := &ear{out: l.Log, heard: func() {
		left.Store(true)
		time.AfterFunc(leaveGrace, stop)
	}}
	cmd := l.command(ctx, out)
	if l.URL != "" {
		in, err := handOver(l.Token)
		if err != nil {
			return fmt.Errorf("the game cannot get its token: %w", err)
		}
		defer in.Close()
		cmd.Stdin = in
	}
	err := cmd.Start()
	if err == nil {
		if l.Started != nil {
			l.Started(cmd.Process.Pid)
		}
		err = cmd.Wait()
	}
	switch end := cmd.ProcessState; {
	case end == nil:
		return err
	case interrupted(end), left.Load() && (killed(end) || ctx.Err() != nil):
		return nil
	}
	return err
}

// command builds the command that runs the game. The token is not in it: every program of the same user can read the
// environment of another one, and every user its command line.
func (l Launch) command(ctx context.Context, out io.Writer) *exec.Cmd {
	args := []string{"--path", l.Game}
	if l.Windowed {
		args = append(args, "--windowed")
	} else {
		args = append(args, "--fullscreen")
	}
	if l.Plain {
		args = append(args, "--rendering-method", "gl_compatibility")
	}
	args = append(args, "--") // What follows is for the game.
	if l.URL != "" {
		args = append(args, "--token-on-stdin")
	}
	if l.Quality != "" {
		args = append(args, "--quality="+l.Quality)
	}
	if l.Fixture != "" {
		args = append(args, "--fixture="+l.Fixture)
	}
	cmd := exec.CommandContext(ctx, l.Godot, args...)
	cmd.Env = cleanEnv(os.Environ())
	if l.URL != "" {
		cmd.Env = append(cmd.Env, "QUARTERLIFE_URL="+l.URL)
	}
	cmd.Stdout, cmd.Stderr = out, out
	cmd.Cancel = func() error { return interrupt(cmd.Process) }
	cmd.WaitDelay = stopGrace
	return cmd
}

// fill puts the token into a pipe, which is far larger, and closes its end.
func fill(r, w *os.File, token string) (*os.File, error) {
	_, err := w.WriteString(token + "\n")
	if err = errors.Join(err, w.Close()); err != nil {
		return nil, errors.Join(err, r.Close())
	}
	return r, nil
}

// cleanEnv drops what tells about the TUIOS pane that quarterlife was started in, and an older game's token.
func cleanEnv(env []string) []string {
	out := make([]string, 0, len(env))
	for _, kv := range env {
		if strings.HasPrefix(kv, "TUIOS_") || strings.HasPrefix(kv, "QUARTERLIFE_URL=") || strings.HasPrefix(kv, "QUARTERLIFE_TOKEN=") {
			continue
		}
		out = append(out, kv)
	}
	return out
}

// ear passes on what the game prints and hears when it says that it leaves.
type ear struct {
	out   io.Writer
	line  []byte
	heard func()
}

func (e *ear) Write(b []byte) (int, error) {
	for _, c := range b {
		if c != '\n' {
			if len(e.line) <= len(leaving)+1 { // Longer lines are not it.
				e.line = append(e.line, c)
			}
			continue
		}
		if string(bytes.TrimSuffix(e.line, []byte("\r"))) == leaving {
			e.heard()
		}
		e.line = e.line[:0]
	}
	return e.out.Write(b)
}

// Tail keeps the end of what is written to it, for an error message.
type Tail struct {
	mu   sync.Mutex
	keep []byte
}

const tailSize = 16 << 10

func (t *Tail) Write(b []byte) (int, error) {
	t.mu.Lock()
	defer t.mu.Unlock()
	t.keep = append(t.keep, b...)
	if over := len(t.keep) - tailSize; over > 0 {
		t.keep = append(t.keep[:0], t.keep[over:]...)
	}
	return len(b), nil
}

// Errors returns the last lines that report an error, at most n.
func (t *Tail) Errors(n int) []string {
	t.mu.Lock()
	defer t.mu.Unlock()
	var out []string
	for l := range bytes.Lines(stripColors(t.keep)) {
		if s := strings.TrimSpace(string(l)); strings.Contains(s, "ERROR") {
			out = append(out, s)
		}
	}
	return out[max(len(out)-n, 0):]
}
