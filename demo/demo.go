// Package demo runs a private TUIOS with a crew of scripted agents in it. Nothing in it uses a model or the
// network, and it never touches the TUIOS of the user.
package demo

import (
	"cmp"
	"context"
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"slices"
	"strconv"
	"strings"
	"time"

	"quarterlife/internal/tuios"
)

const (
	cols, rows   = 120, 36
	startTimeout = 20 * time.Second
	stopTimeout  = 5 * time.Second
	// maxSocketPath is the longest path that every system takes for a socket.
	maxSocketPath = 100
)

// Options says how to run the demo.
type Options struct {
	// Tuios is the tuios program. Empty looks it up on PATH.
	Tuios string
	// Seed decides what happens when. The same seed plays the same show.
	Seed uint64
	// Speed is how fast the show runs. 0 means 1, the normal speed.
	Speed float64
}

// Demo is a running demo.
type Demo struct {
	// Socket is where its daemon listens.
	Socket string

	dir    string
	git    bool // Without git nobody has a branch, and the rooms of the branches are not there.
	daemon *exec.Cmd
	done   chan struct{}
}

// room is one session of the demo.
type room struct {
	name, label, space, accent string
	bays                       []string
	machines                   []corner // by their name in machines
	shell                      int      // the workspace of a plain shell, or 0
	workshop                   int      // the workspace of the shell in which the crew runs things, or 0
	files                      map[string]string
	todo                       string // a card that nobody takes
}

type corner struct {
	name string
	bay  int
}

var rooms = []room{
	{name: "drawbridge", label: "Drawbridge API", space: "gatehouse", accent: "#4fc3f7", bays: []string{"build", "ops"}, machines: []corner{{"gatewatch", 2}}, shell: 2, workshop: 2, todo: "Oil the hinges before the first frost",
		files: map[string]string{"README.md": "# Drawbridge\n\nOpens the gate when the right person knocks.\n", "hoist/retry.go": "package hoist\n"}},
	{name: "portcullis", label: "Portcullis UI", space: "gatehouse", accent: "#ab47bc", bays: []string{"studio"}, machines: []corner{{"loom", 1}}, todo: "Ask for a font that knows the letter thorn",
		files: map[string]string{"README.md": "# Portcullis\n\nWhat visitors see before the gate opens.\n"}},
	{name: "moat", label: "Moat Infrastructure", space: "gatehouse", accent: "#26a69a", bays: []string{"release", "water"}, machines: []corner{{"tidegauge", 2}}, todo: "Count the eels",
		files: map[string]string{"README.md": "# Moat\n\nKeeps the network wet and the visitors dry.\n"}},
	{name: "scriptorium", label: "Scriptorium", space: "tower", accent: "#ffb74d", bays: []string{"desk"}, shell: 1, todo: "Find out who wrote page nine",
		files: map[string]string{"README.md": "# Scriptorium\n\nEverything the others forgot to write down.\n"}},
	{name: "observatory", label: "Observatory Research", space: "tower", accent: "#7986cb", bays: []string{"night shift"}, machines: []corner{{"orrery", 1}}, todo: "Return the borrowed telescope",
		files: map[string]string{"README.md": "# Observatory\n\nWe look at things that are far away, and at queues.\n"}},
}

const config = `# Written by quarterlife for its demo. It is deleted when the demo ends.

[agents.approvals]
enabled = ["claude-code"]
hold_seconds = 900

# The crew reads its mail on its own.
[agents.mail]
wake = false
`

// Program finds the tuios program that the demo would run.
func Program(o Options) (string, error) {
	if runtime.GOOS == "windows" {
		return "", errors.New("the demo does not run on Windows yet; run quarterlife next to a TUIOS of your own")
	}
	path, err := exec.LookPath(cmp.Or(o.Tuios, "tuios"))
	if err != nil {
		return "", fmt.Errorf("the demo needs the tuios program: %w", err)
	}
	return path, nil
}

// Start starts the daemon and fills it. Stop ends it and removes everything again.
func Start(ctx context.Context, o Options) (running *Demo, err error) {
	program, err := Program(o)
	if err != nil {
		return nil, err
	}
	dir, err := workDir()
	if err != nil {
		return nil, err
	}
	_, noGit := exec.LookPath("git")
	d := &Demo{dir: dir, git: noGit == nil, Socket: filepath.Join(dir, "run", "tuios", "tuios.sock"), done: make(chan struct{})}
	defer func() {
		if err != nil {
			err = errors.Join(err, d.Stop())
		}
	}()
	if err := d.prepare(ctx, o); err != nil {
		return nil, err
	}
	if err := d.startDaemon(ctx, program, o); err != nil {
		return nil, err
	}
	client := tuios.New(d.Socket)
	defer client.Close()
	for _, r := range rooms {
		if err := d.furnish(ctx, client, r); err != nil {
			return nil, fmt.Errorf("room %s: %w", r.name, err)
		}
	}
	if d.git {
		if err := d.branchOut(ctx, client); err != nil {
			return nil, fmt.Errorf("the rooms of the branches: %w", err)
		}
	}
	return d, nil
}

// Folders are where the manager of the demo keeps their things. They are gone with the demo, and the person's own are not touched.
func (d *Demo) Folders() (config, state, run string) {
	return filepath.Join(d.dir, "config", "quarterlife"), filepath.Join(d.dir, "state", "quarterlife"), filepath.Join(d.dir, "run", "quarterlife")
}

func workDir() (string, error) {
	dir, err := os.MkdirTemp("", "quarterlife-")
	if err != nil {
		return "", err
	}
	if len(filepath.Join(dir, "run", "tuios", "tuios.sock")) <= maxSocketPath {
		return dir, nil
	}
	if err := os.Remove(dir); err != nil {
		return "", err
	}
	return os.MkdirTemp("/tmp", "quarterlife-")
}

func (d *Demo) prepare(ctx context.Context, o Options) error {
	for _, sub := range []string{"run", "config/tuios", "config/quarterlife", "data", "state", "cache", "home/.claude", "home/.codex", "bin"} {
		if err := os.MkdirAll(filepath.Join(d.dir, filepath.FromSlash(sub)), 0o700); err != nil {
			return err
		}
	}
	files := map[string]string{
		"config/tuios/config.toml":       config,
		"config/quarterlife/config.json": managerConfig,
		"home/.gitconfig":                gitConfig,
		"home/.profile":                  "PS1='keep:\\W\\$ '\n",
		"home/.bashrc":                   "PS1='\\[\\e[38;5;214m\\]keep\\[\\e[0m\\]:\\W\\$ '\n",
		"home/.zshrc":                    "PROMPT='%F{214}keep%f:%1~%% '\n",
	}
	for _, r := range rooms {
		for name, body := range r.files {
			files["home/"+r.name+"/"+name] = body
		}
		if r.workshop != 0 {
			files["home/"+r.name+"/check.sh"] = checkScript
		}
	}
	for name, body := range files {
		path := filepath.Join(d.dir, filepath.FromSlash(name))
		if err := os.MkdirAll(filepath.Dir(path), 0o700); err != nil {
			return err
		}
		if err := os.WriteFile(path, []byte(body), 0o600); err != nil {
			return err
		}
	}
	// tuios knows an agent by the name of its program, so this one goes by all of these names.
	self, err := os.Executable()
	if err != nil {
		return err
	}
	for _, name := range programs {
		if err := os.Symlink(self, filepath.Join(d.dir, "bin", name)); err != nil {
			return err
		}
	}
	for name := range machines {
		if err := os.Symlink(self, filepath.Join(d.dir, "bin", name)); err != nil {
			return err
		}
	}
	if d.git {
		return d.startRepos(ctx, o)
	}
	return nil
}

// programs are the names of the programs that the crew pretends to be, by harness.
var programs = map[string]string{claude: "claude", codex: "codex", gemini: "gemini", opencode: "opencode"}

// environ is what the daemon and all of its panes see: folders of their own, and nothing of the user's TUIOS.
func (d *Demo) environ(o Options) []string {
	own := map[string]string{
		"XDG_RUNTIME_DIR": "run", "XDG_CONFIG_HOME": "config", "XDG_DATA_HOME": "data", "XDG_STATE_HOME": "state",
		"XDG_CACHE_HOME": "cache", "HOME": "home", "CLAUDE_CONFIG_DIR": "home/.claude", "CODEX_HOME": "home/.codex", "ZDOTDIR": "home",
	}
	env := slices.DeleteFunc(os.Environ(), func(kv string) bool {
		name, _, _ := strings.Cut(kv, "=")
		return own[name] != "" || strings.HasPrefix(name, "TUIOS") || strings.HasPrefix(name, "QUARTERLIFE") || strings.HasPrefix(name, "GIT_") ||
			name == "TMUX" || name == "TMUX_PANE" || name == "PATH"
	})
	for name, sub := range own {
		env = append(env, name+"="+filepath.Join(d.dir, filepath.FromSlash(sub)))
	}
	pace := 1.0
	if o.Speed > 0 {
		pace = 1 / o.Speed
	}
	// The stand-ins come first, so nothing in the demo ever starts a real agent.
	env = append(env, "PATH="+filepath.Join(d.dir, "bin")+string(os.PathListSeparator)+os.Getenv("PATH"), "GIT_CONFIG_NOSYSTEM=1")
	return append(env, envSeed+"="+strconv.FormatUint(o.Seed, 10), envPace+"="+strconv.FormatFloat(pace, 'f', -1, 64))
}

func (d *Demo) startDaemon(ctx context.Context, program string, o Options) error {
	log, err := os.Create(filepath.Join(d.dir, "daemon.log"))
	if err != nil {
		return err
	}
	defer log.Close()
	d.daemon = exec.Command(program, "daemon", "--no-restore")
	d.daemon.Env = d.environ(o)
	d.daemon.Dir = filepath.Join(d.dir, "home")
	d.daemon.Stdout, d.daemon.Stderr = log, log
	detach(d.daemon) // Ctrl+C goes to quarterlife, which then ends the daemon in order.
	if err := d.daemon.Start(); err != nil {
		d.daemon = nil
		return fmt.Errorf("the TUIOS daemon of the demo did not start: %w", err)
	}
	go func() {
		_ = d.daemon.Wait()
		close(d.done)
	}()
	deadline := time.After(startTimeout)
	for !tuios.Alive(d.Socket) {
		select {
		case <-ctx.Done():
			return ctx.Err()
		case <-d.done:
			return fmt.Errorf("the TUIOS daemon of the demo ended at once: %s", d.lastWords())
		case <-deadline:
			return fmt.Errorf("the TUIOS daemon of the demo did not answer within %s", startTimeout)
		case <-time.After(50 * time.Millisecond):
		}
	}
	return nil
}

func (d *Demo) lastWords() string {
	f, err := os.Open(filepath.Join(d.dir, "daemon.log"))
	if err != nil {
		return "no output"
	}
	defer f.Close()
	b, _ := io.ReadAll(io.LimitReader(f, 2000))
	return cmp.Or(strings.TrimSpace(string(b)), "no output")
}

func (d *Demo) furnish(ctx context.Context, c *tuios.Client, r room) error {
	home := filepath.Join(d.dir, "home", r.name)
	call := func(verb string, p tuios.Params) error {
		p["session"] = r.name
		return c.Call(ctx, verb, p, nil)
	}
	if err := c.Call(ctx, "new-session", tuios.Params{"name": r.name, "space": r.space, "cwd": home, "width": cols, "height": rows, "window": false}, nil); err != nil {
		return err
	}
	if err := call("set-session-name", tuios.Params{"name": r.label}); err != nil {
		return err
	}
	if err := call("set-session-accent", tuios.Params{"accent": r.accent}); err != nil {
		return err
	}
	for i, name := range r.bays {
		if err := call("set-workspace-name", tuios.Params{"workspace": i + 1, "name": name}); err != nil {
			return err
		}
	}
	open := func(name string, bay int, command ...string) error {
		p := tuios.Params{"name": name, "cwd": home, "workspace": bay, "focus": false}
		if len(command) > 0 {
			p["command"] = command
		}
		return call("new-window", p)
	}
	for _, m := range crew {
		if m.session != r.name || m.hired {
			continue
		}
		if err := open(m.name, m.space, d.command(&m)...); err != nil {
			return err
		}
	}
	for _, m := range r.machines {
		if err := open(m.name, m.bay, filepath.Join(d.dir, "bin", m.name)); err != nil {
			return err
		}
	}
	if r.workshop != 0 {
		if err := open(workshop, r.workshop); err != nil {
			return err
		}
	}
	if r.shell != 0 {
		if err := open("shell", r.shell); err != nil {
			return err
		}
	}
	return call("add-task", tuios.Params{"title": r.todo})
}

// command is what a member of the crew runs as.
func (d *Demo) command(m *member) []string {
	return []string{filepath.Join(d.dir, "bin", programs[m.harness]), playFlag, m.name}
}

// Stop ends the daemon and with it the crew, and deletes the folder of the demo.
func (d *Demo) Stop() error {
	if d.daemon != nil {
		if err := terminate(d.daemon.Process); err != nil && !errors.Is(err, os.ErrProcessDone) {
			_ = d.daemon.Process.Kill()
		}
		select {
		case <-d.done:
		case <-time.After(stopTimeout):
			_ = d.daemon.Process.Kill()
			<-d.done
		}
		d.daemon = nil
	}
	// A member of the crew that is just writing its record can put a file back.
	var err error
	for range 20 {
		if err = os.RemoveAll(d.dir); err == nil {
			return nil
		}
		time.Sleep(50 * time.Millisecond)
	}
	return err
}
