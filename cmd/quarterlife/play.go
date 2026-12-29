package main

import (
	"context"
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"golang.org/x/term"

	"quarterlife/demo"
	"quarterlife/internal/engine"
	"quarterlife/internal/hub"
	"quarterlife/internal/tuios"
	"quarterlife/internal/voice"
	"quarterlife/internal/world"
)

// play is quarterlife without a command.
func play(ctx context.Context, o options, out io.Writer) error {
	if o.fixture != "" {
		return playFixture(ctx, o, out)
	}
	socket, err := findSocket(o)
	if err != nil {
		return err
	}
	g, err := prepare(ctx, o, out)
	if err != nil {
		return err
	}
	return playWith(ctx, o, out, g, socket, false)
}

func playDemo(ctx context.Context, o options, out io.Writer) error {
	if _, err := demo.Program(o.demo); err != nil {
		return err
	}
	var g game
	if !o.noGame {
		// Before the crew wakes up, or the first scenes play while the game is still being prepared.
		var err error
		if g, err = prepare(ctx, o, out); err != nil {
			return err
		}
	}
	fmt.Fprintln(out, "Waking the crew of the demo.")
	d, err := demo.Start(ctx, o.demo)
	if err != nil {
		return err
	}
	if o.noGame {
		err = serveOnly(ctx, o, out, d.Socket, true)
	} else {
		err = playWith(ctx, o, out, g, d.Socket, true)
	}
	return errors.Join(err, d.Stop())
}

func bridgeOnly(ctx context.Context, o options, out io.Writer) error {
	socket, err := findSocket(o)
	if err != nil {
		return err
	}
	return serveOnly(ctx, o, out, socket, false)
}

func findSocket(o options) (string, error) {
	if o.socket != "" {
		if !tuios.Alive(o.socket) {
			return "", fmt.Errorf("no TUIOS daemon listens at %s", o.socket)
		}
		return o.socket, nil
	}
	socket, err := tuios.FindSocket()
	if errors.Is(err, tuios.ErrNoDaemon) {
		return "", fmt.Errorf("no TUIOS is running (nothing listens at %s).\n"+
			"Start tuios first and then quarterlife next to it.\n"+
			"To look around without one, run: quarterlife demo", socket)
	}
	return socket, err
}

// bridge is everything between the daemon and the game.
type bridge struct {
	hub  *hub.Hub
	url  string
	wait func()
}

// startBridge connects to the daemon and listens for a game. It runs until ctx ends; wait waits for that.
func startBridge(ctx context.Context, o options, out io.Writer, socket string, isDemo bool) (*bridge, error) {
	live := world.New(socket, loadRoster(o, out))
	var there atomic.Pointer[hub.Hub]
	v, err := voice.Open(ctx, voice.Options{NoTTS: o.noVoice, NoSTT: o.noVoice, Download: true, Progress: func(what string, f float64) {
		if h := there.Load(); h != nil {
			n := world.NewNotice("info", what)
			n.Progress = &f
			h.Tell(n)
		}
	}})
	if err != nil {
		return nil, fmt.Errorf("the voice engine: %w", err)
	}
	h := hub.New(live, v)
	h.Demo = isDemo
	there.Store(h)
	l, err := hub.Listen(o.port)
	if err != nil {
		_ = v.Close()
		return nil, fmt.Errorf("the bridge cannot listen: %w", err)
	}
	var wg sync.WaitGroup
	wg.Go(func() { live.Run(ctx) })
	wg.Go(func() {
		if err := h.Serve(ctx, l); err != nil {
			fmt.Fprintln(out, "The bridge stopped:", err)
		}
	})
	return &bridge{hub: h, url: hub.URL(l), wait: func() {
		wg.Wait()
		_ = v.Close()
	}}, nil
}

// loadRoster reads which characters the game has.
func loadRoster(o options, out io.Writer) world.Roster {
	game, err := engine.FindGame(o.game)
	if err != nil {
		return world.BuiltinRoster()
	}
	r, err := world.LoadRoster(filepath.Join(game, "characters", "roster.json"))
	if errors.Is(err, os.ErrNotExist) {
		return world.BuiltinRoster()
	}
	if err != nil {
		fmt.Fprintf(out, "The list of characters cannot be read, so a built-in one is used: %v\n", err)
		return world.BuiltinRoster()
	}
	return r
}

func serveOnly(ctx context.Context, o options, out io.Writer, socket string, isDemo bool) error {
	ctx, cancel := context.WithCancel(ctx)
	defer cancel()
	b, err := startBridge(ctx, o, out, socket, isDemo)
	if err != nil {
		return err
	}
	file, err := writeToken(b.hub.Token())
	if err != nil {
		return err
	}
	defer os.Remove(file)
	fmt.Fprintf(out, "TUIOS       %s\nURL         %s\nToken file  %s\n\nStart the game with QUARTERLIFE_URL and QUARTERLIFE_TOKEN set to these. Ctrl+C ends the bridge.\n",
		socket, b.url, file)
	<-ctx.Done()
	b.wait()
	return nil
}

// writeToken puts the token in a file that only the user can read. It is not printed, because terminals keep what they show.
func writeToken(token string) (string, error) {
	f, err := os.CreateTemp("", "quarterlife-*.token") // Always 0600.
	if err != nil {
		return "", err
	}
	_, err = f.WriteString(token + "\n")
	return f.Name(), errors.Join(err, f.Close())
}

func playWith(ctx context.Context, o options, out io.Writer, g game, socket string, isDemo bool) error {
	ctx, cancel := context.WithCancel(ctx)
	defer cancel()
	b, err := startBridge(ctx, o, out, socket, isDemo)
	if err != nil {
		return err
	}
	err = launch(ctx, o, out, engine.Launch{Godot: g.godot, Game: g.dir, URL: b.url, Token: b.hub.Token()})
	cancel()
	b.wait()
	return err
}

func playFixture(ctx context.Context, o options, out io.Writer) error {
	g, err := prepare(ctx, o, out)
	if err != nil {
		return err
	}
	scene, err := fixturePath(g.dir, o.fixture)
	if err != nil {
		return err
	}
	return launch(ctx, o, out, engine.Launch{Godot: g.godot, Game: g.dir, Fixture: scene})
}

// fixturePath turns a name, a file or a res:// path into what the game takes.
func fixturePath(game, name string) (string, error) {
	const folder = "dev/fixtures/"
	if strings.HasPrefix(name, "res://") {
		return name, nil
	}
	short := strings.TrimSuffix(name, ".json") + ".json"
	if _, err := os.Stat(filepath.Join(game, filepath.FromSlash(folder), short)); err == nil {
		return "res://" + folder + short, nil
	}
	if _, err := os.Stat(name); err != nil {
		return "", fmt.Errorf("there is no fixture %q in the game, and no such file", name)
	}
	return filepath.Abs(name)
}

// game is what it takes to start the game.
type game struct{ godot, dir string }

// prepare finds the game and an engine for it, and does what has to be done once.
func prepare(ctx context.Context, o options, out io.Writer) (g game, err error) {
	if err := checkDisplay(); err != nil {
		return g, err
	}
	if g.dir, err = engine.FindGame(o.game); err != nil {
		return g, err
	}
	show := newMeter(out)
	g.godot, err = engine.FindGodot(ctx, o.godot)
	if errors.Is(err, engine.ErrNoGodot) {
		g.godot, err = engine.FetchGodot(ctx, show.update)
		show.done()
	}
	if err != nil {
		return g, err
	}
	if need, err := engine.NeedsImport(g.dir); err != nil || !need {
		return g, err
	}
	fmt.Fprintln(out, "Preparing the keep. The first time this takes a few minutes.")
	log, path, err := openLog("import.log")
	if err != nil {
		return g, err
	}
	defer log.Close()
	err = engine.Import(ctx, g.godot, g.dir, log, show.update)
	show.done()
	if err != nil && ctx.Err() == nil {
		err = fmt.Errorf("%w\nWhat Godot said is in %s", err, path)
	}
	return g, err
}

func checkDisplay() error {
	if runtime.GOOS != "linux" || os.Getenv("DISPLAY") != "" || os.Getenv("WAYLAND_DISPLAY") != "" {
		return nil
	}
	return errors.New("there is no display here (DISPLAY and WAYLAND_DISPLAY are not set).\n" +
		"Run quarterlife on the desktop of this machine, or run only the bridge with: quarterlife bridge")
}

func launch(ctx context.Context, o options, out io.Writer, l engine.Launch) error {
	log, path, err := openLog("game.log")
	if err != nil {
		return err
	}
	defer log.Close()
	tail := &engine.Tail{}
	l.Windowed, l.Quality, l.Log = o.windowed, o.quality, io.MultiWriter(log, tail)
	fmt.Fprintln(out, "Lowering the drawbridge.")
	started := time.Now()
	err = l.Command(ctx).Run()
	if ctx.Err() != nil {
		return nil // The user ended it here.
	}
	var exit *exec.ExitError
	if errors.As(err, &exit) {
		text := fmt.Sprintf("the game ended after %s with %s", time.Since(started).Round(time.Second), exit)
		if last := tail.Errors(3); len(last) > 0 {
			text += ":\n  " + strings.Join(last, "\n  ")
		}
		return fmt.Errorf("%s\nEverything it said is in %s", text, path)
	}
	return err
}

func openLog(name string) (*os.File, string, error) {
	cache, err := engine.CacheDir()
	if err != nil {
		return nil, "", err
	}
	path := filepath.Join(cache, "logs", name)
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		return nil, "", err
	}
	f, err := os.OpenFile(path, os.O_CREATE|os.O_TRUNC|os.O_WRONLY, 0o600)
	return f, path, err
}

// meter shows the progress of a long job: in place on a terminal, else a line now and then.
type meter struct {
	out  io.Writer
	live bool
	what string
	last int
}

func newMeter(out io.Writer) *meter {
	f, ok := out.(*os.File)
	return &meter{out: out, live: ok && term.IsTerminal(int(f.Fd())), last: -1}
}

func (m *meter) update(what string, fraction float64) {
	const width = 24
	percent := int(min(max(fraction, 0), 1) * 100)
	if what != m.what {
		m.done()
		m.what = what
	}
	switch {
	case percent <= m.last:
		return
	case m.live:
		full := percent * width / 100
		fmt.Fprintf(m.out, "\r%s  [%s%s] %3d%%", what, strings.Repeat("#", full), strings.Repeat(".", width-full), percent)
	case percent < 100 && percent < m.last+20:
		return
	default:
		fmt.Fprintf(m.out, "%s: %d%%\n", what, percent)
	}
	m.last = percent
}

// done ends the line of the current job.
func (m *meter) done() {
	if m.live && m.last >= 0 {
		fmt.Fprintln(m.out)
	}
	m.what, m.last = "", -1
}
