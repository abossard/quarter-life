// Command quarterlife-ctl-dev runs a Manager on a live TUIOS without the bridge and without the game, to try
// internal/manager on its own. It polls the daemon for a small world, prints what would go to the game as JSON
// lines, and reads requests from stdin: a JSON request of docs/PROTOCOL.md, or plain words that are said to the manager.
//
//	quarterlife-ctl-dev run [-socket PATH] [-config-dir DIR] [-state-dir DIR] [-runtime-dir DIR]
//	quarterlife-ctl-dev ctl VERB ...
//	quarterlife-ctl-dev mcp
package main

import (
	"bufio"
	"context"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"io"
	"net"
	"os"
	"os/signal"
	"path/filepath"
	"strings"
	"sync"
	"syscall"
	"time"

	"quarterlife/internal/manager"
)

func main() {
	args := os.Args[1:]
	if len(args) == 0 {
		args = []string{"run"}
	}
	switch args[0] {
	case "ctl":
		os.Exit(manager.RunCtl(args[1:], os.Stdin, os.Stdout, os.Stderr))
	case "mcp":
		os.Exit(manager.RunMCP(args[1:], os.Stdin, os.Stdout, os.Stderr))
	case "run":
		if err := run(args[1:]); err != nil {
			fmt.Fprintln(os.Stderr, err)
			os.Exit(1)
		}
	default:
		fmt.Fprintln(os.Stderr, "usage: quarterlife-ctl-dev run|ctl|mcp")
		os.Exit(2)
	}
}

func run(args []string) error {
	flags := flag.NewFlagSet("run", flag.ContinueOnError)
	socket := flags.String("socket", defaultSocket(), "the socket of the TUIOS daemon")
	config := flags.String("config-dir", "", "the folder of config.json")
	state := flags.String("state-dir", "", "the folder of keep.json")
	runtime := flags.String("runtime-dir", "", "the folder of the manager's socket")
	if err := flags.Parse(args); err != nil {
		return err
	}
	exe, err := os.Executable()
	if err != nil {
		return err
	}
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	d := &daemon{socket: *socket}
	if err := d.look(ctx); err != nil {
		return err
	}
	out := &printer{}
	var m *manager.Manager
	m, err = manager.Open(ctx, manager.Options{
		ConfigDir: *config, StateDir: *state, RuntimeDir: *runtime, DaemonKey: *socket, Daemon: d, Executable: exe,
		Emit:    out.print,
		Renamed: func(windows []string) { out.print(map[string]any{"type": "renamed", "windows": windows}) },
	})
	if err != nil {
		return err
	}
	d.setOwner(m)
	if err := d.look(ctx); err != nil {
		return err
	}
	m.Observe(d.World())

	lines := make(chan string)
	go func() {
		in := bufio.NewScanner(os.Stdin)
		for in.Scan() {
			lines <- in.Text()
		}
		// Without more input it goes on until a signal comes.
	}()
	tick := time.NewTicker(time.Second)
	defer tick.Stop()
	for {
		select {
		case <-ctx.Done():
			return m.Close()
		case <-tick.C:
			if d.look(ctx) == nil {
				m.Observe(d.World())
			}
		case line := <-lines:
			answer(ctx, m, out, line)
		}
	}
}

func answer(ctx context.Context, m *manager.Manager, out *printer, line string) {
	if line = strings.TrimSpace(line); line == "" {
		return
	}
	if !strings.HasPrefix(line, "{") {
		raw, _ := json.Marshal(map[string]string{"type": "say", "window": manager.Window, "text": line})
		line = string(raw)
	}
	var head struct {
		Type string `json:"type"`
	}
	if err := json.Unmarshal([]byte(line), &head); err != nil {
		out.print(map[string]any{"type": "result", "ok": false, "error": err.Error()})
		return
	}
	data, ok, err := m.Handle(ctx, head.Type, json.RawMessage(line))
	reply := map[string]any{"type": "result", "to": head.Type, "ok": ok && err == nil, "data": data}
	if err != nil {
		reply["error"] = err.Error()
	}
	out.print(reply)
}

type printer struct{ mu sync.Mutex }

func (p *printer) print(message any) {
	raw, err := json.Marshal(message)
	if err != nil {
		return
	}
	p.mu.Lock()
	defer p.mu.Unlock()
	fmt.Println(string(raw))
}

func defaultSocket() string {
	if s := os.Getenv("TUIOS_SOCKET"); s != "" {
		return s
	}
	return filepath.Join(os.Getenv("XDG_RUNTIME_DIR"), "tuios", "tuios.sock")
}

// daemon is the least that a Manager needs. It opens a connection for each call.
type daemon struct {
	socket string

	mu    sync.Mutex
	world json.RawMessage
	owner *manager.Manager // knows which session and which window is the manager's own
}

func (d *daemon) setOwner(m *manager.Manager) {
	d.mu.Lock()
	defer d.mu.Unlock()
	d.owner = m
}

func (d *daemon) Call(ctx context.Context, verb string, params, result any) error {
	dialer := net.Dialer{Timeout: 5 * time.Second}
	c, err := dialer.DialContext(ctx, "unix", d.socket)
	if err != nil {
		return fmt.Errorf("tuios: %w", err)
	}
	defer c.Close()
	stop := context.AfterFunc(ctx, func() { _ = c.Close() })
	defer stop()
	if err := json.NewEncoder(c).Encode(map[string]any{"id": 1, "verb": verb, "params": params}); err != nil {
		return fmt.Errorf("tuios: %w", err)
	}
	var reply struct {
		Result json.RawMessage
		Error  *struct{ Code, Message string }
	}
	if err := json.NewDecoder(c).Decode(&reply); err != nil {
		if errors.Is(err, io.EOF) {
			err = errors.New("the daemon closed the connection")
		}
		return fmt.Errorf("tuios: %w", err)
	}
	if reply.Error != nil {
		return fmt.Errorf("tuios: %s (%s)", reply.Error.Message, reply.Error.Code)
	}
	if result == nil {
		return nil
	}
	return json.Unmarshal(reply.Result, result)
}

func (d *daemon) World() json.RawMessage {
	d.mu.Lock()
	defer d.mu.Unlock()
	return d.world
}

func (d *daemon) QueuePrompt(ctx context.Context, session, window, text string) error {
	return d.Call(ctx, "queue-prompt", map[string]any{"session": session, "window": window, "text": text}, nil)
}

// look reads the world, with only what a manager needs of it.
func (d *daemon) look(ctx context.Context) error {
	var sessions struct {
		Sessions []struct{ ID, Name string }
	}
	if err := d.Call(ctx, "list-sessions", map[string]any{}, &sessions); err != nil {
		return err
	}
	d.mu.Lock()
	owner := d.owner
	d.mu.Unlock()
	rooms := []any{}
	for i, s := range sessions.Sessions {
		var all struct {
			Windows []struct {
				ID string `json:"window_id"`
			}
		}
		if err := d.Call(ctx, "list-windows", map[string]any{"session": s.Name}, &all); err != nil {
			continue // It is gone since.
		}
		ids := []string{}
		for _, w := range all.Windows {
			ids = append(ids, w.ID)
		}
		if owner != nil && owner.OwnSession(s.Name, ids) {
			continue
		}
		var list struct {
			Agents []struct {
				WindowID  string `json:"window_id"`
				Harness   string `json:"harness_id"`
				BlockedBy string `json:"blocked_by"`
				NeedsYou  bool   `json:"needs_you"`
				Name      string
				State     string
				Message   string
				StateAt   int64 `json:"agent_state_at"`
			}
		}
		if err := d.Call(ctx, "list-agents", map[string]any{"session": s.Name}, &list); err != nil {
			continue
		}
		windows := []any{}
		for _, a := range list.Agents {
			if owner != nil && owner.OwnWindow(a.WindowID) {
				continue
			}
			windows = append(windows, map[string]any{"id": a.WindowID, "session": s.ID, "title": a.Name, "agent": map[string]any{
				"name": a.Name, "harness": a.Harness, "state": a.State, "message": a.Message, "blocked_by": a.BlockedBy, "needs_you": a.NeedsYou, "state_since": a.StateAt / 1e6,
			}})
		}
		rooms = append(rooms, map[string]any{"id": s.ID, "name": s.Name, "label": s.Name, "rank": i, "windows": windows})
	}
	raw, err := json.Marshal(map[string]any{"type": "world", "sessions": rooms})
	if err != nil {
		return err
	}
	d.mu.Lock()
	defer d.mu.Unlock()
	d.world = raw
	return nil
}
