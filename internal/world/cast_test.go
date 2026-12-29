package world

import (
	"encoding/json"
	"fmt"
	"slices"
	"sync"
	"testing"

	"quarterlife/internal/manager"
	"quarterlife/internal/voice"
)

// office is a Keeper with a hired manager in the window "desk" of the session "office".
type office struct {
	nobody
	mu    sync.Mutex
	names map[string]manager.Name
	faces map[string]manager.Face
	looks map[string]json.RawMessage
	desk  string
	told  []any
}

func newOffice() *office {
	return &office{names: map[string]manager.Name{}, faces: map[string]manager.Face{}, looks: map[string]json.RawMessage{}, desk: "desk"}
}

func (o *office) NameOf(p manager.Person) manager.Name    { return o.names[p.Window] }
func (o *office) FaceOf(w string) (manager.Face, bool)    { f, ok := o.faces[w]; return f, ok }
func (o *office) KeepFace(w string, f manager.Face)       { o.faces[w] = f }
func (o *office) LookOf(s string) json.RawMessage         { return o.looks[s] }
func (o *office) OwnSession(name string, _ []string) bool { return name == "office" && o.at() != "" }
func (o *office) OwnWindow(id string) bool                { return id != "" && id == o.at() }
func (o *office) Pane() (session, window string, ok bool) { return "office", o.at(), o.at() != "" }
func (o *office) Observe(m any)                           { o.told = append(o.told, m) }

func (o *office) at() string { o.mu.Lock(); defer o.mu.Unlock(); return o.desk }
func (o *office) leave()     { o.mu.Lock(); defer o.mu.Unlock(); o.desk = "" }

func roster(genders string) Roster {
	var r Roster
	for i, g := range genders {
		r = append(r, Figure{ID: fmt.Sprintf("%c%d", g, i), Gender: string(g)})
	}
	return r
}

func TestCastFitsThePronouns(t *testing.T) {
	c := newCast(roster("mmfmfmmf"), nobody{})
	gender := func(l look) string { f, _ := c.figure(l.avatar); return f.Gender }
	for i := range 40 {
		id, pronouns, want := fmt.Sprint("w", i), "she/her", "f"
		if i%2 == 1 {
			pronouns, want = "he/him", "m"
		}
		l := c.of(id, pronouns, nil)
		if gender(l) != want || !slices.Contains(voice.Voices(want), l.voice) {
			t.Fatalf("%s got %+v", pronouns, l)
		}
		if again := c.of(id, pronouns, nil); again != l {
			t.Fatalf("%s changed from %+v to %+v", id, l, again)
		}
	}
	was := c.looks["w0"]
	if now := c.of("w0", "they/them", nil); now != was {
		t.Errorf("anybody can be they/them, but %+v became %+v", was, now)
	}
	if now := c.of("w0", "he/him", nil); gender(now) != "m" || !slices.Contains(voice.Voices("m"), now.voice) {
		t.Errorf("he looks like %+v", now)
	}
}

func TestCastIsMixedAndHalfOfItWomen(t *testing.T) {
	c := newCast(roster("mmmfmmmfmfff"), nobody{})
	women := 0
	seen := map[string]bool{}
	voices := map[int]bool{}
	for i := range 10 {
		l := c.of(fmt.Sprint("w", i), "they/them", nil)
		if f, _ := c.figure(l.avatar); f.Gender == "f" {
			women++
		}
		if 2*women < i+1 {
			t.Errorf("after %d people there are %d women", i+1, women)
		}
		seen[l.avatar], voices[l.voice] = true, true
	}
	if len(seen) != 10 || len(voices) != 10 {
		t.Errorf("10 people share %d figures and %d voices", len(seen), len(voices))
	}
}

func TestCastDealsInTheOrderOfTheRoster(t *testing.T) {
	c := newCast(roster("fmfmfm"), nobody{})
	var got []string
	for _, p := range []string{"she/her", "he/him", "she/her", "he/him"} {
		got = append(got, c.of(fmt.Sprint("w", len(got)), p, nil).avatar)
	}
	if want := []string{"f0", "m1", "f2", "m3"}; !slices.Equal(got, want) {
		t.Errorf("dealt %v", got)
	}
}

func TestNobodyIsTwiceInARoom(t *testing.T) {
	// The three women are in every other room already, so the least seen one is the one that this room lacks.
	c := newCast(roster("fmfmf"), nobody{})
	for r := range 7 {
		room := []string{fmt.Sprint(r, "a"), fmt.Sprint(r, "b"), fmt.Sprint(r, "c")}
		there, voices := map[string]bool{}, map[int]bool{}
		for _, id := range room {
			l := c.of(id, "she/her", room)
			there[l.avatar], voices[l.voice] = true, true
		}
		if len(there) != 3 || len(voices) != 3 {
			t.Fatalf("room %d: figures %v, voices %v", r, there, voices)
		}
	}
	room := []string{"x1", "x2", "x3", "x4"}
	for _, id := range room {
		if c.of(id, "she/her", room).avatar == "" {
			t.Error("a fourth woman has no figure")
		}
	}
	c.keep(map[string]bool{"x1": true})
	if len(c.looks) != 1 {
		t.Errorf("%d looks are kept", len(c.looks))
	}
}

func TestCastSurvivesARestart(t *testing.T) {
	keeper := newOffice()
	r := roster("fmfmfmfm")
	c := newCast(r, keeper)
	was := map[string]look{}
	for i := range 6 {
		id := fmt.Sprint("w", i)
		was[id] = c.of(id, "", nil)
	}
	c = newCast(r, keeper)
	for i := 5; i >= 0; i-- { // They come back in any order.
		id := fmt.Sprint("w", i)
		if l := c.of(id, "", nil); l != was[id] {
			t.Errorf("%s was %+v and is %+v", id, was[id], l)
		}
	}
	// A figure that the artist took away, and a voice that does not fit, are dealt anew.
	keeper.faces["w0"], keeper.faces["w1"] = manager.Face{Avatar: "gone", Voice: 1}, manager.Face{Avatar: "m1", Voice: voice.Voices("f")[0]}
	c = newCast(r, keeper)
	for _, id := range []string{"w0", "w1"} {
		l := c.of(id, "", nil)
		if f, ok := c.figure(l.avatar); !ok || !slices.Contains(voice.Voices(f.Gender), l.voice) {
			t.Errorf("%s is %+v", id, l)
		}
	}
}

func TestTheManagersFaceIsTheirs(t *testing.T) {
	keeper := manages{avatar: "f0"}
	c := newCast(roster("fmfm"), keeper)
	own := voice.Voices("f")[0]
	if l := c.of("a", "she/her", nil); l.avatar != "f2" || l.voice == own {
		t.Errorf("an agent looks or sounds like the manager: %+v", l)
	}
	if v := voiceOfManager(keeper.Status()); v != own {
		t.Errorf("the manager speaks with %d", v)
	}
}

type manages struct {
	nobody
	avatar string
}

func (m manages) Status() manager.Status {
	return manager.Status{Avatar: m.avatar, Voice: ownVoice, Pronouns: "she/her"}
}
