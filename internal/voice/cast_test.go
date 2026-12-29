package voice

import (
	"slices"
	"testing"
)

func TestCast(t *testing.T) {
	seen := map[int]bool{announcer.id: true}
	for _, crew := range [][]member{women, men} {
		if len(crew) < 40 {
			t.Errorf("only %d voices", len(crew))
		}
		for _, m := range crew {
			if seen[m.id] || m.id < 0 || m.id >= speakers || m.speed < 0.85 || m.speed > 1.15 {
				t.Errorf("%+v is wrong or there twice", m)
			}
			seen[m.id] = true
		}
	}
	if len(Voices("")) != len(women)+len(men) {
		t.Error("Voices without a gender")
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
	for _, v := range []int{-1, -3, 904, 5, 1 << 40, -1 << 63} {
		if m := memberOf(v); m.id < 0 || m.id >= speakers || m.speed == 0 || m != memberOf(v) {
			t.Errorf("%d: %+v", v, m)
		}
	}
}
