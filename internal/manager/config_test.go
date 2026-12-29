package manager

import (
	"encoding/json"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func TestConfigReading(t *testing.T) {
	cfg, _, problems, err := readConfig(nil)
	if err != nil || len(problems) > 0 || cfg.Manager.Mode != ModeAsk || cfg.Manager.Pronouns != "she/her" || cfg.Manager.SpeaksUp != "important" {
		t.Fatalf("an empty config gave %+v %v %v", cfg, problems, err)
	}
	cfg, _, problems, err = readConfig([]byte("{\n \"manager\": {\n  \"mode\": \"Builtin\",\n  \"voice\": \"loud\",\n  \"pronouns\": \"They\",\n  \"colour\": 7\n },\n \"people\": {\n  \"sleep_after_seconds\": 1\n },\n \"rooms\": 3\n}"))
	if err != nil {
		t.Fatal(err)
	}
	if cfg.Manager.Mode != ModeBuiltin || cfg.Manager.Voice != -1 || cfg.Manager.Pronouns != "they/them" || cfg.People.SleepAfterSeconds != 180 {
		t.Errorf("config %+v", cfg)
	}
	got := strings.Join(problems, "\n")
	contains(t, got, "line 4: manager.voice must be a whole number", "line 9: people.sleep_after_seconds", "line 11: rooms must be an object")
	if len(problems) != 3 {
		t.Errorf("problems: %s", got)
	}
	for text, line := range map[string]string{
		"{\n\"manager\":\n{\"mode\" \"x\"}}": "line 3", "{\"manager\": {\n\n": "line 3", "[]": "line 1", "{}\n{": "line 2", "{\n// note\n}": "line 2",
	} {
		if _, _, _, err := readConfig([]byte(text)); err == nil || !strings.Contains(err.Error(), line+":") {
			t.Errorf("%q gave %v, want %s", text, err, line)
		}
	}
}

func TestConfigNeverRunsWithoutPermissions(t *testing.T) {
	for _, argv := range []string{`["claude","--dangerously-skip-permissions"]`, `["codex","--yolo"]`, `["codex","-a","never"]`, `["codex","-c","approval_policy=\"never\""]`, `["gemini","--approval-mode=auto_edit"]`, `["codex","--sandbox","danger-full-access"]`, `["claude","--permission-mode=bypassPermissions"]`} {
		cfg, _, problems, _ := readConfig([]byte(`{"manager":{"command":` + argv + `}}`))
		if len(problems) != 1 || len(cfg.Manager.Command) > 0 {
			t.Errorf("%s was taken", argv)
		}
	}
}

func TestConfigChanges(t *testing.T) {
	b := newBench(t, "{\"mine\": {\"keep\": [1, 2]}, \"manager\": {\"mode\": \"builtin\", \"other\": true}}")
	path := filepath.Join(b.dirs.ConfigDir, "config.json")
	set := func(body string) error {
		_, ok, err := b.Handle(t.Context(), "manager_set", json.RawMessage(`{"type":"manager_set","manager":`+body+`}`))
		if !ok {
			t.Fatal("manager_set is not taken")
		}
		return err
	}
	if err := set(`{"name":"Wanjiru Uptime","voice":12}`); err != nil {
		t.Fatal(err)
	}
	data, _ := os.ReadFile(path)
	contains(t, string(data), `"mine"`, `"keep"`, `"other": true`, `"Wanjiru Uptime"`, `"voice": 12`)
	info, err := os.Stat(path)
	if err != nil || info.Mode().Perm() != 0o600 {
		t.Errorf("mode %v %v", info.Mode(), err)
	}
	if s := last[Status](t, b.game); s.Name != "Wanjiru Uptime" || s.Voice != 12 || s.Window != "manager" {
		t.Errorf("status %+v", s)
	}
	wantCode(t, set(`{"voice":"x"}`), "bad_request")
	wantCode(t, set(`{"wage":1}`), "bad_request")
	if err := set(`{"name":null}`); err != nil || b.Status().Name == "Wanjiru Uptime" {
		t.Errorf("null did not reset the name: %v %s", err, b.Status().Name)
	}

	// Somebody edits the file, and breaks it.
	broken := []byte("{\"manager\":\n{\"mode\": builtin}}")
	if err := os.WriteFile(path, broken, 0o600); err != nil {
		t.Fatal(err)
	}
	wantCode(t, set(`{"name":"X Y"}`), "config_broken")
	time.Sleep(settle)
	b.do(b.reload)
	n := last[Notice](t, b.game)
	contains(t, n.Text, "config.json", "line 2")
	if now, _ := os.ReadFile(path); string(now) != string(broken) {
		t.Error("a broken config was overwritten")
	}
	if b.Config().Manager.Mode != ModeBuiltin {
		t.Error("the last good config is lost")
	}
}

func TestBrokenConfigHiresNobody(t *testing.T) {
	b := newBench(t, `{"manager":{"mode":"agent"`)
	time.Sleep(20 * time.Millisecond)
	if b.Status().Mode != ModeBuiltin || b.daemon.count("start-agent") > 0 {
		t.Errorf("mode %s", b.Status().Mode)
	}
	contains(t, last[Notice](t, b.game).Text, "config.json is broken")
}

func TestStateSurvives(t *testing.T) {
	b := newBench(t, builtinConfig)
	b.in("s1", "")
	b.must("restyle", `{"theme":"library","warmth":0.4}`)
	b.must("restyle", `{"accent":"teal"}`)
	b.must("name", `{"person":"builder","display_name":"Ada Lockfile"}`)
	before := b.name("11111111-aaaa")
	if err := b.Close(); err != nil {
		t.Fatal(err)
	}
	info, err := os.Stat(b.state.path)
	if err != nil || info.Mode().Perm() != 0o600 {
		t.Fatalf("%v %v", info, err)
	}

	// Another daemon in the same file has its own keep.
	other := b.dirs
	other.DaemonKey = "other"
	o, err := open(t.Context(), other, normalPace, false)
	if err != nil {
		t.Fatal(err)
	}
	if o.LookOf("api") != nil {
		t.Error("looks of one daemon show in another")
	}
	if err := o.Close(); err != nil {
		t.Fatal(err)
	}

	b.open()
	if n := b.NameOf(Person{Window: "22222222-aaaa"}); n.Display != "Ada Lockfile" {
		t.Errorf("name %+v", n)
	}
	if after := b.name("11111111-aaaa"); after.Name != before.Name {
		t.Errorf("the name changed from %+v to %+v", before, after)
	}
	contains(t, string(b.LookOf("api")), `"theme":"archive"`, `"accent":"#1FA7A0"`, `"warmth":0.4`)
	b.must("undo", `{"room":"api"}`)
	if l := b.look("api"); l.Accent != "" || l.Theme != "archive" {
		t.Errorf("undo after a restart gave %s", brief(l))
	}
	if got := b.look("api"); b.LookOf("nowhere") != nil || got.Theme == "" {
		t.Error("looks are mixed up")
	}
	log, _ := os.ReadFile(filepath.Join(b.dirs.StateDir, "changes.log"))
	contains(t, string(log), `"by":"manager"`, `"did":"look"`, `"did":"undo"`, "Ada Lockfile")
}

func TestBrokenStateIsPutAside(t *testing.T) {
	b := newBench(t, builtinConfig)
	b.Close()
	if err := os.WriteFile(b.state.path, []byte("{\"daemons\": {\"test\": 5}}"), 0o600); err != nil {
		t.Fatal(err)
	}
	b.open()
	contains(t, last[Notice](t, b.game).Text, "keep.json was broken", "keep.json.broken-")
	aside, _ := filepath.Glob(b.state.path + ".broken-*")
	if len(aside) != 1 {
		t.Errorf("put aside: %v", aside)
	}
}

func TestUndoHasTwentySteps(t *testing.T) {
	b := newBench(t, builtinConfig)
	for i := range 30 {
		b.must("restyle", `{"room":"api","warmth":`+string(rune('0'+i%10))+`e-1}`)
	}
	steps := 0
	for {
		if _, err := b.verb("undo", `{"room":"api"}`); err != nil {
			wantCode(t, err, "nothing_to_undo")
			break
		}
		steps++
	}
	if steps != maxUndo {
		t.Errorf("%d steps", steps)
	}
	if revs := all[LookChange](b.game); revs[len(revs)-1].Rev != 50 {
		t.Errorf("rev %d", revs[len(revs)-1].Rev)
	}
}

func TestTrimKeepsWhatMatters(t *testing.T) {
	st := newDaemonState()
	for i := range maxPeopleKept + 5 {
		st.People[string(rune('a'+i%26))+strings.Repeat("x", i)] = &person{Name: Name{Display: "A", Locked: i < 5}, Seen: int64(i)}
	}
	st.trim()
	locked := 0
	for _, p := range st.People {
		locked += boolInt(p.Locked)
	}
	if len(st.People) != maxPeopleKept || locked != 5 {
		t.Errorf("%d people, %d locked", len(st.People), locked)
	}
}

// An editor may delete the file and write it again. For that moment nobody is sent home.
func TestConfigGoneForAMoment(t *testing.T) {
	hired(t, agentConfig, func(t *testing.T, b *bench) {
		pass(10 * time.Second)
		path := filepath.Join(b.dirs.ConfigDir, "config.json")
		data, _ := os.ReadFile(path)
		if err := os.Remove(path); err != nil {
			t.Fatal(err)
		}
		b.do(b.reload)
		if err := os.WriteFile(path, data, 0o600); err != nil {
			t.Fatal(err)
		}
		pass(10 * time.Second)
		if b.Config().Manager.Mode != ModeAgent || b.daemon.count("start-agent") != 1 {
			t.Errorf("mode %s after %d starts", b.Config().Manager.Mode, b.daemon.count("start-agent"))
		}
		// Gone for good means the defaults.
		if err := os.Remove(path); err != nil {
			t.Fatal(err)
		}
		pass(20 * time.Second)
		if b.Config().Manager.Mode != ModeAsk {
			t.Errorf("mode %s without a file", b.Config().Manager.Mode)
		}
	})
}
