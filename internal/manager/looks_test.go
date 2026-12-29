package manager

import (
	"encoding/json"
	"fmt"
	"maps"
	"math/rand/v2"
	"os"
	"slices"
	"strings"
	"testing"
)

func TestCatalogIsThatOfTheGame(t *testing.T) {
	data, err := os.ReadFile("../../game/assets/props/catalog.json")
	if err != nil {
		t.Skip("the game's catalog is not here")
	}
	for id := range catalog {
		if !strings.Contains(string(data), `"`+id+`"`) {
			t.Errorf("%s is not in the game", id)
		}
	}
	for _, th := range things {
		if _, ok := catalog[th.id]; !ok {
			t.Errorf("%q stands for %s, which is not in the catalog", th.word, th.id)
		}
	}
	var props map[string]json.RawMessage
	var wrapped struct{ Props json.RawMessage }
	if json.Unmarshal(data, &wrapped) == nil && len(wrapped.Props) > 0 {
		data = wrapped.Props
	}
	if err := json.Unmarshal(data, &props); err == nil && len(props) != len(catalog) {
		t.Errorf("%d props here, %d in the game: run go generate", len(catalog), len(props))
	}
}

func TestMerge(t *testing.T) {
	base, _, err := Look{}.merge([]byte(`{"theme":"library","accent":"#7be0a0","brightness":1.2,"name":"The Orangery"}`))
	if err != nil {
		t.Fatal(err)
	}
	for _, c := range []struct{ patch, want, code string }{
		{`{}`, "archive|#7BE0A0|1.2 - -|The Orangery|", ""},
		{`{"warmth":"0.5","motto":"Water\n[b]the tests"}`, "archive|#7BE0A0|1.2 0.5 -|The Orangery|Water bthe tests", ""},
		{`{"theme":null,"brightness":null,"name":null}`, "|#7BE0A0|- - -||", ""},
		{`{"brightness":9,"fog":-3}`, "archive|#7BE0A0|1.6 - 0|The Orangery|", ""},
		{`{"accent":"#abc"}`, "archive|#AABBCC|1.2 - -|The Orangery|", ""},
		{`null`, "||- - -||", ""},
		{`{"theme":"disco"}`, "", "no_such_theme"}, {`{"accent":"loud"}`, "", "no_such_colour"}, {`{"fog":"thick"}`, "", "bad_look"},
		{`{"fog":"NaN"}`, "", "bad_look"}, {`[]`, "", "bad_look"}, {`{"props":[{"id":"nope"}]}`, "", "no_such_prop"}, {`{"props":[{}]}`, "", "bad_prop"},
		{`{"props":[{"id":"barrel_01","pos":[1,2]}]}`, "", "bad_prop"},
	} {
		got, _, err := base.merge([]byte(c.patch))
		if codeOf(err) != c.code || c.code == "" && brief(got) != c.want {
			t.Errorf("%s gave %s %v, want %s %s", c.patch, brief(got), err, c.want, c.code)
		}
	}
	if brief(base) != "archive|#7BE0A0|1.2 - -|The Orangery|" {
		t.Errorf("the look was changed: %s", brief(base))
	}
	many := make([]string, maxProps+1)
	for i := range many {
		many[i] = `{"id":"barrel_01"}`
	}
	_, _, err = base.merge([]byte(`{"props":[` + strings.Join(many, ",") + `]}`))
	wantCode(t, err, "too_many_props")
	full, _, err := base.merge([]byte(`{"props":[` + strings.Join(many[1:], ",") + `]}`))
	if err != nil || len(full.Props) != maxProps {
		t.Errorf("%d props, %v", len(full.Props), err)
	}
	keys := map[string]bool{}
	for _, p := range full.Props {
		keys[p.Key] = true
	}
	if len(keys) != maxProps {
		t.Errorf("%d keys for %d props", len(keys), maxProps)
	}
}

func inside(p Prop) error {
	f := p.footprint()
	const slack = 0.06
	if p.Pos[0]+f.x0 < -wallX-slack || p.Pos[0]+f.x1 > wallX+slack || p.Pos[2]+f.z0 < backZ-slack || p.Pos[2]+f.z1 > frontZ+slack || p.Pos[1]+f.y1 > topY+slack {
		return fmt.Errorf("outside: %+v %+v", p, f)
	}
	if p.Pos[0]+f.x1 > -entryX+slack && p.Pos[0]+f.x0 < entryX-slack && p.Pos[2]+f.z1 > entryZ+slack && p.Pos[1]+f.y0 < entryY-slack {
		return fmt.Errorf("in the way in: %+v %+v", p, f)
	}
	return nil
}

func TestPropsFit(t *testing.T) {
	r := rand.New(rand.NewPCG(1, 2))
	for _, id := range slices.Sorted(maps.Keys(catalog)) {
		for range 200 {
			p := Prop{ID: id, Pos: [3]float64{r.Float64()*30 - 15, r.Float64()*12 - 3, r.Float64()*40 - 30}, Yaw: r.Float64()*2000 - 1000, Scale: r.Float64() * 6}
			got, _ := p.fit()
			if err := inside(got); err != nil {
				t.Fatal(err)
			}
			if got.Yaw < 0 || got.Yaw > 360 || got.Scale > maxScale {
				t.Fatalf("%+v", got)
			}
			// What fits stays where it is.
			if again, _ := got.fit(); again.Pos != got.Pos && (abs(again.Pos[0]-got.Pos[0]) > 0.01 || abs(again.Pos[2]-got.Pos[2]) > 0.01) {
				t.Fatalf("%+v moved to %+v", got, again)
			}
		}
	}
	good := Prop{ID: "potted_plant_01", Pos: [3]float64{2.1, 0, -7.5}, Yaw: 90, Scale: 1}
	if got, notes := good.fit(); got != good || len(notes) > 0 {
		t.Errorf("the example of the contract became %+v %v", got, notes)
	}
}

func abs(f float64) float64 { return max(f, -f) }

func TestPlaces(t *testing.T) {
	for id := range catalog {
		for _, place := range append(slices.Clone(places), "") {
			p := Look{}.put(Prop{ID: id}, place)
			if err := inside(p); err != nil {
				t.Errorf("%s %s: %v", id, place, err)
			}
			f := p.footprint()
			if x := p.Pos[0] + (f.x0+f.x1)/2; f.x1-f.x0 > 6 {
				continue // As wide as the room.
			} else if place == "left" && x > 0 || place == "right" && x < 0 {
				t.Errorf("%s is not %s: %v", id, place, p.Pos)
			}
		}
	}
	l := Look{}
	for i := range 16 {
		p := l.put(Prop{ID: "barrel_01"}, "")
		if slices.ContainsFunc(l.Props, p.touches) {
			t.Errorf("barrel %d stands in another", i)
		}
		l.Props = append(l.Props, p)
	}
}

func TestLookSetFromTheGame(t *testing.T) {
	b := newBench(t, `{"manager":{"mode":"builtin"},"rooms":{"manager_may_restyle":false}}`)
	send := func(kind, body string) (string, error) {
		data, ok, err := b.Handle(t.Context(), kind, []byte(body))
		if !ok {
			t.Fatalf("%s is not taken", kind)
		}
		raw, _ := json.Marshal(data)
		return string(raw), err
	}
	out, err := send("look_set", `{"req_id":"a","session":"s1","look":{"theme":"glasshouse","props":[{"key":"p1","id":"potted_plant_01","pos":[0,0,-1],"yaw":90}]}}`)
	if err != nil {
		t.Fatal(err)
	}
	contains(t, out, `"notes":[`)
	got := last[LookChange](t, b.game)
	if got.Session != "s1" || got.By != byPerson || got.Rev != 1 || got.Look.Theme != "glasshouse" || inside(got.Look.Props[0]) != nil {
		t.Errorf("%+v", got)
	}
	n := len(all[LookChange](b.game))
	out, err = send("look_set", `{"session":"s1","look":{"theme":"foundry"},"preview":true}`)
	if err != nil || !strings.Contains(out, "foundry") || b.look("api").Theme != "glasshouse" || len(all[LookChange](b.game)) != n {
		t.Errorf("a preview changed something: %s %v", out, err)
	}
	if _, err = send("look_set", `{"session":"s1","look":{"theme":"glasshouse"}}`); err != nil || len(all[LookChange](b.game)) != n {
		t.Errorf("a change to the same made a step: %v", err)
	}
	if _, err = send("look_undo", `{"session":"api"}`); err != nil || !b.look("api").empty() {
		t.Error(err)
	}
	_, err = send("look_undo", `{"session":"s1"}`)
	wantCode(t, err, "nothing_to_undo")
	_, err = send("look_set", `{"session":"zzz","look":{}}`)
	wantCode(t, err, "no_such_room")
	_, err = b.verb("restyle", `{"room":"api","theme":"foundry"}`)
	wantCode(t, err, "not_allowed")
	if _, ok, _ := b.Handle(t.Context(), "say", []byte(`{"window":"11111111-aaaa","text":"hi"}`)); ok {
		t.Error("a word to somebody else was taken")
	}
	if _, ok, _ := b.Handle(t.Context(), "respond", []byte(`{}`)); ok {
		t.Error("an unknown request was taken")
	}
}
