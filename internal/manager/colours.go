package manager

import (
	"regexp"
	"strings"
)

var hexColour = regexp.MustCompile(`^#?([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6})$`)

// colours are the plain words for an accent.
var colours = map[string]string{
	"red": "#E5383B", "crimson": "#C81D3A", "scarlet": "#FF3B1F", "orange": "#FF8A1E", "amber": "#FFB01E", "gold": "#E8B923", "golden": "#E8B923",
	"yellow": "#FFD93B", "lime": "#A6E22E", "green": "#3BC46A", "emerald": "#1FAF6B", "mint": "#7BE0A0", "olive": "#8A9A3B", "teal": "#1FA7A0",
	"turquoise": "#2FD0C8", "cyan": "#3BD5F0", "blue": "#3B82F6", "navy": "#2B4A9B", "indigo": "#5B50E6", "violet": "#8B5CF6", "purple": "#9B4DE0",
	"lavender": "#B7A3F0", "magenta": "#E03BC0", "pink": "#FF7AB6", "rose": "#F0567A", "coral": "#FF7F61", "copper": "#C87941", "bronze": "#B08040",
	"brown": "#9A6A43", "white": "#F2F0E8", "ivory": "#F0E6CE", "silver": "#C3CAD3", "grey": "#9AA0A6", "gray": "#9AA0A6",
}

// colourOf reads a colour as #RRGGBB.
func colourOf(s string) (string, bool) {
	s = strings.ToLower(strings.TrimSpace(s))
	if hex, ok := colours[s]; ok {
		return hex, true
	}
	if !hexColour.MatchString(s) {
		return "", false
	}
	s = strings.ToUpper(strings.TrimPrefix(s, "#"))
	if len(s) == 3 {
		s = string([]byte{s[0], s[0], s[1], s[1], s[2], s[2]})
	}
	return "#" + s, true
}
