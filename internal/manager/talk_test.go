package manager

import (
	"strings"
	"testing"
)

// hears says one thing to a fresh keep and tells what came of it: "-" when it was not understood, or else what changed
// (look, name, way), "ask" for a question and "line" for a line that changes nothing. The person is in api, in front of the builder;
// website was made blue before, and api a forge.
func hears(t *testing.T, say string, loose bool) (what, reply string) {
	t.Helper()
	b := newBench(t, builtinConfig)
	defer b.Manager.Close()
	b.in("s1", "22222222-aaaa")
	b.say("make the website blue")
	b.say("make this room a forge")
	state := func() (looks, names string) {
		for _, r := range []string{"api", "website-2", "tests"} {
			looks += brief(b.look(r)) + "; "
		}
		for _, w := range []string{"11111111-aaaa", "22222222-aaaa", "44444444-aaaa"} {
			n := b.name(w)
			names += n.Display + " " + n.Pronouns + "; "
		}
		return looks, names
	}
	looks, names := state()
	var ok bool
	b.do(func() { reply, ok = b.understand(say, loose) })
	nowLooks, nowNames := state()
	var did []string
	if looks != nowLooks {
		did = append(did, "look")
	}
	if names != nowNames {
		did = append(did, "name")
	}
	if len(all[GuideTo](b.game)) > 0 {
		did = append(did, "way")
	}
	switch {
	case !ok && len(did) > 0:
		t.Errorf("%q did %v and says it did not understand", say, did)
	case !ok:
		return "-", ""
	case len(did) > 0:
		return strings.Join(did, " "), reply
	case strings.HasSuffix(reply, "?"):
		return "ask", reply
	}
	return "line", reply
}

// A remark, a chat or something about code never changes the keep, and an order does.
func TestWhatIsARequest(t *testing.T) {
	for _, c := range []struct {
		agent, builtin string // what comes of it with an agent hired, and without
		say            []string
	}{
		{"-", "-", []string{
			// Remarks, and how the work stands.
			"okay that's clear", "all clear", "the api is red", "it's green now", "all green", "tests all green", "the light is red", "give the api the green light", "do you like it warm",
			"do you like pink", "I like green", "is the api green", "let me know when the api is green", "test is green", "is it warm in here", "do something cool with the website", "make it look cool",
			// To call is not to name.
			"call her back", "call her later", "call him over", "call the tester back", "call the builder and ask for a status", "call the tester about the failures", "call the website team",
			"call it done", "let's call it done", "call it off", "call it quits", "call it a win", "call them in five minutes", "call her tomorrow", "call the api endpoint", "call the tests again", "call the builder a liar",
			// Going back is no undo, and to ask about one is none.
			"go back", "let's go back", "turn back", "did you undo that", "did you change it back", "how to undo this", "why is it red", "can we undo the migration",
			// Code.
			"I need a library for parsing dates", "we need a new library", "I want a library for that", "take all", "take a break", "we need a radio button on the website", "make it less blue", "make a library", "call yourself Ada",
		}},
		{"line", "line", []string{"cool", "cool thanks", "that's cool", "this room is really cool", "that looks very cool", "nice", "what are your pronouns"}},
		{"look", "look", []string{
			"make this room a green house", "ingrid can you make it a bit warmer in here", "make the web site a library", "turn the lights down a little", "uh put a plant next to the door please", "undue that",
			"make the a.p.i. foggy", "paint the website purple", "it's too bright", "change the motto to mind the queue", "make it blew", "make it less dark", "a little less bright please", "it is not bright enough",
			"it's so dark in here", "it's really dark in here", "it's cold in here", "it's a bit foggy in here", "the website is very dark", "the light is off", "it's dark", "it's hot in here", "lights on", "lights out",
			"turn on the light", "add a chest", "add a chess board", "put a big old barrel here", "add a table", "put a plant in the website and an armchair", "make the light in the tests room green",
		}},
		{"name", "name", []string{"call her Wanjiru Lockfile", "call this person anneke", "she uses she they", "use ze zir for the builder", "her pronouns are xe xem", "the builder uses any pronouns", "call the builder Ada"}},
		{"way", "way", []string{"where's the tester", "take me to the web site", "take me to whoever needs me", "go back to the website", "let's go back to the website", "take me back to the website", "show me the tests"}},
		// The hired agent hears it. Without one there is a question, never a guess.
		{"-", "ask", []string{"rename this room", "please rename this room", "rename this place", "rename her", "rename the tester", "make the tests green", "make the tests green again please"}},
		{"ask", "ask", []string{"the builder is non-binary", "all the builder Ada", "I named the builder to Ada"}},
		{"-", "line", []string{"my pronouns are they them", "I use they them", "do not make it red", "find the bug"}},
		// Several things at once are for the agent. Without one they are done in turn.
		{"-", "look name", []string{"call her Ada and make the room warmer"}},
		{"-", "name way", []string{"call the builder Ada please and take me to the website"}},
		{"-", "look", []string{"call this room the kitchen and make it warmer", "make the light a little warmer and add a plant"}},
	} {
		for _, say := range c.say {
			for _, loose := range []bool{false, true} {
				want := c.agent
				if loose {
					want = c.builtin
				}
				if got, reply := hears(t, say, loose); got != want {
					t.Errorf("%q (loose %v) gave %s, want %s: %q", say, loose, got, want, reply)
				}
			}
		}
	}
}

// Complaints turn the light the way that helps.
func TestComplaintsHelp(t *testing.T) {
	for say, want := range map[string]string{
		"it's too dark": "||1.2 - -||", "too bright": "||0.8 - -||", "it is not bright enough": "||1.2 - -||", "it is not dark enough": "||0.8 - -||", "make it less dark": "||1.2 - -||", "less bright": "||0.8 - -||",
		"it's too cold in here": "||- 0.35 -||", "it's so hot in here": "||- -0.35 -||", "it is not warm enough": "||- 0.35 -||", "less fog": "||- - 0.5||", "it's too foggy": "||- - 0.5||",
		"more light": "||1.2 - -||", "make it a little darker": "||0.9 - -||", "make it much brighter": "||1.4 - -||",
	} {
		b := newBench(t, builtinConfig)
		b.in("s1", "")
		b.say(say)
		if got := brief(b.look("api")); got != want {
			t.Errorf("%q gave %s, want %s", say, got, want)
		}
	}
}

// Whatever "undo that" is about, it is what changed last.
func TestUndoIsAboutTheLastChange(t *testing.T) {
	b := newBench(t, builtinConfig)
	b.in("s1", "22222222-aaaa")
	was := b.name("22222222-aaaa").Name
	b.say("make the website blue")
	b.say("call the builder Ada Lockfile")
	b.say("undo that")
	if n := b.name("22222222-aaaa").Name; n != was || b.look("website-2").Accent == "" {
		t.Errorf("the name is %+v, the website %s", n, brief(b.look("website-2")))
	}
	b.say("call the builder Ada Lockfile")
	b.say("make it warmer")
	b.say("give the builder the old name back")
	if n := b.name("22222222-aaaa").Name; n != was || b.look("api").empty() {
		t.Errorf("the name is %+v, api %s", n, brief(b.look("api")))
	}
	b.say("undo the website")
	if !b.look("website-2").empty() || b.look("api").empty() {
		t.Error("undo of a room took another")
	}
	b.say("put this room back the way it was")
	if !b.look("api").empty() {
		t.Error("the room did not come back")
	}
}

// A question of the manager takes its answer, and only that.
func TestQuestionsTakeAnswers(t *testing.T) {
	b := newBench(t, builtinConfig)
	b.in("s1", "22222222-aaaa")
	talk := func(lines ...string) {
		for _, l := range lines {
			b.say(l)
		}
	}
	talk("rename this room", "call it the machine room")
	if n := b.look("api").Name; n != "The Machine Room" {
		t.Errorf("the sign says %q", n)
	}
	talk("rename her", "never mind")
	if n := b.name("22222222-aaaa"); n.By != byBuiltin {
		t.Errorf("a cancelled rename gave %+v", n.Name)
	}
	talk("rename her", "make it warmer")
	if n := b.name("22222222-aaaa"); n.By != byBuiltin || b.look("api").Warmth == nil {
		t.Errorf("another request became a name: %+v", n.Name)
	}
	talk("rename her", "Ada")
	if n := b.name("22222222-aaaa"); n.Display != "Ada" || !n.Locked {
		t.Errorf("%+v", n.Name)
	}
	talk("make the tests green", "no")
	if !b.look("tests").empty() {
		t.Error("no was taken for a yes")
	}
	talk("make the tests green", "yes please")
	if b.look("tests").Accent == "" {
		t.Error("yes did nothing")
	}
	talk("the builder is non-binary", "yes")
	if n := b.name("22222222-aaaa"); n.Pronouns != "they/them" {
		t.Errorf("%+v", n.Name)
	}
	talk("the builder is non-binary", "ze zir")
	if n := b.name("22222222-aaaa"); n.Pronouns != "ze/zir" {
		t.Errorf("%+v", n.Name)
	}
	// "And do that" is how speech recognition writes undo.
	talk("make the website blue", "and do that", "yes")
	if !b.look("website-2").empty() {
		t.Error("undo by a slip did nothing")
	}
	talk("make the website blue", "put a plant in the pantry room", "in tests")
	if p := b.look("tests").Props; len(p) != 1 || len(b.look("api").Props) != 0 {
		t.Errorf("an unknown room gave %s, tests %s", brief(b.look("api")), brief(b.look("tests")))
	}
}

// "They are working", never "they is", and nobody is called it because a voice does not know xe.
func TestGrammarOfPronouns(t *testing.T) {
	for pronouns, want := range map[string]string{
		"she/her": "She is builder in TUIOS and is working.", "he/him": "He is builder in TUIOS and is working.", "they/them": "They are builder in TUIOS and are working.", "she/they": "She is builder in TUIOS",
		"they/she": "They are builder in TUIOS", "xe/xem": "Quinn is builder in TUIOS and is working.", "ze/zir": "Quinn is", "it/its": "Quinn is", "any": "Quinn is",
	} {
		b := newBench(t, builtinConfig)
		b.in("s1", "22222222-aaaa")
		if _, _, err := b.Handle(t.Context(), "name_set", []byte(`{"window":"22222222-aaaa","display_name":"Quinn Lockfile","pronouns":"`+pronouns+`"}`)); err != nil {
			t.Fatal(err)
		}
		if got := b.name("22222222-aaaa").Pronouns; got != pronouns {
			t.Errorf("%s was kept as %s", pronouns, got)
		}
		lines, _ := b.say("who is this")
		contains(t, strings.Join(lines, " "), "Quinn Lockfile", want)
	}
	b := newBench(t, builtinConfig)
	b.in("s1", "22222222-aaaa")
	b.say("rename her to builder")
	if lines, _ := b.say("who is this"); strings.Contains(strings.Join(lines, " "), "TUIOS") {
		t.Errorf("the same name is said twice: %q", lines)
	}
}
