package web

import (
	"fmt"
	"net"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"

	"quarterlife/internal/hub"
)

func portOf(l net.Listener) int { return l.Addr().(*net.TCPAddr).Port }

func TestThePortStays(t *testing.T) {
	dir := filepath.Join(t.TempDir(), "cache")
	var said strings.Builder
	open := func() (net.Listener, func()) {
		t.Helper()
		l, leave, err := Listen(dir, func(text string) { said.WriteString(text + "\n") })
		if err != nil {
			t.Fatal(err)
		}
		return l, leave
	}
	l, leave := open()
	first := portOf(l)
	if first < firstPort || first > lastPort || l.Addr().(*net.TCPAddr).IP.String() != "127.0.0.1" {
		t.Errorf("listens on %s", l.Addr())
	}

	// The demo beside the real one: both have a port that they keep.
	l2, leave2 := open()
	second := portOf(l2)
	for range 2 {
		_, _ = l.Close(), l2.Close()
		leave()
		leave2()
		l, leave = open()
		l2, leave2 = open()
		if portOf(l) != first || portOf(l2) != second || first == second {
			t.Errorf("ports %d and %d, after %d and %d", portOf(l), portOf(l2), first, second)
		}
	}
	if said.Len() > 0 {
		t.Errorf("there was nothing to say: %s", said.String())
	}
	_, _ = l.Close(), l2.Close()
	leave()
	leave2()

	// Somebody else sits there. For the browser that is our page, so it is left for good, and the person hears it.
	thief, err := hub.Listen(first)
	if err != nil {
		t.Skip("the port is gone")
	}
	l, leave = open()
	if portOf(l) != second {
		t.Errorf("port %d, not %d", portOf(l), second)
	}
	if !strings.Contains(said.String(), fmt.Sprint("http://127.0.0.1:", first)) || !strings.Contains(said.String(), "microphone") {
		t.Errorf("the person hears %q", said.String())
	}
	_, _ = l.Close(), thief.Close()
	leave()
	if l, leave = open(); portOf(l) != second || slices.Contains(readPorts(dir), first) {
		t.Errorf("port %d of %v", portOf(l), readPorts(dir))
	}
	_ = l.Close()
	leave()

	for _, junk := range []string{"", "[]", "[22, 80, 70000, -1]", "{", `["x"]`} {
		if err := os.WriteFile(filepath.Join(dir, portList), []byte(junk), 0o600); err != nil {
			t.Fatal(err)
		}
		l, leave = open()
		if p := portOf(l); p < firstPort || p > lastPort {
			t.Errorf("with %q it listens on %d", junk, p)
		}
		_ = l.Close()
		leave()
	}
}

func TestWithoutAFolderForThePort(t *testing.T) {
	file := filepath.Join(t.TempDir(), "file")
	if err := os.WriteFile(file, nil, 0o600); err != nil {
		t.Fatal(err)
	}
	said := ""
	l, leave, err := Listen(filepath.Join(file, "cache"), func(text string) { said = text })
	if err != nil || !strings.Contains(said, "cannot be remembered") {
		t.Fatalf("%v, %q", err, said)
	}
	_ = l.Close()
	leave()
}

func TestTheKeyIsOnNoOpenCommandLine(t *testing.T) {
	const address = "http://127.0.0.1:23456/#THEKEY"
	args, in, err := opener("darwin", address)
	if err != nil || strings.Contains(strings.Join(args, " "), "THEKEY") || in != "open location \""+address+"\"\n" {
		t.Errorf("%q, %q, %v", args, in, err)
	}
	for _, system := range []string{"linux", "windows"} {
		if args, _, err := opener(system, address); err != nil || args[len(args)-1] != address {
			t.Errorf("%s: %q, %v", system, args, err)
		}
	}
	if _, _, err := opener("plan9", address); err == nil {
		t.Error("nobody knows how to do that on plan9")
	}
}

func TestOpenSaysWhenItCannot(t *testing.T) {
	t.Setenv("SSH_CONNECTION", "10.0.0.1 1 10.0.0.2 22")
	t.Setenv("DISPLAY", ":0")
	if err := Open("http://127.0.0.1:1/"); err == nil {
		t.Error("a browser on the other machine")
	}
}
