package demo

import (
	"reflect"
	"strings"
	"testing"
	"time"
	"unicode/utf8"
)

func TestParseKeys(t *testing.T) {
	for in, want := range map[string]struct {
		keys []key
		rest string
	}{
		"hé\r":                           {[]key{{text: "h"}, {text: "é"}, {name: "enter"}}, ""},
		"\x1b":                           {[]key{{name: "esc"}}, ""},
		"\x1b[A\x1bOB\x7f":               {[]key{{name: "up"}, {name: "down"}, {name: "backspace"}}, ""},
		"\x1b[1;5C":                      {nil, ""},
		"\x1b[200~two\nlines\x1b[201~\r": {[]key{{text: "two\nlines"}, {name: "enter"}}, ""},
		"\x1b[200~not yet":               {nil, "\x1b[200~not yet"},
		"a\xc3":                          {[]key{{text: "a"}}, "\xc3"},
	} {
		if keys, rest := parseKeys(in); !reflect.DeepEqual(keys, want.keys) || rest != want.rest {
			t.Errorf("%q: %+v, %q", in, keys, rest)
		}
	}
}

func TestWrap(t *testing.T) {
	text := "the quick brown fox jumps over " + strings.Repeat("é", 30) + "\n\nend"
	got := wrap(text, 12)
	for _, l := range got {
		if utf8.RuneCountInString(l) > 12 {
			t.Errorf("%q is too long", l)
		}
	}
	if joined := strings.Join(got, ""); strings.Count(joined, "é") != 30 || got[len(got)-1] != "end" || got[len(got)-2] != "" {
		t.Errorf("%q", got)
	}
}

func TestDialogKeys(t *testing.T) {
	asks := dialog{options: []string{"one", "two"}, free: true}
	yesNo := dialog{options: []string{"yes", "always", "no"}}
	for _, c := range []struct {
		name   string
		d      dialog
		input  string
		option int
		text   string
	}{
		{"a number", asks, "2", 1, ""},
		{"arrows", asks, "\x1b[B\r", 1, ""},
		{"round the end", yesNo, "\x1b[A\r", 2, ""},
		{"their own words", asks, "3\x1b[200~ring 1 bell\x1b[201~\r", typedOwn, "ring 1 bell"},
		{"nothing typed yet", asks, "3\r2\r", typedOwn, "2"},
		{"escape", yesNo, "\x1b", declined, ""},
		{"a shortcut", yesNo, "a", 1, ""},
		{"nonsense first", yesNo, "91", 0, ""},
	} {
		a := &actor{}
		keys, _ := parseKeys(c.input)
		done := false
		for _, k := range keys {
			var option int
			var text string
			if option, text, done = a.dialogKey(c.d, k); done {
				if option != c.option || text != c.text {
					t.Errorf("%s: %d, %q", c.name, option, text)
				}
				break
			}
		}
		if !done {
			t.Errorf("%s: the dialog is still open", c.name)
		}
	}
}

func TestPassOn(t *testing.T) {
	for in, want := range map[string][2]string{
		"Tell the reviewer that lunch is ready": {"reviewer", "that lunch is ready"},
		"please ask builder: how long?":         {"builder", "how long?"},
		"Could you call our writer":             {"writer", ""},
	} {
		if m := passOn.FindStringSubmatch(in); m == nil || m[1] != want[0] || m[2] != want[1] {
			t.Errorf("%q: %q", in, m)
		}
	}
	if passOn.MatchString("What did you tell the reviewer?") {
		t.Error("a question is not a message")
	}
}

func TestEveryMemberHasAPlace(t *testing.T) {
	names := map[string]bool{}
	branches := map[string]bool{"night-bell": true, "observatory-faster-queue": true, "observatory-faster-queue-2": true} // Tuios makes these rooms.
	for _, m := range crew {
		if names[m.name] {
			t.Errorf("two are called %s", m.name)
		}
		names[m.name] = true
		found := branches[m.session] && m.space == 1
		for _, r := range rooms {
			found = found || r.name == m.session && m.space <= len(r.bays)
		}
		least := 2
		if m.hired {
			least = 1 // They do one thing and go home.
		} else if m.rested > 0 {
			least = 0
		}
		if !found || programs[m.harness] == "" || len(m.tasks) < least || skins[m.harness].harness != m.harness {
			t.Errorf("%s is not set up", m.name)
		}
	}
	for _, r := range rooms {
		for _, c := range r.machines {
			if _, ok := machines[c.name]; !ok {
				t.Errorf("there is no machine %s", c.name)
			}
		}
	}
}

func TestPast(t *testing.T) {
	d := &Demo{}
	if worked, rested := d.Past("archivist"); worked < 14*24*time.Hour || rested < time.Hour || rested > worked {
		t.Errorf("the archivist worked %s and rested %s", worked, rested)
	}
	if worked, rested := d.Past("somebody"); worked != 0 || rested != 0 {
		t.Error("a stranger has a past")
	}
	for _, m := range crew {
		if m.rested > m.worked || m.hired && m.worked > 0 {
			t.Errorf("%s worked %s and rested %s", m.name, m.worked, m.rested)
		}
	}
}
