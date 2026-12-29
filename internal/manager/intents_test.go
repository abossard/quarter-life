package manager

import (
	"fmt"
	"slices"
	"strings"
	"testing"
)

const builtinConfig = `{"manager":{"mode":"builtin","name":"Ingrid Mainline"}}`

func num(f *float64) string {
	if f == nil {
		return "-"
	}
	return fmt.Sprint(*f)
}

func brief(l Look) string {
	s := fmt.Sprintf("%s|%s|%s %s %s|%s|%s", l.Theme, l.Accent, num(l.Brightness), num(l.Warmth), num(l.Fog), l.Name, l.Motto)
	for _, p := range l.Props {
		s += "|" + p.ID
	}
	return s
}

// Every line here must be certain: it works at once also with an agent hired.
func TestPlainRequests(t *testing.T) {
	for _, c := range []struct{ say, room, look string }{
		{"make this room a greenhouse", "api", "glasshouse||- - -||"},
		{"Hey Ingrid, could you turn this room into a library please?", "api", "archive||- - -||"},
		{"make it look like a forge", "api", "foundry||- - -||"},
		{"I want an observatory here", "api", "observatory||- - -||"},
		{"make the website room a great hall", "website-2", "great_hall||- - -||"},
		{"turn website into a radio room", "website-2", "signals_room||- - -||"},
		{"use the library theme", "", ""},
		{"set the theme to reactor", "api", "reactor_crypt||- - -||"},
		{"warmer", "api", "||- 0.35 -||"},
		{"make it a bit warmer please", "api", "||- 0.175 -||"},
		{"a lot warmer", "api", "||- 0.7 -||"},
		{"wormer", "api", "||- 0.35 -||"},
		{"it's too dark in here", "api", "||1.2 - -||"},
		{"brighter and warmer", "api", "||1.2 0.35 -||"},
		{"dim the lights", "api", "||0.75 - -||"},
		{"turn the lights down", "api", "||0.75 - -||"},
		{"turn off the lights", "api", "||0.4 - -||"},
		{"more light", "api", "||1.2 - -||"},
		{"no fog", "api", "||- - 0||"},
		{"make it foggy", "api", "||- - 1.7||"},
		{"make this room blue", "api", "|#3B82F6|- - -||"},
		{"make the light teal", "api", "|#1FA7A0|- - -||"},
		{"paint it purple and make it cozy", "api", "|#9B4DE0|- 0.6 -||"},
		{"make the website brighter", "website-2", "||1.2 - -||"},
		{"call this room the kitchen", "api", "||- - -|The Kitchen|"},
		{"rename the website to the shop window", "website-2", "||- - -|The Shop Window|"},
		{"name it Mission Control", "api", "||- - -|Mission Control|"},
		{"change the motto to water the tests", "api", "||- - -||Water the tests"},
		{"set the motto of the website to mind the gap", "website-2", "||- - -||Mind the gap"},
		{"put a plant in here", "api", "||- - -|||potted_plant_01"},
		{"add a rubber duck", "api", "||- - -|||rubber_duck_toy"},
		{"put a big plant by the door", "api", "||- - -|||potted_plant_01"},
		{"add an armchair to the website", "website-2", "||- - -|||armchair_01"},
	} {
		if c.room == "" {
			continue
		}
		t.Run(c.say, func(t *testing.T) {
			b := newBench(t, builtinConfig)
			b.in("s1", "22222222-aaaa")
			b.mu.Lock()
			reply, ok := b.understand(c.say, false)
			b.mu.Unlock()
			if !ok || reply == "" {
				t.Fatalf("was not certain: %q", reply)
			}
			if got := brief(b.look(c.room)); got != c.look {
				t.Errorf("look is %s, want %s (said %q)", got, c.look, reply)
			}
		})
	}
}

func TestPlainNames(t *testing.T) {
	for _, c := range []struct{ say, window, name, pronouns string }{
		{"call the builder Ada", "22222222-aaaa", "Ada", ""},
		{"rename the builder to Grace Hopper", "22222222-aaaa", "Grace Hopper", ""},
		{"please call her Mei Greenbar", "22222222-aaaa", "Mei Greenbar", ""},
		{"call this person noor", "22222222-aaaa", "Noor", ""},
		{"the builder should be called Ada Lockfile", "22222222-aaaa", "Ada Lockfile", ""},
		{"the builder uses they them", "22222222-aaaa", "", "they/them"},
		{"use he him for the builder", "22222222-aaaa", "", "he/him"},
	} {
		t.Run(c.say, func(t *testing.T) {
			b := newBench(t, builtinConfig)
			b.in("s1", "22222222-aaaa")
			b.mu.Lock()
			reply, ok := b.understand(c.say, false)
			b.mu.Unlock()
			got := b.name(c.window)
			if !ok || c.name != "" && got.Display != c.name || c.pronouns != "" && got.Pronouns != c.pronouns {
				t.Fatalf("%v %+v (said %q)", ok, got, reply)
			}
			if c.name != "" && (!got.Locked || got.By != byPerson) {
				t.Errorf("the person's choice is not locked: %+v", got)
			}
		})
	}
}

func TestQuestionsAndWays(t *testing.T) {
	b := newBench(t, builtinConfig)
	b.in("s1", "22222222-aaaa")
	tester, builder := b.name("11111111-aaaa").Display, b.name("22222222-aaaa").Display
	first, _, _ := strings.Cut(tester, " ")
	for _, c := range []struct{ say, want string }{
		{"who needs me?", tester}, {"does anybody need anything", tester}, {"is anyone waiting for me", tester}, {"who is waiting", tester},
		{"who is this", builder}, {"who is she", builder}, {"what is the builder doing", " working."}, {"who is " + first, tester},
		{"who is working", builder}, {"how many people are here", "hree"}, {"what's going on", "hree"}, {"where am I", "Api"}, {"who are you", "Ingrid"},
	} {
		lines, _ := b.say(c.say)
		if len(lines) != 1 || !strings.Contains(lines[0], c.want) {
			t.Errorf("%q gave %q, want %q", c.say, lines, c.want)
		}
	}
	for _, c := range []struct {
		say string
		to  GuideTo
	}{
		{"show me the way to the website", GuideTo{"guide_to", "s2", ""}}, {"take me to " + tester, GuideTo{"guide_to", "s1", "11111111-aaaa"}},
		{"where is the tester", GuideTo{"guide_to", "s1", "11111111-aaaa"}}, {"where's " + first, GuideTo{"guide_to", "s1", "11111111-aaaa"}},
		{"take me to whoever needs me", GuideTo{"guide_to", "s1", "11111111-aaaa"}}, {"bring me to your office", GuideTo{"guide_to", "", "manager"}},
		{"show me the way to websight", GuideTo{"guide_to", "s2", ""}},
	} {
		lines, _ := b.say(c.say)
		if got := last[GuideTo](t, b.game); got != c.to || len(lines) != 1 {
			t.Errorf("%q led to %+v (%q), want %+v", c.say, got, lines, c.to)
		}
	}
}

// What is not certain must reach the hired agent, and must not change a thing.
func TestUncertainIsLeftToTheAgent(t *testing.T) {
	b := newBench(t, builtinConfig)
	b.in("s1", "22222222-aaaa")
	builder := b.name("22222222-aaaa").Display
	for _, say := range []string{
		"make this room feel like the last day of school", "why is the library so dark", "do not make it warmer", "is it warmer now", "don't undo that",
		"call " + builder, "call the builder", "call it something funny", "give everybody new names", "name the tester after a famous admiral",
		"tell the builder to use warmer colours", "ask the tester why the tests are red", "go to a library and read a book", "find the bug in the parser",
		"what is the weather like", "make a new folder", "take away her permissions", "remove the old branch", "the tests are red", "add a create endpoint",
		"make the api faster", "put the tests back in the queue", "how do I get rid of the warnings", "who wrote the parser", "call it a day",
		"what do you think of the plan", "open the window", "make the room of the person who waits the longest red",
	} {
		b.mu.Lock()
		reply, ok := b.understand(say, false)
		b.mu.Unlock()
		if ok {
			t.Errorf("%q was taken for certain: %q", say, reply)
		}
	}
	b.flush()
	if looks := all[LookChange](b.game); len(looks) > 0 {
		t.Errorf("a room changed: %+v", looks)
	}
	if b.name("22222222-aaaa").Display != builder {
		t.Error("a name changed")
	}
}

func TestUndoByVoice(t *testing.T) {
	b := newBench(t, builtinConfig)
	b.in("s1", "")
	b.say("make this room a greenhouse")
	b.say("make the website blue")
	for _, c := range []struct{ say, api, web string }{
		{"undo that", "glasshouse", ""}, {"undo", "glasshouse", ""}, {"undo this room", "", ""},
	} {
		b.say(c.say)
		if a, w := b.look("api"), b.look("website-2"); a.Theme != c.api || w.Accent != c.web {
			t.Errorf("after %q: %s and %s", c.say, brief(a), brief(w))
		}
	}
	b.say("make it warmer")
	b.say("undue")
	if !b.look("api").empty() {
		t.Error("a slip of speech recognition was not taken for undo")
	}
	b.say("make it warmer")
	b.say("back to normal")
	if !b.look("api").empty() {
		t.Error("reset did nothing")
	}
}

func TestWhichRoom(t *testing.T) {
	b := newBench(t, builtinConfig)
	lines, _ := b.say("make this room a greenhouse")
	if len(lines) != 1 || !strings.HasPrefix(lines[0], "Which room?") {
		t.Fatalf("said %q", lines)
	}
	b.say("the website one")
	if b.look("website-2").Theme != "glasshouse" {
		t.Error("the answer to the question was lost")
	}
	b.say("make this room a library")
	b.say("who needs me")
	b.say("website")
	if b.look("website-2").Theme != "glasshouse" {
		t.Error("an old question was answered")
	}
}

func TestPropsByVoice(t *testing.T) {
	b := newBench(t, builtinConfig)
	b.in("s1", "")
	b.say("put a plant in the back")
	b.say("put a barrel here")
	b.say("take the plant away")
	if got := b.look("api").Props; len(got) != 1 || got[0].ID != "barrel_01" {
		t.Errorf("props %+v", got)
	}
	b.say("clear the room")
	if got := b.look("api").Props; len(got) != 0 {
		t.Errorf("props %+v", got)
	}
}

func TestNobodyLikesRepeats(t *testing.T) {
	b := newBench(t, builtinConfig)
	b.in("s1", "")
	b.do(func() {
		for _, r := range b.rooms {
			for i := range r.Windows {
				if a := r.Windows[i].Agent; a != nil {
					a.State = "working"
				}
			}
		}
	})
	var heard []string
	for i := range 4 {
		lines, _ := b.say("who needs me")
		if slices.Contains(heard, lines[0]) {
			t.Errorf("line %d was heard before: %q", i, lines[0])
		}
		heard = append(heard, lines[0])
	}
}

func TestLanguageIsLeftToTheAgent(t *testing.T) {
	b := newBench(t, `{"manager":{"mode":"builtin","language":"de"}}`)
	b.in("s1", "")
	b.mu.Lock()
	defer b.mu.Unlock()
	if _, ok := b.understand("undo", false); ok {
		t.Error("an English line for somebody who wants German")
	}
}

func FuzzUnderstand(f *testing.F) {
	for _, s := range []string{"make this room a greenhouse", "call her Ada", "put a plant by the door", "she her", "motto is", "call it to", "undo", "to to to", "’s"} {
		f.Add(s)
	}
	b := newBench(f, builtinConfig)
	b.in("s1", "22222222-aaaa")
	f.Fuzz(func(_ *testing.T, s string) {
		b.do(func() { b.understand(s, true) })
	})
}
