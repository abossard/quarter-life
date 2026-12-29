package world

import (
	_ "embed"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"slices"

	"quarterlife/internal/voice"
)

// Figure is a character model that an agent can look like.
type Figure struct {
	ID     string `json:"id"`
	Gender string `json:"gender"`
	// Harness lists the harness ids that this figure is meant for. Empty means any.
	Harness []string `json:"harness"`
	Role    string   `json:"role"`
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

// look is how one window's agent appears and sounds.
type look struct {
	avatar string
	voice  int
}

// cast gives each window a figure and a voice, and keeps them for as long as the window lives.
type cast struct {
	roster Roster
	looks  map[string]look
}

func newCast(r Roster) *cast { return &cast{roster: r, looks: map[string]look{}} }

// of returns the look of a window. others are the windows of its session, whose looks it avoids.
func (c *cast) of(window, harness string, others []string) look {
	if l, ok := c.looks[window]; ok {
		return l
	}
	near, anywhere, voices := map[string]bool{}, map[string]bool{}, map[int]bool{}
	for id, l := range c.looks {
		anywhere[l.avatar] = true
		if slices.Contains(others, id) {
			near[l.avatar], voices[l.voice] = true, true
		}
	}
	f := c.pick(window, harness, near, anywhere)
	l := look{avatar: f.ID}
	for try := range 16 {
		l.voice = voice.PickVoice(f.Gender, hash("voice", window, fmt.Sprint(try)))
		if !voices[l.voice] {
			break
		}
	}
	c.looks[window] = l
	return l
}

// pick takes the best figure that nobody in the session has: one meant for the harness that is new in the
// whole keep, else one meant for the harness, else one meant for any, else whoever is left.
// Ranking by a hash of window and figure keeps the choice when the roster grows.
func (c *cast) pick(window, harness string, near, anywhere map[string]bool) Figure {
	meant := func(f Figure) bool { return slices.Contains(f.Harness, harness) }
	for _, fits := range []func(Figure) bool{
		func(f Figure) bool { return meant(f) && !anywhere[f.ID] },
		func(f Figure) bool { return meant(f) && !near[f.ID] },
		func(f Figure) bool { return len(f.Harness) == 0 && !near[f.ID] },
		func(f Figure) bool { return !near[f.ID] },
		func(Figure) bool { return true },
	} {
		if f, ok := c.best(window, fits); ok {
			return f
		}
	}
	return Figure{}
}

func (c *cast) best(window string, fits func(Figure) bool) (best Figure, ok bool) {
	var top uint64
	for _, f := range c.roster {
		if !fits(f) {
			continue
		}
		if score := hash(window, f.ID); !ok || score > top {
			best, top, ok = f, score, true
		}
	}
	return best, ok
}

// keep forgets the windows that are gone.
func (c *cast) keep(live map[string]bool) {
	for id := range c.looks {
		if !live[id] {
			delete(c.looks, id)
		}
	}
}
