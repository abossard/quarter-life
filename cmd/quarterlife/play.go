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
	"quarterlife/internal/manager"
	"quarterlife/internal/tuios"
	"quarterlife/internal/voice"
	"quarterlife/internal/world"
)

// play is quarterlife without a command.
func play(ctx context.Context, o options, out io.Writer) error {
	if o.browser {
		return playPage(ctx, o, out)
	}
	if o.fixture != "" {
		return playFixture(ctx, o, out)
	}
	socket, err := findOwn(ctx, o, out)
	if err != nil {
		return err
	}
	g, err := prepare(ctx, o, out)
	if err != nil {
		return err
	}
	return playWith(ctx, o, out, g, socket, nil)
}

func playDemo(ctx context.Context, o options, out io.Writer) error {
	if _, err := demo.Program(o.demo); err != nil {
		return err
	}
	var g game
	var err error
	// Before the crew wakes up, or the first scenes play while the game is still being prepared.
	switch {
	case o.browser:
		o.gate, err = findGate(o)
	case !o.noGame:
		g, err = prepare(ctx, o, out)
	}
	if err != nil {
		return err
	}
	fmt.Fprintln(out, "Waking the crew of the demo.")
	d, err := demo.Start(ctx, o.demo)
	if err != nil {
		return err
	}
	switch {
	case o.browser:
		err = playInBrowser(ctx, o, out, d.Socket, d)
	case o.noGame:
		err = serveOnly(ctx, o, out, d.Socket, d)
	default:
		err = playWith(ctx, o, out, g, d.Socket, d)
	}
	return errors.Join(err, d.Stop())
}

func bridgeOnly(ctx context.Context, o options, out io.Writer) error {
	socket, err := findOwn(ctx, o, out)
	if err != nil {
		return err
	}
	return serveOnly(ctx, o, out, socket, nil)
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
		next := "Start tuios first, and then " + me + " in another, ordinary terminal window.\nTo look around with a made-up crew instead, run: " + me + " demo"
		if _, err := exec.LookPath("tuios"); err != nil {
			next = "The program tuios was not found either.\n" + demo.GetTuios
		}
		return "", fmt.Errorf("%w (nothing listens at %s).\n%s", errNotRunning, socket, next)
	}
	return socket, err
}

// errNotRunning means that the person has not started TUIOS yet.
var errNotRunning = errors.New("no TUIOS is running")

// findOwn finds the person's own TUIOS. Whoever sits in one of its panes should know what will not work before the long first start.
func findOwn(ctx context.Context, o options, out io.Writer) (string, error) {
	socket, err := findSocket(o)
	if err != nil {
		return "", err
	}
	switch human, err := tuios.Human(ctx, socket); {
	case ctx.Err() != nil:
		return "", ctx.Err()
	case err != nil:
		fmt.Fprintf(out, "TUIOS does not answer at %s: %v\nThe keep stays empty until it does.\n", socket, err)
	case !human:
		fmt.Fprintf(out, "%s\n%s\n", inAPane, elsewhere())
	}
	return socket, nil
}

const inAPane = "TUIOS does not take this terminal for you, most likely because it is a pane of TUIOS."

func elsewhere() string {
	return "You can walk around and talk, but not approve anything. For that, start " + me + " in an ordinary terminal window."
}

// bridge is everything between the daemon and the game.
type bridge struct {
	hub  *hub.Hub
	url  string
	wait func()
}

// startBridge connects to the daemon and listens for a game. It runs until ctx ends; wait waits for that. show is nil
// for the person's own TUIOS.
func startBridge(ctx context.Context, o options, out io.Writer, socket string, show *demo.Demo) (*bridge, error) {
	hire := manager.Options{DaemonKey: socket}
	var past world.Past
	if show != nil {
		past = show.Past
		hire.ConfigDir, hire.StateDir, hire.RuntimeDir = show.Folders()
		hire.NoHire = "This is the demo, where no real agent works. The built-in manager looks after it."
	}
	live := world.New(socket, loadRoster(o, out), past)
	live.Report(func(text string) { fmt.Fprintln(out, text) })
	m := openManager(ctx, out, live, hire)
	// The bridge ends from the outside in: the game leaves, the manager goes home through the daemon, and then the line is cut.
	life, end := context.WithCancel(context.WithoutCancel(ctx))
	var lines, games sync.WaitGroup
	lines.Go(func() { live.Run(life) })
	closeAll := func(v *voice.Engine) {
		games.Wait()
		if m != nil {
			if err := m.Close(); err != nil {
				fmt.Fprintln(out, "Names and rooms could not be saved:", err)
			}
		}
		end()
		lines.Wait()
		if v != nil {
			_ = v.Close()
		}
	}
	var there atomic.Pointer[hub.Hub]
	v, err := voice.Open(ctx, voice.Options{NoTTS: o.noVoice, NoSTT: o.noVoice, Download: true, Progress: func(what string, f float64) {
		if h := there.Load(); h != nil {
			n := world.NewNotice("info", what)
			n.Progress = &f
			h.Tell(n)
		}
	}})
	if err != nil {
		closeAll(nil)
		return nil, fmt.Errorf("the voice engine: %w", err)
	}
	h := hub.New(live, v)
	h.Demo = show != nil
	there.Store(h)
	l, front, err := listen(o, h, out)
	if err != nil {
		closeAll(v)
		return nil, fmt.Errorf("the bridge cannot listen: %w", err)
	}
	games.Go(func() {
		if err := front.Serve(ctx, l); err != nil {
			fmt.Fprintln(out, "The bridge stopped:", err)
		}
	})
	return &bridge{hub: h, url: hub.URL(l), wait: func() { closeAll(v) }}, nil
}

// openManager puts the manager in their office. Without one, everybody goes by the name that TUIOS has.
func openManager(ctx context.Context, out io.Writer, live *world.Live, o manager.Options) *manager.Manager {
	o.Daemon, o.Emit, o.Renamed = live, live.Tell, live.Renamed
	if o.NoHire == "" {
		if human, _ := tuios.Human(ctx, o.DaemonKey); !human {
			o.NoHire = "Quarter-Life runs inside a TUIOS pane, and from there it hires nobody. Start it from a terminal of its own."
		}
	}
	m, err := manager.Open(ctx, o)
	if err != nil {
		fmt.Fprintf(out, "There is no manager: %v\n", err)
		return nil
	}
	live.Employ(m)
	return m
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

func serveOnly(ctx context.Context, o options, out io.Writer, socket string, show *demo.Demo) error {
	ctx, cancel := context.WithCancel(ctx)
	defer cancel()
	b, err := startBridge(ctx, o, out, socket, show)
	if err != nil {
		return err
	}
	dir := ""
	if show != nil {
		_, _, run := show.Folders()
		dir = filepath.Dir(run) // It goes with the demo, whatever happens.
	}
	file, err := writeToken(dir, b.hub.Token())
	if err != nil {
		return err
	}
	fmt.Fprintf(out, "TUIOS       %s\nURL         %s\nToken file  %s\n\nThe token lets one game in, and then its file is gone. From the folder of the game's files:\n"+
		"  QUARTERLIFE_URL=%s godot -- --token-on-stdin < %s\nCtrl+C ends the bridge.\n",
		socket, b.url, file, b.url, file)
	select {
	case <-b.hub.Met():
		fmt.Fprintln(out, "A game has come in.")
	case <-ctx.Done():
	}
	if err := os.Remove(file); err != nil {
		fmt.Fprintln(out, "The token file could not be deleted:", err)
	}
	<-ctx.Done()
	b.wait()
	return nil
}

// writeToken puts the token in a file that only the user can read. It is not printed, because terminals keep what they show.
func writeToken(dir, token string) (string, error) {
	f, err := os.CreateTemp(dir, "quarterlife-*.token") // Always 0600.
	if err != nil {
		return "", err
	}
	_, err = f.WriteString(token + "\n")
	return f.Name(), errors.Join(err, f.Close())
}

func playWith(ctx context.Context, o options, out io.Writer, g game, socket string, show *demo.Demo) error {
	ctx, cancel := context.WithCancel(ctx)
	defer cancel()
	b, err := startBridge(ctx, o, out, socket, show)
	if err != nil {
		return err
	}
	err = launch(ctx, o, out, engine.Launch{Godot: g.godot, Game: g.dir, URL: b.url}, b.hub.Token, show)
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
	return launch(ctx, o, out, engine.Launch{Godot: g.godot, Game: g.dir, Fixture: scene}, func() string { return "" }, nil)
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
		"Run it on the desktop of this machine, or run only the bridge with: " + me + " bridge")
}

// launch runs the game. token is asked for every start, because each token opens one connection.
func launch(ctx context.Context, o options, out io.Writer, l engine.Launch, token func() string, show *demo.Demo) error {
	log, path, err := openLog("game.log")
	if err != nil {
		return err
	}
	defer log.Close()
	tail := &engine.Tail{}
	l.Windowed, l.Quality, l.Log = o.windowed, o.quality, io.MultiWriter(log, tail)
	l.Plain = o.graphics == "plain"
	if o.graphics == "full" {
		if err := engine.SetBlind(false); err != nil {
			return err
		}
	} else if since, ok := engine.WasBlind(); ok && !l.Plain {
		l.Plain = true
		fmt.Fprintf(out, "Plainer graphics, because the graphics card stopped drawing on %s. To try again: %s --graphics full\n", since, me)
	}
	fmt.Fprintln(out, "Lowering the drawbridge.")
	started := time.Now()
	if show != nil {
		l.Started = show.Watch
		defer show.Watch(0)
	}
	l.Token = token()
	err = l.RunSeeing(ctx)
	if errors.Is(err, engine.ErrBlind) && !l.Plain && ctx.Err() == nil {
		fmt.Fprintln(out, "The graphics card stopped drawing. The castle opens again with plainer graphics, now and the next times.\n"+
			"To try the full ones again: "+me+" --graphics full")
		if err := engine.SetBlind(true); err != nil {
			fmt.Fprintln(out, "This could not be noted for the next time:", err)
		}
		l.Plain, l.Token, started = true, token(), time.Now()
		err = l.RunSeeing(ctx)
	}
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
