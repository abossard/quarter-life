//go:build !windows

package demo

import (
	"bytes"
	"context"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"syscall"
	"testing"
	"time"
)

// This program is the crew and the guard too, and with DEMO_OWNER a quarterlife that somebody kills.
func TestMain(m *testing.M) {
	if name := ActorName(); name != "" {
		if RunActor(name) != nil {
			os.Exit(1)
		}
		return
	}
	if tuios := os.Getenv("DEMO_OWNER"); tuios != "" {
		_, _ = Start(context.Background(), Options{Tuios: tuios})
		return
	}
	os.Exit(m.Run())
}

// owner is a quarterlife with a demo whose TUIOS never answers, so that it goes on waiting for it.
func owner(t *testing.T, script string) (kill func(), daemon int, dir string) {
	t.Helper()
	tmp := t.TempDir()
	tuios, report := filepath.Join(tmp, "tuios"), filepath.Join(tmp, "report")
	if err := os.WriteFile(tuios, []byte("#!/bin/sh\necho \"$$ $HOME\" > "+report+".new && mv "+report+".new "+report+"\n"+script+"\n"), 0o700); err != nil {
		t.Fatal(err)
	}
	cmd := exec.Command(os.Args[0])
	cmd.Env = append(os.Environ(), "DEMO_OWNER="+tuios)
	if err := cmd.Start(); err != nil {
		t.Fatal(err)
	}
	kill = func() { _ = cmd.Process.Kill(); _ = cmd.Wait() }
	t.Cleanup(kill)
	var said []byte
	if !within(30*time.Second, func() bool { said, _ = os.ReadFile(report); return len(said) > 0 }) {
		t.Fatal("the daemon of the demo never started")
	}
	pid, home, _ := strings.Cut(strings.TrimSpace(string(said)), " ")
	daemon, err := strconv.Atoi(pid)
	if err != nil {
		t.Fatalf("%q: %v", said, err)
	}
	t.Cleanup(func() { _ = syscall.Kill(daemon, syscall.SIGKILL) })
	return kill, daemon, filepath.Dir(home)
}

func within(d time.Duration, done func() bool) bool {
	for end := time.Now().Add(d); !done(); time.Sleep(50 * time.Millisecond) {
		if time.Now().After(end) {
			return false
		}
	}
	return true
}

// runs says whether a process is there and is more than a dead one that nobody has asked for.
func runs(pid int) bool {
	if syscall.Kill(pid, 0) != nil {
		return false
	}
	out, err := exec.Command("ps", "-o", "stat=", "-p", strconv.Itoa(pid)).Output()
	return err == nil && !bytes.HasPrefix(bytes.TrimSpace(out), []byte("Z"))
}

// Nobody of the demo stays when quarterlife is killed, also not a daemon that will not hear.
func TestNothingSurvivesTheOwner(t *testing.T) {
	for name, script := range map[string]string{
		"a good daemon": "exec sleep 600", "a deaf daemon": "trap '' TERM\nwhile :; do sleep 1; done",
	} {
		t.Run(name, func(t *testing.T) {
			t.Parallel()
			kill, daemon, dir := owner(t, script)
			kill()
			if !within(stopTimeout+20*time.Second, func() bool { _, err := os.Stat(dir); return !runs(daemon) && os.IsNotExist(err) }) {
				_, err := os.Stat(dir)
				t.Errorf("the daemon runs: %v, its folder: %v", runs(daemon), err)
				_ = os.RemoveAll(dir)
			}
		})
	}
}

// The guard deletes the folder that it stands in, so it does nothing in one that no demo made.
func TestTheGuardLeavesOtherFoldersAlone(t *testing.T) {
	dir := t.TempDir()
	mine := filepath.Join(dir, "mine")
	if err := os.WriteFile(mine, nil, 0o600); err != nil {
		t.Fatal(err)
	}
	cmd := exec.Command(os.Args[0], "tuios")
	cmd.Args[0], cmd.Dir = guardName, dir
	err := cmd.Run() // Nobody holds the other end of its input.
	if _, gone := os.Stat(mine); err == nil || gone != nil {
		t.Errorf("it ended with %v, and the file of somebody else: %v", err, gone)
	}
}

// The game ends with the demo too, unless it ended before: its number may be that of somebody else by then.
func TestTheGuardEndsTheGame(t *testing.T) {
	tuios := filepath.Join(t.TempDir(), "tuios")
	if err := os.WriteFile(tuios, []byte("#!/bin/sh\nexec sleep 600\n"), 0o700); err != nil {
		t.Fatal(err)
	}
	for _, over := range []bool{false, true} {
		game := exec.Command("sleep", "600")
		if err := game.Start(); err != nil {
			t.Fatal(err)
		}
		ended := make(chan struct{})
		go func() { _ = game.Wait(); close(ended) }()
		dir, err := workDir()
		if err != nil {
			t.Fatal(err)
		}
		d := &Demo{dir: dir, done: make(chan struct{})}
		if err := d.startGuard(tuios, Options{}); err != nil {
			t.Fatal(err)
		}
		d.Watch(game.Process.Pid)
		if over {
			d.Watch(0)
		}
		if err := d.Stop(); err != nil {
			t.Error(err)
		}
		if _, err := os.Stat(dir); !os.IsNotExist(err) {
			t.Errorf("the folder stays: %v", err)
		}
		select {
		case <-ended:
			if over {
				t.Error("the guard ended a process that was not the game any more")
			}
		case <-time.After(time.Second):
			if !over {
				t.Error("the game goes on")
			}
		}
		_ = game.Process.Kill()
		<-ended
	}
}
