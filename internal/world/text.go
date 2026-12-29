package world

import (
	"strings"
	"unicode"
	"unicode/utf8"
)

// line makes text from a pane or an agent safe to draw on one line: valid UTF-8 without control
// characters or invisible ones that reorder or hide text, and at most limit characters.
func line(s string, limit int) string {
	s = strings.Map(func(r rune) rune {
		if r == '\n' || r == '\t' || r == '\r' {
			return ' '
		}
		return r
	}, s)
	return strings.TrimSpace(cut(visible(s), limit))
}

// block is line for text of many lines.
func block(s string, limit int) string {
	s = strings.NewReplacer("\r\n", "\n", "\t", "    ").Replace(s)
	parts := strings.Split(s, "\n")
	for i, p := range parts {
		parts[i] = strings.TrimRight(visible(p), " ")
	}
	return strings.TrimSpace(cut(strings.Join(parts, "\n"), limit))
}

// row cleans one row of a screen and keeps its indentation.
func row(s string, limit int) string {
	return strings.TrimRight(cut(visible(strings.ReplaceAll(s, "\t", "    ")), limit), " ")
}

func cut(s string, limit int) string {
	if utf8.RuneCountInString(s) <= limit {
		return s
	}
	return string([]rune(s)[:limit-1]) + "…"
}

func visible(s string) string {
	return strings.Map(func(r rune) rune {
		if hidden(r) {
			return -1
		}
		return r
	}, s)
}

// hidden reports a character that a person cannot see, or that changes how others are seen.
func hidden(r rune) bool {
	switch {
	case r == utf8.RuneError, unicode.IsControl(r):
		return true
	case r == 0x115f, r == 0x1160, r == 0x3164, r == 0xffa0, r == 0x2800:
		return true // They draw as a blank.
	}
	return unicode.In(r, unicode.Cf, unicode.Co, unicode.Zl, unicode.Zp)
}

// hidesText reports whether s holds something that a person would not see on the game's screen.
func hidesText(s string) bool {
	return strings.ContainsFunc(s, func(r rune) bool { return r != '\n' && r != '\t' && hidden(r) })
}
