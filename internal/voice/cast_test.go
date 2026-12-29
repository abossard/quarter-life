package voice

import (
	"slices"
	"testing"
)

func TestCast(t *testing.T) {
	seen := map[int]bool{announcer.id: true}
	for name, crew := range map[string][]member{"women": women, "men": men} {
		first, second := 0, 0
		for _, m := range crew {
			switch {
			case seen[m.id]:
				t.Errorf("%d is there twice", m.id)
			case m.id >= 0 && m.id < speakers:
				first++
				if m.speed < 0.85 || m.speed > 1.15 {
					t.Errorf("%+v is too fast or too slow", m)
				}
			case m.id >= accentBase && m.id < accentBase+accentSpeakers:
				second++
				if m.speed < 0.6 || m.speed > 1.1 {
					t.Errorf("%+v is too fast or too slow", m)
				}
			default:
				t.Errorf("no model has a voice %d", m.id)
			}
			seen[m.id] = true
		}
		if first < 40 || second < 20 {
			t.Errorf("%s: %d voices of the first model and %d of the second", name, first, second)
		}
		// Whoever is there first in a castle must sound different.
		here := map[string]bool{}
		for _, m := range crew[:10] {
			here[Accent(m.id)] = true
		}
		if len(here) != 10 {
			t.Errorf("%s: the first ten have %d accents: %v", name, len(here), here)
		}
		// After that the models take turns until the second runs out.
		for i := 10; i+10 <= 10+2*(second-9); i++ {
			if n := len(slices.DeleteFunc(slices.Clone(crew[i:i+10]), func(m member) bool { return m.id < accentBase })); n < 4 || n > 6 {
				t.Errorf("%s: %d of ten from number %d on have the second model", name, n, i)
			}
		}
	}
	if len(Voices("")) != len(women)+len(men) {
		t.Error("Voices without a gender")
	}
}

// The numbers are saved with people's names, so a voice that somebody has must keep speaking.
func TestOldVoicesStay(t *testing.T) {
	if women[0].id != 389 || men[0].id != 772 {
		t.Errorf("the voices of those who have none became %d and %d", women[0].id, men[0].id)
	}
	for _, id := range []int{389, 430, 93, 239, 667, 772, 342, 847, 291} {
		if memberOf(id).id != id || Accent(id) != "American" {
			t.Errorf("%d is now %+v", id, memberOf(id))
		}
	}
}

func TestAccents(t *testing.T) {
	seen := map[int]string{}
	for name, ids := range accentGroups {
		for _, id := range ids {
			if seen[id] != "" || memberOf(id).id != id || id < accentBase || Accent(id) != name || !slices.Contains(Voices(""), id) {
				t.Errorf("%d: %s, %s", id, name, seen[id])
			}
			seen[id] = name
		}
	}
	for _, id := range Voices("") {
		if Accent(id) == "" {
			t.Errorf("%d has no accent", id)
		}
	}
	if a := Accent(Announcer) + Accent(5) + Accent(1099) + Accent(4000); a != "" {
		t.Errorf("a voice outside the cast is %s", a)
	}
}

func TestPickVoice(t *testing.T) {
	for _, g := range []string{"f", "m", ""} {
		ids := Voices(g)
		picked := map[int]bool{}
		for seed := range uint64(len(ids)) {
			id := PickVoice(g, seed)
			if id != PickVoice(g, seed) || !slices.Contains(ids, id) {
				t.Errorf("%q %d: %d", g, seed, id)
			}
			picked[id] = true
		}
		if len(picked) != len(ids) {
			t.Errorf("%q: seeds in a row reach %d of %d voices", g, len(picked), len(ids))
		}
		if id := PickVoice(g, 1<<64-1); !slices.Contains(ids, id) {
			t.Errorf("%q: a huge seed gives %d", g, id)
		}
	}
}

func TestMemberOf(t *testing.T) {
	if m := memberOf(Announcer); m != announcer {
		t.Errorf("announcer: %+v", m)
	}
	if m := memberOf(men[5].id); m != men[5] {
		t.Errorf("crew: %+v", m)
	}
	for _, v := range []int{-1, -3, 904, 999, 1109, 5, 1 << 40, -1 << 63} {
		if m := memberOf(v); !slices.Contains(Voices(""), m.id) && m.id != v || m.speed == 0 || m != memberOf(v) {
			t.Errorf("%d: %+v", v, m)
		}
	}
}
