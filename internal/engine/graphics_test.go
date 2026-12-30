package engine

import (
	"errors"
	"io"
	"strings"
	"testing"
	"time"
)

func TestWhatCountsAsBlind(t *testing.T) {
	late := "ERROR: " + lateLine + "\n   at: wait (drivers/metal/rendering_device_driver_metal3.cpp:58)\n"
	for name, c := range map[string]struct {
		said  string
		step  time.Duration // between two writes
		blind bool
	}{
		"none comes any more":       {strings.Repeat(late, lateEnough), time.Second, true},
		"some were late":            {strings.Repeat(late, lateEnough-1), time.Second, false},
		"one is late now and then":  {strings.Repeat(late, 40), 4 * time.Second, false},
		"the device is lost":        {"ERROR: " + lostLine + ". This could be due to a driver issue\n", 0, true},
		"in colours":                {"\x1b[1;31mERROR:\x1b[0;91m " + lostLine + ".\x1b[0m\n", 0, true},
		"somebody writes about it":  {strings.Repeat("They said ERROR: "+lateLine+"\n"+lateLine+"\n"+lostLine+"\n", 40), 0, false},
		"a line that never ends":    {strings.Repeat("x", 1<<20), 0, false},
		"other errors, one by one":  {strings.Repeat("ERROR: Parameter \"fd\" is null.\n", 100), 0, false},
		"with the ends of Windows":  {"ERROR: " + lostLine + ".\r\n", 0, true},
		"an error about both words": {strings.Repeat("ERROR: "+lateLine+" of the garden\n", 40), 0, false},
	} {
		now, blind := time.Unix(0, 0), false
		e := &eye{out: io.Discard, now: func() time.Time { return now }, blind: func() { blind = true }}
		for part := range strings.SplitAfterSeq(c.said, "\n") {
			// In pieces, as it comes through a pipe.
			_, _ = e.Write([]byte(part[:len(part)/2]))
			_, _ = e.Write([]byte(part[len(part)/2:]))
			if strings.HasPrefix(part, "ERROR") {
				now = now.Add(c.step)
			}
		}
		if blind != c.blind {
			t.Errorf("%s: blind is %t", name, blind)
		}
	}
}

func TestABlindGameIsEnded(t *testing.T) {
	godot := script(t, `i=0; while [ $i -lt 12 ]; do echo "ERROR: `+lateLine+`" >&2; i=$((i+1)); done; exec sleep 60`)
	began := time.Now()
	if err := (Launch{Godot: godot, Game: "/g", Log: io.Discard}).RunSeeing(t.Context()); !errors.Is(err, ErrBlind) {
		t.Error(err)
	}
	if took := time.Since(began); took > 20*time.Second {
		t.Errorf("it took %s", took)
	}
	if err := (Launch{Godot: script(t, "exit 3"), Game: "/g", Log: io.Discard}).RunSeeing(t.Context()); err == nil || errors.Is(err, ErrBlind) {
		t.Error("another end:", err)
	}
}

func TestTheChoiceIsKept(t *testing.T) {
	t.Setenv("XDG_CACHE_HOME", t.TempDir())
	if _, ok := WasBlind(); ok {
		t.Error("blind from the start")
	}
	if err := errors.Join(SetBlind(true), SetBlind(true)); err != nil {
		t.Fatal(err)
	}
	if since, ok := WasBlind(); !ok || !strings.Contains(since, " 20") {
		t.Errorf("%q %t", since, ok)
	}
	if err := errors.Join(SetBlind(false), SetBlind(false)); err != nil {
		t.Fatal(err)
	}
	if _, ok := WasBlind(); ok {
		t.Error("still blind")
	}
}
