package world

import (
	"fmt"
	"hash/fnv"
	"math"
	"strings"
)

// ansiAccents are the colour names that tuios takes for an accent, in shades that glow well in the dark.
var ansiAccents = map[string]string{
	"black": "#5b6270", "red": "#ef5350", "green": "#66bb6a", "yellow": "#ffca28",
	"blue": "#42a5f5", "purple": "#ab47bc", "magenta": "#ab47bc", "cyan": "#26c6da", "white": "#cfd8dc",
	"brightblack": "#78909c", "brightred": "#ff7043", "brightgreen": "#9ccc65", "brightyellow": "#ffee58",
	"brightblue": "#4fc3f7", "brightpurple": "#ce93d8", "brightmagenta": "#f06292", "brightcyan": "#4dd0e1",
	"brightwhite": "#eceff1",
}

// accent returns a session's colour as #rrggbb. A session without one gets a colour from its name.
func accent(value, name string) string {
	key := strings.NewReplacer(" ", "", "-", "", "_", "").Replace(strings.ToLower(strings.TrimSpace(value)))
	if hex, ok := ansiAccents[key]; ok {
		return hex
	}
	if hex, ok := hexColor(key); ok {
		return hex
	}
	return hslHex(float64(hash("accent", name)%360), 0.68, 0.62)
}

func hexColor(s string) (string, bool) {
	digits, ok := strings.CutPrefix(s, "#")
	if !ok || strings.Trim(digits, "0123456789abcdef") != "" {
		return "", false
	}
	switch len(digits) {
	case 6:
		return s, true
	case 3:
		return fmt.Sprintf("#%c%c%c%c%c%c", digits[0], digits[0], digits[1], digits[1], digits[2], digits[2]), true
	}
	return "", false
}

func hslHex(h, s, l float64) string {
	c := (1 - math.Abs(2*l-1)) * s
	x := c * (1 - math.Abs(math.Mod(h/60, 2)-1))
	m := l - c/2
	var r, g, b float64
	switch int(h / 60) {
	case 0:
		r, g = c, x
	case 1:
		r, g = x, c
	case 2:
		g, b = c, x
	case 3:
		g, b = x, c
	case 4:
		r, b = x, c
	default:
		r, b = c, x
	}
	to := func(v float64) int { return int(math.Round((v + m) * 255)) }
	return fmt.Sprintf("#%02x%02x%02x", to(r), to(g), to(b))
}

// hash gives a stable number for some strings.
func hash(parts ...string) uint64 {
	h := fnv.New64a()
	for _, p := range parts {
		_, _ = h.Write([]byte(p))
		_, _ = h.Write([]byte{0})
	}
	// FNV mixes the last bytes badly into the low bits, which a modulo reads.
	v := h.Sum64()
	v ^= v >> 33
	v *= 0xff51afd7ed558ccd
	v ^= v >> 33
	return v
}
