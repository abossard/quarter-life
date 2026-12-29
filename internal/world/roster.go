package world

import (
	"cmp"
	_ "embed"
	"encoding/json"
	"errors"
	"fmt"
	"maps"
	"os"
	"slices"

	"quarterlife/internal/manager"
	"quarterlife/internal/voice"
)

// Figure is a character model that an agent can look like.
type Figure struct {
	ID     string `json:"id"`
	Gender string `json:"gender"`
	Role   string `json:"role"`
}

// Roster is every figure that the game has.
type Roster []Figure

//go:embed roster.json
var builtinRoster []byte

// BuiltinRoster is used when the game's own roster cannot be read.
func BuiltinRoster() Roster {
	r, err := parseRoster(builtinRoster)
	if err != nil {
		panic("world: the embedded roster is broken: " + err.Error())
	}
	return r
}

// LoadRoster reads a roster file.
func LoadRoster(path string) (Roster, error) {
	b, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	r, err := parseRoster(b)
	if err != nil {
		return nil, fmt.Errorf("%s: %w", path, err)
	}
	return r, nil
}

func parseRoster(b []byte) (Roster, error) {
	var r Roster
	if err := json.Unmarshal(b, &r); err != nil {
		return nil, err
	}
	r = slices.DeleteFunc(r, func(f Figure) bool { return f.ID == "" })
	if len(r) == 0 {
		return nil, errors.New("the roster has no figures")
	}
	return r, nil
}

// look is how somebody appears and sounds.
type look struct {
	avatar string
	voice  int
}

// cast deals a figure and a voice to every window with an agent, and keeps them for as long as the window lives.
//
// The figures come from the roster in its own order, which the artist chose so that neighbours differ, and the voices in
// the order of the voice engine, for the same reason. Both fit the pronouns. What somebody works with says nothing
// about who they are.
type cast struct {
	roster Roster
	keeper Keeper
	next   int // where the deal goes on
	looks  map[string]look
}

func newCast(r Roster, k Keeper) *cast { return &cast{roster: r, keeper: k, looks: map[string]look{}} }

// genderOf is what a figure and a voice have to be for somebody's pronouns. Empty means that anybody fits.
func genderOf(pronouns string) string {
	switch pronouns {
	case "she/her":
		return "f"
	case "he/him":
		return "m"
	}
	return ""
}

// of returns the look of a window. room holds the windows of its session: nobody is there twice as long as the roster lasts.
func (c *cast) of(window, pronouns string, room []string) look {
	want := genderOf(pronouns)
	l, known := c.looks[window]
	if !known {
		var f manager.Face
		f, known = c.keeper.FaceOf(window)
		l = look{f.Avatar, f.Voice}
	}
	if known && c.fits(l, want) {
		c.looks[window] = l
		return l
	}
	delete(c.looks, window)
	if want == "" && 2*c.women() < len(c.looks)+1 {
		want = "f" // At least half of the keep are women.
	}
	near := map[string]bool{}
	for _, id := range room {
		near[id] = true
	}
	boss := c.keeper.Status()
	avatars, voices := map[string]use{boss.Avatar: {keep: 1}}, map[int]use{voiceOfManager(boss): {keep: 1}}
	for id, l := range c.looks {
		avatars[l.avatar], voices[l.voice] = avatars[l.avatar].by(near[id]), voices[l.voice].by(near[id])
	}
	i := c.deal(want, avatars)
	f := c.roster[i]
	c.next = i + 1
	l.avatar = f.ID
	l.voice = slices.MinFunc(voice.Voices(f.Gender), func(a, b int) int { return voices[a].compare(voices[b]) }) // The first of the least used.
	c.looks[window] = l
	c.keeper.KeepFace(window, manager.Face{Avatar: l.avatar, Voice: l.voice})
	return l
}

// deal returns the next figure in the roster that fits. When all of them work here already, it is the least seen one.
func (c *cast) deal(want string, used map[string]use) int {
	best := -1
	for n := range c.roster {
		i := (c.next + n) % len(c.roster)
		f := c.roster[i]
		if want != "" && f.Gender != want {
			continue
		}
		if best < 0 || used[f.ID].compare(used[c.roster[best].ID]) < 0 {
			best = i
		}
	}
	if best < 0 { // The roster has nobody of that gender.
		return c.next % len(c.roster)
	}
	return best
}

func (c *cast) figure(id string) (Figure, bool) {
	i := slices.IndexFunc(c.roster, func(f Figure) bool { return f.ID == id })
	if i < 0 {
		return Figure{}, false
	}
	return c.roster[i], true
}

func (c *cast) fits(l look, want string) bool {
	f, ok := c.figure(l.avatar)
	return ok && (want == "" || f.Gender == want || !c.has(want)) && slices.Contains(voice.Voices(f.Gender), l.voice)
}

func (c *cast) has(gender string) bool {
	return slices.ContainsFunc(c.roster, func(f Figure) bool { return f.Gender == gender })
}

func (c *cast) women() (n int) {
	for _, l := range c.looks {
		if f, _ := c.figure(l.avatar); f.Gender == "f" {
			n++
		}
	}
	return n
}

// use counts how often a figure or a voice is there, in a room and in the whole keep.
type use struct{ room, keep int }

func (u use) by(near bool) use {
	if near {
		u.room++
	}
	u.keep++
	return u
}

func (u use) compare(v use) int {
	return cmp.Or(cmp.Compare(u.room, v.room), cmp.Compare(u.keep, v.keep))
}

// keep forgets the windows that are gone.
func (c *cast) keep(live map[string]bool) {
	maps.DeleteFunc(c.looks, func(id string, _ look) bool { return !live[id] })
}
