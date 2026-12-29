package manager

import (
	"encoding/json"
	"fmt"
	"path/filepath"
	"strings"
	"testing"
	"testing/synctest"
	"time"
)

// Two bridges on one daemon meet at the saved state, also when each has a runtime folder of its own.
func TestTwoRuntimeFoldersAreOneKeep(t *testing.T) {
	b := newBench(t, builtinConfig)
	b.in("s1", "")
	g := &game{wait: func() {}}
	o := b.dirs
	o.RuntimeDir, o.Emit = t.TempDir(), g.emit
	second, err := open(t.Context(), o, normalPace, false)
	if err != nil {
		t.Fatal(err)
	}
	second.Observe(json.RawMessage(testWorld))
	b.must("name", `{"person":"builder","display_name":"Ada Lockfile"}`)
	if _, _, err := second.Handle(t.Context(), "name_set", []byte(`{"window":"11111111-aaaa","display_name":"Grace Greenbar","locked":true}`)); err != nil {
		t.Fatal(err)
	}
	if err := second.Close(); err != nil {
		t.Fatal(err)
	}
	if err := b.Close(); err != nil {
		t.Fatal(err)
	}
	saved := content(b.state.path)
	if !strings.Contains(saved, "Ada Lockfile") || strings.Contains(saved, "Grace Greenbar") {
		t.Errorf("the guest wrote the state: %s", saved)
	}
	contains(t, last[Notice](t, g).Text, "not saved")

	// Once the first is gone the next one keeps the state again.
	b.open()
	if b.guest || b.name("22222222-aaaa").Display != "Ada Lockfile" {
		t.Error("the state stays with a bridge that ended")
	}
}

// A bridge that runs in a pane of the daemon keeps names and faces, and hires nobody, whatever the config says.
func TestNoHire(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		b := newBench(t, agentConfig)
		if err := b.Close(); err != nil {
			t.Fatal(err)
		}
		starts := len(b.daemon.starts)
		b.dirs.NoHire = "It runs inside a pane."
		b.open()
		pass(10 * time.Minute)
		if len(b.daemon.starts) != starts {
			t.Errorf("%d starts", len(b.daemon.starts)-starts)
		}
		if s := b.Status(); s.State != "errored" || s.Detail != b.dirs.NoHire {
			t.Errorf("%+v", s)
		}
		b.must("name", `{"person":"builder","display_name":"Ada Lockfile"}`)
		if err := b.Close(); err != nil {
			t.Fatal(err)
		}
		contains(t, content(b.state.path), "Ada Lockfile")
	})
}

func TestFacesAreKept(t *testing.T) {
	b := newBench(t, builtinConfig)
	b.KeepFace("nobody", Face{Avatar: "x"})
	if _, ok := b.FaceOf("nobody"); ok {
		t.Error("a face without a person is kept")
	}
	if n := b.NameOf(Person{Window: "22222222-aaaa", Session: "s1", SessionName: "api", Real: "builder"}); n.Display == "" {
		t.Fatal("the builder has no name")
	}
	want := Face{Avatar: "field_medic", Voice: 217}
	b.KeepFace("22222222-aaaa", want)
	if err := b.Close(); err != nil {
		t.Fatal(err)
	}
	b.open()
	if f, ok := b.FaceOf("22222222-aaaa"); !ok || f != want {
		t.Errorf("after a restart they look like %+v", f)
	}
}

// A program that hangs with the lock of keep.json does not hold the bridge up.
func TestCloseDoesNotWaitForALock(t *testing.T) {
	b := newBench(t, builtinConfig)
	b.in("s1", "")
	if err := b.save(t.Context()); err != nil {
		t.Fatal(err)
	}
	unlock, _, err := lockFile(b.state.path + ".lock")
	if err != nil {
		t.Fatal(err)
	}
	defer unlock()
	b.must("restyle", `{"warmth":1}`)
	time.Sleep(2 * b.pace.save) // It waits for the lock already.
	done := make(chan error)
	go func() { done <- b.Close() }()
	select {
	case err := <-done:
		if err == nil {
			t.Error("the look was not saved and nobody knows")
		}
	case <-time.After(2 * lockWait):
		t.Fatal("Close hangs")
	}
}

func readLog(dir string) string {
	var all string
	files, _ := filepath.Glob(filepath.Join(dir, "changes.log*"))
	for _, f := range files {
		all += content(f)
	}
	return all
}

// The hired agent cannot push what it did out of the log by doing much, and does not make the bridge work for nothing.
func TestLogKeepsTheMisdeed(t *testing.T) {
	hired(t, agentConfig, func(t *testing.T, b *bench) {
		l := newLimits()
		pass(time.Minute)
		b.must("name_room", `{"room":"api","name":"MISDEED"}`)
		names := []string{strings.Repeat("Ж", 36), strings.Repeat("Я", 36)}
		before := len(b.game.names)
		verb := findVerb("name")
		calls, was := 0, len(readLog(b.dirs.StateDir))
		const during = 20 * time.Minute
		for start := time.Now(); time.Since(start) < during; pass(time.Second) {
			args := fmt.Sprintf(`{"people":[{"person":"22222222","display_name":"Aa %s"},{"person":"11111111","display_name":"Bb %s"}]}`, names[calls%2], names[calls%2])
			if wait := l.take("name", verb.weight([]byte(args))); wait > 0 {
				pass(wait)
				continue
			}
			b.must("name", args)
			calls++
		}
		if !strings.Contains(readLog(b.dirs.StateDir), "MISDEED") {
			t.Errorf("the log forgot it after %d calls", calls)
		}
		// At this rate, how long would it take until all the logs are full of it?
		if left := during * time.Duration(oldLog*maxLog/(len(readLog(b.dirs.StateDir))-was)); left < 24*time.Hour {
			t.Errorf("the log forgets in %s", left)
		}
		if n := len(b.game.names) - before; n > 2*calls {
			t.Errorf("%d calls told the bridge about %d windows", calls, n)
		}
	})
}

// The full logs are kept, a few of them.
func TestLogsRotate(t *testing.T) {
	b := newBench(t, builtinConfig)
	for i := range (oldLog + 3) * 12 {
		b.do(func() { b.log(byPerson, "look", "api", fmt.Sprint(i)+strings.Repeat(" xyzxyz", maxLog/12/7)) })
		b.game.wait()
		full := content(filepath.Join(b.dirs.StateDir, "changes.log"))
		// A line is cut, so the file is filled by hand.
		put(t, filepath.Join(b.dirs.StateDir, "changes.log"), full+strings.Repeat("-", maxLog/12)+"\n")
	}
	files, _ := filepath.Glob(filepath.Join(b.dirs.StateDir, "changes.log*"))
	if len(files) != oldLog+1 {
		t.Errorf("%v", files)
	}
}

// One call counts as many changes as it makes, and names nobody twice.
func TestBatchesCount(t *testing.T) {
	b := newBench(t, builtinConfig)
	_, err := b.verb("name", `{"people":[{"person":"22222222","title":"Head of This"},{"person":"builder","title":"Head of That"}]}`)
	if got := b.name("22222222-aaaa").Title; got == "Head of That" {
		t.Errorf("one person was named twice in one call: %v", err)
	}
	var list []string
	for range maxBatch + 1 {
		list = append(list, `{"person":"22222222","title":"Head of This"}`)
	}
	_, err = b.verb("name", `{"people":[`+strings.Join(list, ",")+`]}`)
	wantCode(t, err, "bad_request")
	l := newLimits()
	now := time.Now()
	l.now = func() time.Time { return now }
	if w := findVerb("name").weight([]byte(`{"people":[{},{},{}]}`)); w != 3 || l.take("name", maxBatch-1) != 0 || l.take("name", w) == 0 {
		t.Errorf("a batch of three counts %d", w)
	}
}

// What the hired agent does over and over is one line with how often, and still says what came out.
func TestLogJoinsRepeats(t *testing.T) {
	hired(t, agentConfig, func(t *testing.T, b *bench) {
		for i := range 10 {
			b.must("restyle", fmt.Sprintf(`{"room":"api","warmth":%g}`, float64(i)/10))
		}
		pass(2 * time.Minute)
		log := readLog(b.dirs.StateDir)
		if n := strings.Count(log, `"did":"look"`); n > 2 {
			t.Errorf("%d lines: %s", n, log)
		}
		contains(t, log, `"times":9`, `0.9`)
	})
}

// A session that got another name while no bridge was there finds its look again, and undo knows it by the new name.
func TestLooksFollowTheSession(t *testing.T) {
	b := newBench(t, builtinConfig)
	b.in("s1", "")
	b.must("name_room", `{"room":"api","name":"The Orangery"}`)
	if err := b.Close(); err != nil {
		t.Fatal(err)
	}
	contains(t, content(b.state.path), `"id":"s1"`)
	b.open()
	b.Rooms(map[string]string{"s1": "backend", "s2": "api"})
	if got, other := b.look("backend").Name, b.look("api").Name; got != "The Orangery" || other != "" {
		t.Errorf("the room is called %q, and the new one %q", got, other)
	}
	// The game may hear of the other name a moment later, and the person changes the room in between.
	b.Observe(json.RawMessage(testWorld))
	b.Rooms(map[string]string{"s1": "backend"})
	if _, _, err := b.Handle(t.Context(), "look_set", json.RawMessage(`{"session":"s1","look":{"brightness":1.2}}`)); err != nil {
		t.Fatal(err)
	}
	b.Rooms(map[string]string{"s1": "backend"})
	if look := b.look("backend"); look.Name != "The Orangery" || look.Brightness == nil {
		t.Errorf("a change right after the rename: %+v", look)
	}
	// One that is gone leaves its look to the next one of that name.
	b.Rooms(map[string]string{"s2": "api"})
	b.Rooms(map[string]string{"s2": "api", "s9": "backend"})
	if got := b.look("backend").Name; got != "The Orangery" {
		t.Errorf("the session that was made again is called %q", got)
	}
	// A file from before the ids were kept.
	b.do(func() { b.st.Rooms["backend"].ID = "" })
	b.Rooms(map[string]string{"s9": "backend"})
	b.Rooms(map[string]string{"s9": "server"})
	if got := b.look("server").Name; got != "The Orangery" {
		t.Errorf("without an id the look is lost: %q", got)
	}
	b.Observe(json.RawMessage(strings.ReplaceAll(strings.ReplaceAll(testWorld, `"s1"`, `"s9"`), `"name":"api"`, `"name":"server"`)))
	b.must("restyle", `{"room":"server","warmth":0.5}`)
	b.Rooms(map[string]string{"s9": "last"})
	b.Observe(json.RawMessage(strings.ReplaceAll(strings.ReplaceAll(testWorld, `"s1"`, `"s9"`), `"name":"api"`, `"name":"last"`)))
	b.must("undo", `{}`)
	if look := b.look("last"); look.Name != "The Orangery" || look.Warmth != nil {
		t.Errorf("undo gives %+v", look)
	}
}
