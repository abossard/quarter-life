// Quarterlife turns a running TUIOS into a castle and lets you walk through it.
package main

import (
	"context"
	"errors"
	"flag"
	"fmt"
	"io"
	"os"
	"os/signal"
	"slices"
	"strings"
	"syscall"
	"text/tabwriter"
	"unicode"

	"quarterlife/demo"
	"quarterlife/internal/engine"
	"quarterlife/internal/hub"
	"quarterlife/internal/manager"
)

// usage has a bar where the second column begins, and "quarterlife" where me goes.
const usage = `Quarter-Life: walk through your TUIOS.

Usage:
  quarterlife [flags] | start the game next to the TUIOS that runs now
  quarterlife demo [flags] | start the game with a crew of scripted agents in a TUIOS of its own
  quarterlife [demo] --browser | the same as a page in your browser, without Godot
  quarterlife bridge [flags] | run only the bridge, for a game that you start yourself
  quarterlife doctor [flags] | check everything that the game needs
  quarterlife version

For the agent that you hired as the manager, in their own pane:
  quarterlife ctl VERB ... | look after rooms and names (quarterlife ctl help lists the verbs)
  quarterlife mcp | the same as an MCP server on stdin and stdout

Flags:
`

// me is how the person called this program, so that they can copy the commands that it prints. After the steps of the
// README that is bin/quarterlife, which is not in PATH.
var me = calledAs(os.Args[0])

func calledAs(arg string) string {
	switch {
	case arg == "":
		return "quarterlife"
	case strings.ContainsFunc(arg, func(r rune) bool {
		return !strings.ContainsRune(`/\._-+:~`, r) && !unicode.IsLetter(r) && !unicode.IsDigit(r)
	}):
		return "'" + strings.ReplaceAll(arg, "'", `'\''`) + "'"
	}
	return arg
}

func printUsage(out io.Writer) {
	w := tabwriter.NewWriter(out, 0, 0, 3, ' ', 0)
	fmt.Fprint(w, strings.NewReplacer(" | ", "\t", "quarterlife", me).Replace(usage))
	_ = w.Flush()
}

// options are the flags of every command.
type options struct {
	socket   string
	fixture  string
	noVoice  bool
	windowed bool
	quality  string
	graphics string
	godot    string
	game     string
	port     int
	demo     demo.Options
	noGame   bool
	browser  bool
	pack     string
	gate     *gate // set with browser
}

func main() {
	if name := demo.ActorName(); name != "" {
		if err := demo.RunActor(name); err != nil {
			fmt.Fprintln(os.Stderr, "quarterlife demo:", err)
			os.Exit(1)
		}
		return
	}
	if code, ok := managerTool(os.Args[1:], os.Stdin, os.Stdout, os.Stderr); ok {
		os.Exit(code)
	}
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM, syscall.SIGHUP)
	err := run(ctx, os.Args[1:], os.Stdout, os.Stderr)
	stop()
	var bad usageError
	switch {
	case err == nil, errors.Is(err, context.Canceled), errors.Is(err, flag.ErrHelp):
	case errors.As(err, &bad):
		fmt.Fprintf(os.Stderr, "quarterlife: %v\nRun %s --help to see how it is used.\n", err, me)
		os.Exit(2)
	default:
		fmt.Fprintln(os.Stderr, "quarterlife:", err)
		os.Exit(1)
	}
}

// managerTool runs what the hired manager calls. These have their own flags and exit codes.
func managerTool(args []string, in io.Reader, out, errOut io.Writer) (code int, ok bool) {
	if len(args) == 0 {
		return 0, false
	}
	switch args[0] {
	case "ctl":
		return manager.RunCtl(args[1:], in, out, errOut), true
	case "mcp":
		return manager.RunMCP(args[1:], in, out, errOut), true
	}
	return 0, false
}

// usageError means that the command line makes no sense.
type usageError struct{ error }

func run(ctx context.Context, args []string, out, errOut io.Writer) error {
	command := ""
	if len(args) > 0 && !strings.HasPrefix(args[0], "-") {
		command, args = args[0], args[1:]
	}
	commands := map[string]func(context.Context, options, io.Writer) error{
		"": play, "demo": playDemo, "bridge": bridgeOnly, "doctor": doctor,
		"version": func(_ context.Context, _ options, out io.Writer) error {
			_, err := fmt.Fprintf(out, "quarterlife %s, bridge protocol %d, Godot %s\n", hub.Version, hub.Protocol, engine.GodotVersion)
			return err
		},
		"help": func(context.Context, options, io.Writer) error {
			var o options
			flagSet(&o, "help", out).Usage()
			return nil
		},
	}
	do, ok := commands[command]
	if !ok {
		return usageError{fmt.Errorf("there is no command %q", command)}
	}
	var o options
	fs := flagSet(&o, command, errOut)
	if err := fs.Parse(args); err != nil {
		if errors.Is(err, flag.ErrHelp) {
			return err
		}
		return usageError{err}
	}
	if fs.NArg() > 0 {
		return usageError{fmt.Errorf("%q is one word too many", fs.Arg(0))}
	}
	if o.quality != "" && !slices.Contains(engine.Qualities, o.quality) {
		return usageError{fmt.Errorf("--quality is %s, not %q", strings.Join(engine.Qualities, ", "), o.quality)}
	}
	if o.graphics != "" && !slices.Contains(engine.GraphicsChoices, o.graphics) {
		return usageError{fmt.Errorf("--graphics is %s, not %q", strings.Join(engine.GraphicsChoices, " or "), o.graphics)}
	}
	if err := checkBrowserFlags(command, o); err != nil {
		return err
	}
	return do(ctx, o, out)
}

func flagSet(o *options, command string, out io.Writer) *flag.FlagSet {
	fs := flag.NewFlagSet("quarterlife "+command, flag.ContinueOnError)
	fs.SetOutput(io.Discard) // main prints errors.
	// Each command takes only the flags that it uses. The help shows all of them.
	on := func(commands ...string) bool { return command == "help" || slices.Contains(commands, command) }
	if on("", "bridge", "doctor") {
		fs.StringVar(&o.socket, "socket", "", "`path` of the TUIOS socket (default: where tuios itself looks)")
	}
	if on("") {
		fs.StringVar(&o.fixture, "fixture", "", "play a recorded `scene` instead of a live TUIOS, such as keep")
	}
	if on("", "demo") {
		fs.BoolVar(&o.windowed, "windowed", false, "play in a window instead of the whole screen")
		fs.StringVar(&o.quality, "quality", "", "`level` of detail: low, medium or high (default: as set in the game)")
		fs.StringVar(&o.graphics, "graphics", "", "`kind`: full, or plain as in a browser (default: full, and plain once the graphics card gave up)")
	}
	if on("", "demo") {
		fs.BoolVar(&o.browser, "browser", false, "play in the browser, without Godot on this machine")
	}
	if on("", "demo", "doctor") {
		fs.StringVar(&o.pack, "pack", "", "`folder` of the web pack for --browser (default: found)")
	}
	if on("", "demo", "doctor") {
		fs.StringVar(&o.godot, "godot", "", "`path` of Godot 4.8 (default: found, or downloaded once)")
	}
	if on("", "demo", "bridge", "doctor") {
		fs.BoolVar(&o.noVoice, "no-voice", false, "no speech and no microphone")
		fs.StringVar(&o.game, "game", "", "`folder` of the game's files (default: found)")
	}
	if on("bridge") {
		fs.IntVar(&o.port, "port", 0, "`number` of the port that the bridge listens on (default: any free one)")
	}
	if on("demo") {
		fs.StringVar(&o.demo.Tuios, "tuios", "", "`path` of the tuios program for the demo")
		fs.Uint64Var(&o.demo.Seed, "seed", 1, "`number` that decides what happens in the demo")
		fs.Float64Var(&o.demo.Speed, "speed", 1, "how fast the demo goes, as a `factor`")
		fs.BoolVar(&o.noGame, "no-game", false, "only run the demo and its bridge")
	}
	fs.Usage = func() {
		printUsage(out)
		fs.SetOutput(out)
		fs.PrintDefaults()
		fs.SetOutput(io.Discard)
	}
	return fs
}
