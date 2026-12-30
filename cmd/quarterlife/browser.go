package main

import (
	"bufio"
	"context"
	"errors"
	"fmt"
	"io"
	"net"
	"net/url"
	"os"
	"regexp"
	"strings"

	"golang.org/x/term"

	"quarterlife/demo"
	"quarterlife/internal/engine"
	"quarterlife/internal/hub"
	"quarterlife/internal/web"
)

// These are the person's side of a page. Tests put themselves there.
var (
	openBrowser           = web.Open
	stdin       io.Reader = os.Stdin
)

// gate is what options carry with --browser: the page instead of a Godot on this machine.
type gate struct {
	pack   *web.Pack
	server *web.Server
	close  func()
}

// findGate finds the web pack before anything starts.
func findGate(o options) (*gate, error) {
	dir, err := web.FindPack(o.pack)
	if err != nil {
		return nil, err
	}
	pack, err := web.OpenPack(dir)
	if err != nil {
		return nil, err
	}
	return &gate{pack: pack, close: func() {}}, nil
}

// checkBrowserFlags refuses what has no meaning for a page, instead of leaving it out silently.
func checkBrowserFlags(command string, o options) error {
	switch {
	case !o.browser && o.pack != "" && command != "doctor":
		return usageError{errors.New("--pack is for --browser")}
	case !o.browser:
		return nil
	case o.noGame:
		return usageError{errors.New("--no-game and --browser do not go together")}
	case o.windowed, o.quality != "", o.graphics != "", o.godot != "":
		return usageError{errors.New("--windowed, --quality, --graphics and --godot are not for the browser; its window and the menu of the game do that")}
	}
	return nil
}

// front is what answers on the port of the bridge.
type front interface {
	Serve(ctx context.Context, l net.Listener) error
}

// listen opens the port of the bridge: any one for the game on this machine, and always the same one for a page.
func listen(o options, h *hub.Hub, out io.Writer) (net.Listener, front, error) {
	if o.gate == nil {
		l, err := hub.Listen(o.port)
		return l, h, err
	}
	return o.gate.listen(h, "", out)
}

func (g *gate) listen(h *hub.Hub, scene string, out io.Writer) (net.Listener, front, error) {
	say := func(text string) { fmt.Fprintln(out, text) }
	dir, err := engine.CacheDir()
	if err != nil {
		return nil, nil, err
	}
	l, leave, err := web.Listen(dir, say)
	if err != nil {
		return nil, nil, err
	}
	g.close = leave
	g.server, err = web.New(web.Options{Pack: g.pack, Hub: h, Fixture: scene, Say: say}, l)
	if err != nil {
		return nil, nil, errors.Join(err, l.Close())
	}
	return l, g.server, nil
}

// playPage is quarterlife --browser.
func playPage(ctx context.Context, o options, out io.Writer) (err error) {
	if o.gate, err = findGate(o); err != nil {
		return err
	}
	if o.fixture != "" {
		return showInBrowser(ctx, o, out)
	}
	socket, err := findOwn(ctx, o, out)
	if err != nil {
		return err
	}
	return playInBrowser(ctx, o, out, socket, nil)
}

// playInBrowser runs the bridge until the person ends it here. The page may come and go.
func playInBrowser(ctx context.Context, o options, out io.Writer, socket string, show *demo.Demo) error {
	ctx, cancel := context.WithCancel(ctx)
	defer cancel()
	b, err := startBridge(ctx, o, out, socket, show)
	if err != nil {
		return err
	}
	defer o.gate.close()
	o.gate.invite(ctx, out)
	<-ctx.Done()
	b.wait()
	return nil
}

// showInBrowser plays a recorded scene in the browser, without a bridge.
func showInBrowser(ctx context.Context, o options, out io.Writer) error {
	scene, err := sceneInPack(o.fixture)
	if err != nil {
		return err
	}
	l, server, err := o.gate.listen(nil, scene, out)
	if err != nil {
		return err
	}
	defer o.gate.close()
	page := o.gate.server.URL()
	fmt.Fprintf(out, "The recorded scene plays in your browser, at %s\nCtrl+C here ends it.\n", page)
	go func() {
		if err := openBrowser(page); err != nil {
			fmt.Fprintf(out, "The browser could not be opened: %v. Open the address yourself.\n%s", err, fromAfar(page))
		}
	}()
	return server.Serve(ctx, l)
}

var sceneName = regexp.MustCompile(`^[\w-]+$`)

// sceneInPack turns the name of a fixture into its path in the game. A page cannot read the files of this machine.
func sceneInPack(name string) (string, error) {
	const folder = "res://dev/fixtures/"
	short := strings.TrimSuffix(strings.TrimPrefix(name, folder), ".json")
	if !sceneName.MatchString(short) {
		return "", fmt.Errorf("a page cannot read %s; name a scene that is in the web pack, such as keep", name)
	}
	return folder + short + ".json", nil
}

// invite opens the page, and prints a new address whenever the person presses Enter.
func (g *gate) invite(ctx context.Context, out io.Writer) {
	fmt.Fprintf(out, "The keep opens in your browser, at %s\nIt stays open until you press Ctrl+C here, also when you close the tab.\n", g.server.URL())
	if err := openBrowser(g.server.Address()); err != nil {
		fmt.Fprintf(out, "The browser could not be opened: %v.\n%s", err, fromAfar(g.server.URL()))
		g.print(out)
	}
	if f, ok := stdin.(*os.File); ok {
		if !term.IsTerminal(int(f.Fd())) {
			return
		}
		stayInBackground()
	}
	fmt.Fprintln(out, "Press Enter for a new address.")
	go func() {
		for lines := bufio.NewScanner(stdin); lines.Scan() && ctx.Err() == nil; {
			g.print(out)
		}
	}()
}

// fromAfar tells a person who sits at another computer how their browser gets to page. Else it says nothing.
func fromAfar(page string) string {
	u, err := url.Parse(page)
	if err != nil || os.Getenv("SSH_CONNECTION") == "" {
		return ""
	}
	return fmt.Sprintf("For the browser of the computer that you sit at, leave this running there:\n\n  ssh -N -L %[1]s:127.0.0.1:%[1]s THIS-MACHINE\n\n", u.Port())
}

func (g *gate) print(out io.Writer) {
	fmt.Fprintf(out, "Open this address in your browser. It lets one tab in, and only for two minutes:\n\n  %s\n\n", g.server.Address())
}
