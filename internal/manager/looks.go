package manager

import (
	_ "embed"
	"encoding/json"
	"fmt"
	"maps"
	"math"
	"reflect"
	"slices"
	"strconv"
	"strings"
)

// The space of a room, inside its walls. docs/DESIGN.md has the contract.
const (
	wallX, frontZ, backZ = 6.2, -0.3, -19.7
	topY                 = 5.8
	// The way in stays free up to this height.
	entryX, entryZ, entryY = 1.6, -3.0, 2.4

	maxProps           = 40
	minScale, maxScale = 0.2, 4.0
)

// themes are the ids of docs/DESIGN.md, with the words that people use for them. The first is said out loud.
var themes = []struct {
	id    string
	words []string
}{
	{"great_hall", []string{"great hall", "grand hall", "banquet hall", "throne room", "dining hall"}},
	{"alchemy_lab", []string{"alchemy lab", "alchemist lab", "laboratory", "chemistry lab", "alchemy", "lab"}},
	{"reactor_crypt", []string{"reactor crypt", "reactor room", "reactor", "crypt", "core room"}},
	{"archive", []string{"archive", "library", "book room", "reading room", "archives"}},
	{"signals_room", []string{"signals room", "signal room", "radio room", "listening post", "signals"}},
	{"foundry", []string{"foundry", "forge", "smithy", "machine shop", "workshop"}},
	{"observatory", []string{"observatory", "planetarium", "star dome", "star room"}},
	{"glasshouse", []string{"greenhouse", "glasshouse", "glass house", "green house", "orangery", "conservatory", "winter garden", "garden"}},
}

func themeIDs() []string {
	ids := make([]string, len(themes))
	for i, t := range themes {
		ids[i] = t.id
	}
	return ids
}

func themeWord(id string) string {
	for _, t := range themes {
		if t.id == id {
			return t.words[0]
		}
	}
	return id
}

// themeOf finds a theme by its id or by a word for it.
func themeOf(s string) (string, bool) {
	s = strings.Join(strings.Fields(strings.NewReplacer("_", " ", "-", " ").Replace(strings.ToLower(s))), " ")
	for _, t := range themes {
		if s == strings.ReplaceAll(t.id, "_", " ") || slices.Contains(t.words, s) {
			return t.id, true
		}
	}
	return "", false
}

//go:generate go run catalog_gen.go

//go:embed catalog.json
var catalogJSON []byte

// box is a bounding box: x, y, z of the lowest corner, then its size.
type box [6]float64

var catalog = func() map[string]box {
	var c map[string]box
	if err := json.Unmarshal(catalogJSON, &c); err != nil {
		panic("manager: the embedded catalog is broken: " + err.Error())
	}
	return c
}()

// hangs says that a prop is fixed to the ceiling.
func (b box) hangs() bool { return b[4] > 0.3 && b[1]+b[4] < 0.05 }

// Prop is a thing that somebody put in a room.
type Prop struct {
	Key   string     `json:"key"`
	ID    string     `json:"id"`
	Pos   [3]float64 `json:"pos"`
	Yaw   float64    `json:"yaw"`
	Scale float64    `json:"scale"`
}

// Look is how a room differs from its theme. What is missing means the theme's own value.
// A Look does not change: every step makes a new one.
type Look struct {
	Theme      string   `json:"theme,omitempty"`
	Accent     string   `json:"accent,omitempty"`
	Brightness *float64 `json:"brightness,omitempty"`
	Warmth     *float64 `json:"warmth,omitempty"`
	Fog        *float64 `json:"fog,omitempty"`
	Name       string   `json:"name,omitempty"`
	Motto      string   `json:"motto,omitempty"`
	Props      []Prop   `json:"props,omitempty"`
}

func (l Look) empty() bool { return l.equal(Look{}) }

func (l Look) equal(o Look) bool {
	if len(l.Props) == 0 && len(o.Props) == 0 {
		l.Props, o.Props = nil, nil
	}
	return reflect.DeepEqual(l, o)
}

// light is a number of a look with its limits and the theme's own value.
type light struct {
	low, high, own float64
}

var lights = map[string]light{
	"brightness": {0.4, 1.6, 1},
	"warmth":     {-1, 1, 0},
	"fog":        {0, 2, 1},
}

func (l *Look) light(key string) **float64 {
	switch key {
	case "brightness":
		return &l.Brightness
	case "warmth":
		return &l.Warmth
	}
	return &l.Fog
}

// merge puts a partial look over l. A null takes a key back to the theme's own. notes say what was put right.
func (l Look) merge(patch json.RawMessage) (out Look, notes []string, err error) {
	if s := strings.TrimSpace(string(patch)); s == "null" {
		return Look{}, nil, nil
	}
	o, err := parseObject(patch)
	if err != nil {
		return l, nil, refuse("bad_look", "A look is an object with some of theme, accent, brightness, warmth, fog, name, motto and props.")
	}
	out = l
	for _, key := range o.keys {
		raw := o.vals[key]
		null := string(raw) == "null"
		switch key {
		case "theme":
			out.Theme = ""
			if s, err := readText(raw); !null {
				id, ok := themeOf(s)
				if err != nil || !ok {
					return l, nil, refuse("no_such_theme", "There is no theme %s. There are %s.", raw, strings.Join(themeIDs(), ", "))
				}
				out.Theme = id
			}
		case "accent":
			out.Accent = ""
			if s, err := readText(raw); !null {
				hex, ok := colourOf(s)
				if err != nil || !ok {
					return l, nil, refuse("no_such_colour", "%s is not a colour. Give one as #RRGGBB, or a plain word such as teal.", raw)
				}
				out.Accent = hex
			}
		case "brightness", "warmth", "fog":
			at := out.light(key)
			*at = nil
			if !null {
				v, note, err := lights[key].clamp(key, raw)
				if err != nil {
					return l, nil, err
				}
				*at = &v
				notes = append(notes, note...)
			}
		case "name", "motto":
			at, limit := &out.Name, maxRoomName
			if key == "motto" {
				at, limit = &out.Motto, maxMotto
			}
			*at = ""
			if !null {
				s, err := readText(raw)
				if err != nil {
					return l, nil, refuse("bad_look", "The %s of a room is a text.", key)
				}
				*at = cut(oneLine(noMarkup.Replace(s)), limit)
			}
		case "props":
			out.Props = nil
			if !null {
				props, more, err := readProps(raw)
				if err != nil {
					return l, nil, err
				}
				out.Props = props
				notes = append(notes, more...)
			}
		default:
			notes = append(notes, fmt.Sprintf("a look has no %q, so that was left out", cut(oneLine(key), 40)))
		}
	}
	return out, notes, nil
}

func (r light) clamp(key string, raw json.RawMessage) (float64, []string, error) {
	v, ok := readNumber(raw)
	if !ok {
		return 0, nil, refuse("bad_look", "%s is a number from %g to %g.", key, r.low, r.high)
	}
	if c := min(max(v, r.low), r.high); c != v {
		return c, []string{fmt.Sprintf("%s goes from %g to %g, so it is %g", key, r.low, r.high, c)}, nil
	}
	return round(v), nil, nil
}

// noMarkup keeps a sign from being read as BBCode or HTML.
var noMarkup = strings.NewReplacer("[", "", "]", "", "<", "", ">", "")

// readNumber takes a number, also one in quotes, because models do that.
func readNumber(raw json.RawMessage) (float64, bool) {
	s := strings.TrimSpace(strings.Trim(string(raw), `"`))
	v, err := strconv.ParseFloat(s, 64)
	return v, err == nil && !math.IsNaN(v) && !math.IsInf(v, 0)
}

func round(v float64) float64 { return math.Round(v*1000) / 1000 }

func readProps(raw json.RawMessage) (props []Prop, notes []string, err error) {
	var list []json.RawMessage
	if json.Unmarshal(raw, &list) != nil {
		return nil, nil, refuse("bad_look", "props is a list.")
	}
	if len(list) > maxProps {
		return nil, nil, refuse("too_many_props", "A room holds at most %d props.", maxProps)
	}
	taken := map[string]bool{}
	for _, raw := range list {
		p, note, err := readProp(raw, Prop{Scale: 1})
		if err != nil {
			return nil, nil, err
		}
		if p.Key == "" || taken[p.Key] {
			p.Key = freeKey(func(k string) bool { return taken[k] })
		}
		taken[p.Key] = true
		props = append(props, p)
		notes = append(notes, note...)
	}
	return props, notes, nil
}

func freeKey(taken func(string) bool) string {
	for i := 1; ; i++ {
		if k := "p" + strconv.Itoa(i); !taken(k) {
			return k
		}
	}
}

// readProp puts what raw says over p, and moves it to where it may stand.
func readProp(raw json.RawMessage, p Prop) (Prop, []string, error) {
	o, err := parseObject(raw)
	if err != nil {
		return p, nil, refuse("bad_prop", "A prop is an object with id, pos, yaw and scale.")
	}
	if v, ok := o.vals["key"]; ok {
		if s, err := readText(v); err == nil && idWord.MatchString(s) && len(s) <= 40 {
			p.Key = s
		}
	}
	if v, ok := o.vals["id"]; ok {
		s, _ := readText(v)
		id, ok := propOf(s)
		if !ok {
			return p, nil, refuse("no_such_prop", "There is no prop %s.%s", v, didYouMean(s, slices.Sorted(maps.Keys(catalog))))
		}
		p.ID = id
	}
	if p.ID == "" {
		return p, nil, refuse("bad_prop", "A prop needs an id from the catalog.")
	}
	if v, ok := o.vals["pos"]; ok {
		var pos []json.RawMessage
		if json.Unmarshal(v, &pos) != nil || len(pos) != 3 {
			return p, nil, refuse("bad_prop", "pos is a list of three numbers: x to the right, y up, z to the back is negative.")
		}
		for i := range pos {
			n, ok := readNumber(pos[i])
			if !ok {
				return p, nil, refuse("bad_prop", "pos is a list of three numbers.")
			}
			p.Pos[i] = n
		}
	}
	for key, at := range map[string]*float64{"yaw": &p.Yaw, "scale": &p.Scale} {
		if v, ok := o.vals[key]; ok && string(v) != "null" {
			n, ok := readNumber(v)
			if !ok {
				return p, nil, refuse("bad_prop", "%s is a number.", key)
			}
			*at = n
		}
	}
	fitted, note := p.fit()
	return fitted, note, nil
}

// propOf finds a prop by its id, forgiving about case and a missing number at the end.
func propOf(s string) (string, bool) {
	s = strings.ReplaceAll(strings.ToLower(strings.TrimSpace(s)), " ", "_")
	if _, ok := catalog[s]; ok {
		return s, true
	}
	if _, ok := catalog[s+"_01"]; ok {
		return s + "_01", true
	}
	return "", false
}

// footprint is what a prop covers when it stands at the origin, turned and scaled.
type footprint struct{ x0, x1, y0, y1, z0, z1 float64 }

func (p Prop) footprint() footprint {
	b := catalog[p.ID]
	sin, cos := math.Sincos(p.Yaw * math.Pi / 180)
	f := footprint{x0: math.Inf(1), x1: math.Inf(-1), z0: math.Inf(1), z1: math.Inf(-1), y0: b[1] * p.Scale, y1: (b[1] + b[4]) * p.Scale}
	for _, x := range []float64{b[0], b[0] + b[3]} {
		for _, z := range []float64{b[2], b[2] + b[5]} {
			rx, rz := (x*cos+z*sin)*p.Scale, (z*cos-x*sin)*p.Scale
			f.x0, f.x1 = min(f.x0, rx), max(f.x1, rx)
			f.z0, f.z1 = min(f.z0, rz), max(f.z1, rz)
		}
	}
	return f
}

// fit moves a prop into the room and out of the way in. One that is too large gets smaller.
func (p Prop) fit() (Prop, []string) {
	was := p
	// Everything is rounded before it is measured, so that a place that was found fits when it comes back.
	p.Yaw = math.Mod(round(math.Mod(p.Yaw, 360)+360), 360)
	if p.Scale == 0 {
		p.Scale = 1
	}
	p.Scale = round(min(max(p.Scale, minScale), maxScale))
	at, y, ok := [2]float64{}, 0.0, false
	for {
		// One that is too large for a free way in gets smaller too.
		if at, y, ok = p.shrink(); ok || p.Scale <= minScale {
			break
		}
		p.Scale = round(max(0.8*p.Scale, minScale))
	}
	p.Pos = [3]float64{round(at[0]), y, round(at[1])}
	if math.Abs(p.Pos[0]-was.Pos[0]) > 0.01 || math.Abs(p.Pos[1]-was.Pos[1]) > 0.01 || math.Abs(p.Pos[2]-was.Pos[2]) > 0.01 ||
		math.Abs(p.Scale-was.Scale) > 0.01 {
		return p, []string{fmt.Sprintf("%s fits at %g, %g, %g with scale %g", p.ID, p.Pos[0], p.Pos[1], p.Pos[2], p.Scale)}
	}
	return p, nil
}

// shrink makes a prop small enough for the walls, and gives the nearest place for it: x and z, and the height.
// ok is false when it still stands in the way in.
func (p *Prop) shrink() (at [2]float64, height float64, ok bool) {
	f := p.footprint()
	if s := min((2*wallX-0.1)/(f.x1-f.x0), (frontZ-backZ-0.1)/(f.z1-f.z0), (topY-0.1)/(f.y1-f.y0)); s < 1 {
		p.Scale = math.Floor(p.Scale*s*1000) / 1000
		f = p.footprint()
	}
	x := min(max(p.Pos[0], -wallX-f.x0), wallX-f.x1)
	z := min(max(p.Pos[2], backZ-f.z0), frontZ-f.z1)
	// The origin of a hanging prop is at the top, and that of most others a hair above the bottom.
	y := round(min(max(p.Pos[1], 0, -0.05-f.y0), topY-f.y1))
	at = [2]float64{x, z}
	best := math.Inf(1)
	if x+f.x1 <= -entryX || x+f.x0 >= entryX || z+f.z1 <= entryZ || y+f.y0 >= entryY {
		best = 0
	} else {
		left, right, back := -entryX-f.x1, entryX-f.x0, entryZ-f.z1
		if d := x - left; left+f.x0 >= -wallX && d < best {
			best, at = d, [2]float64{left, z}
		}
		if d := right - x; right+f.x1 <= wallX && d < best {
			best, at = d, [2]float64{right, z}
		}
		if d := z - back; back+f.z0 >= backZ && d < best {
			best, at = d, [2]float64{x, back}
		}
	}
	return at, y, !math.IsInf(best, 1)
}

func (p Prop) touches(o Prop) bool {
	a, b := p.footprint(), o.footprint()
	apart := func(p0, a0, a1, q0, b0, b1 float64) bool { return p0+a1 <= q0+b0 || q0+b1 <= p0+a0 }
	return !apart(p.Pos[0], a.x0, a.x1, o.Pos[0], b.x0, b.x1) &&
		!apart(p.Pos[1], a.y0, a.y1, o.Pos[1], b.y0, b.y1) &&
		!apart(p.Pos[2], a.z0, a.z1, o.Pos[2], b.z0, b.z1)
}

// places are the words for where a prop may go when nobody gives a position.
var places = []string{"door", "left", "right", "back", "middle"}

// put finds a free place for a prop: along the sides, in front of what the theme keeps at the walls.
func (l Look) put(p Prop, place string) Prop {
	if p.Scale == 0 {
		p.Scale = 1
	}
	const aisle = 4.9 // The theme's own things stand behind this.
	turned := func(yaw float64) footprint { p := p; p.Yaw = yaw; return p.footprint() }
	atLeft, atRight := -aisle-turned(90).x0, aisle-turned(270).x1
	left := func(z float64) (float64, float64, float64) { return atLeft, z, 90 }
	right := func(z float64) (float64, float64, float64) { return atRight, z, 270 }
	type spot struct{ x, z, yaw float64 }
	var spots []spot
	add := func(x, z, yaw float64) { spots = append(spots, spot{x, z, yaw}) }
	sides := func(from, to float64, l, r bool) {
		for z := from; z > to; z -= 1.3 {
			if l {
				add(left(z))
			}
			if r {
				add(right(z))
			}
		}
	}
	switch place {
	case "door":
		add(-2.4, -1.6, 0)
		add(2.4, -1.6, 0)
		sides(-1.2, -5, true, true)
	case "left":
		sides(-3.2, -14, true, false)
	case "right":
		sides(-3.2, -14, false, true)
	case "back":
		for _, x := range []float64{-3.6, 3.6, -2.2, 2.2, -4.8, 4.8} {
			add(x, -14.4, 0)
		}
	case "middle":
		for z := -6.0; z > -14; z -= 1.5 {
			add(0, z, 0)
		}
	}
	sides(-3.2, -14, true, true)
	y := 0.0
	if catalog[p.ID].hangs() {
		y = 4.2
	}
	for i, s := range spots {
		p.Pos, p.Yaw = [3]float64{s.x, y, s.z}, s.yaw
		fitted, _ := p.fit()
		if i == len(spots)-1 || !slices.ContainsFunc(l.Props, fitted.touches) {
			return fitted
		}
	}
	return p
}
