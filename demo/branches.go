package demo

import (
	"cmp"
	"context"
	"fmt"
	"path/filepath"
	"time"

	"quarterlife/internal/tuios"
)

const managerConfig = `{"manager": {"mode": "builtin"}}
`

const gitConfig = `[user]
	name = The keep
	email = keep@demo.invalid
[commit]
	gpgsign = false
[gc]
	auto = 0
`

// checkScript is what the crew runs in the workshop. It takes a while, and one of its answers is bad.
const checkScript = `#!/bin/sh
# Checks one part of the drawbridge.
echo "checking the $1"
sleep 2
case "$1" in
bell) echo "FAIL  bell: rang twice, want once" >&2; exit 1 ;;
*) echo "ok    $1" ;;
esac
`

// fanPrompt goes to both runners of the race.
const fanPrompt = "Make the queue twice as fast. Only the better one of you is merged."

// startRepos makes a repository of every room.
func (d *Demo) startRepos(ctx context.Context, o Options) error {
	env := d.environ(o)
	for _, r := range rooms {
		dir := filepath.Join(d.dir, "home", r.name)
		for _, args := range [][]string{{"init", "-q"}, {"symbolic-ref", "HEAD", "refs/heads/main"}, {"add", "-A"}, {"commit", "-qm", "The first stone"}} {
			if out, err := git(ctx, dir, env, args...); err != nil {
				return fmt.Errorf("git %s in %s: %w: %s", args[0], r.name, err, out)
			}
		}
	}
	return nil
}

// branchOut opens the rooms that work on a branch: one with a change of its own, and two that race for the same prize.
func (d *Demo) branchOut(ctx context.Context, c *tuios.Client) error {
	repo := func(name string) string { return filepath.Join(d.dir, "home", name) }
	ringer := memberNamed("bellringer")
	var bell struct {
		Session string `json:"session"`
		Window  string `json:"window_id"`
	}
	if err := c.Call(ctx, "new-worktree", tuios.Params{"repo": repo("drawbridge"), "branch": "feat/night-bell", "base": "main", "name": ringer.session, "command": d.command(ringer)}, &bell); err != nil {
		return err
	}
	if err := name(ctx, c, bell.Session, bell.Window, ringer, "Night Bell", "gatehouse", "#ef5350"); err != nil {
		return err
	}
	swift, steady := memberNamed("swift"), memberNamed("steady")
	start := func(m *member) string { return programs[m.harness] + " " + playFlag + " " + m.name }
	var race struct {
		Sessions []struct {
			Session string `json:"session"`
			Window  string `json:"window_id"`
		} `json:"sessions"`
	}
	if err := c.Call(ctx, "fan", tuios.Params{"repo": repo("observatory"), "base": "main", "name": "faster-queue", "prompt": fanPrompt, "count": 2, "agents": []string{start(swift), start(steady)}}, &race); err != nil {
		return err
	}
	for i, m := range []*member{swift, steady} {
		if i >= len(race.Sessions) {
			break
		}
		s := race.Sessions[i]
		if err := name(ctx, c, s.Session, s.Window, m, []string{"Faster Queue, first try", "Faster Queue, second try"}[i], "tower", []string{"#66bb6a", "#d4e157"}[i]); err != nil {
			return err
		}
	}
	return nil
}

func name(ctx context.Context, c *tuios.Client, session, window string, m *member, label, space, accent string) error {
	return cmp.Or(
		c.Call(ctx, "set-window", tuios.Params{"session": session, "window": window, "name": m.name}, nil),
		c.Call(ctx, "set-session-name", tuios.Params{"session": session, "name": label}, nil),
		c.Call(ctx, "set-session-space", tuios.Params{"session": session, "space": space}, nil),
		c.Call(ctx, "set-session-accent", tuios.Params{"session": session, "accent": accent}, nil),
		c.Call(ctx, "set-workspace-name", tuios.Params{"session": session, "workspace": 1, "name": m.name + "'s corner"}, nil),
	)
}

// Past says how long somebody has been here already, and how long they had nothing to do. A demo has no days to wait
// until people have a past, so it is made up. Nothing else of the demo is dated back.
func (d *Demo) Past(agent string) (worked, rested time.Duration) {
	if m := memberNamed(agent); m != nil {
		return m.worked, m.rested
	}
	return 0, 0
}
