//go:build unix

package manager

import (
	"encoding/json"
	"os"
	"path/filepath"
	"syscall"
	"testing"
	"time"
)

// A pipe in the folder or in the place of the state must not make the bridge wait for ever.
func TestPipesDoNotHang(t *testing.T) {
	b := newBench(t, builtinConfig)
	dir := filepath.Join(b.dirs.StateDir, "manager")
	if err := os.MkdirAll(dir, 0o700); err != nil {
		t.Fatal(err)
	}
	for _, name := range []string{"mcp.json", "CLAUDE.md"} {
		if err := syscall.Mkfifo(filepath.Join(dir, name), 0o600); err != nil {
			t.Skip(err)
		}
	}
	if _, _, err := b.Handle(t.Context(), "manager_set", json.RawMessage(`{"manager":{"mode":"agent","harness":"claude-code"}}`)); err != nil {
		t.Fatal(err)
	}
	waitFor(t, "a hire", func() bool { return b.daemon.count("start-agent") == 1 })
	done := make(chan error)
	go func() { done <- b.Close() }()
	select {
	case err := <-done:
		if err != nil {
			t.Error(err)
		}
	case <-time.After(10 * time.Second):
		t.Fatal("Close hangs")
	}
}

// Only a file that was read and makes no sense is broken. While it cannot be read, nothing is put aside or overwritten.
func TestUnreadableStateIsNotBroken(t *testing.T) {
	dir := t.TempDir()
	f := stateFile{path: filepath.Join(dir, "keep.json"), daemon: "a"}
	if _, err := f.save(t.Context(), json.RawMessage(`{"people":{"w":{"display_name":"Grace Hopper","by":"person","locked":true}}}`)); err != nil {
		t.Fatal(err)
	}
	var old syscall.Rlimit
	if err := syscall.Getrlimit(syscall.RLIMIT_NOFILE, &old); err != nil {
		t.Skip(err)
	}
	low := old
	low.Cur = 64
	if err := syscall.Setrlimit(syscall.RLIMIT_NOFILE, &low); err != nil {
		t.Skip(err)
	}
	// All files that the process may open are taken.
	var held []*os.File
	for {
		h, err := os.Open(os.DevNull)
		if err != nil {
			break
		}
		held = append(held, h)
	}
	st, note, loadErr := f.load()
	held[0].Close() // One is free for the lock.
	other := f
	other.daemon = "b"
	saveNote, saveErr := other.save(t.Context(), json.RawMessage(`{"people":{}}`))
	for _, h := range held[1:] {
		h.Close()
	}
	if err := syscall.Setrlimit(syscall.RLIMIT_NOFILE, &old); err != nil {
		t.Fatal(err)
	}
	if loadErr == nil || st != nil || note != "" || saveErr == nil || saveNote != "" {
		t.Errorf("load gave %+v %q %v, save %q %v", st, note, loadErr, saveNote, saveErr)
	}
	if st, _, err := f.load(); err != nil || st.People["w"] == nil {
		t.Errorf("the names are gone: %v", err)
	}
	if aside, _ := filepath.Glob(f.path + ".broken-*"); len(aside) > 0 {
		t.Errorf("put aside: %v", aside)
	}
}
