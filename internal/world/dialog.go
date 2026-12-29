package world

import (
	"context"
	"regexp"
	"slices"
	"strconv"
	"strings"
	"unicode"
	"unicode/utf8"

	"quarterlife/internal/tuios"
)

// onceAnswers are the answers that allow or refuse only what is asked now.
var onceAnswers = []string{"yes", "y", "ok", "yes, proceed", "proceed", "yes, continue", "continue", "yes, once", "yes, allow once", "allow once",
	"allow", "approve", "approve once", "accept", "run", "run once", "yes, and manually approve edits", "yes, manually approve edits"}

// lasting finds the words of answers that allow more than what is asked now.
var lasting = regexp.MustCompile(`(?i)\b(?:always|don['’]?t ask|do not ask|never ask|without asking|from now on|forever|permanent\w*|hours?|minutes?|conversation|session|all|any|every\w*|anything|auto\w*|remember|` +
	`bypass\w*|skip|full access|trust|yolo)\b`)

// refusing reports whether an answer turns something down.
func refusing(label string) bool {
	first, _, _ := strings.Cut(strings.TrimRight(label, ".,"), " ")
	return slices.Contains([]string{"no", "n", "deny", "reject", "cancel", "decline"}, strings.TrimRight(first, ".,"))
}

// mayLast reports whether an answer may allow more than what is asked now. Where the prompt is about allowing something,
// that is every answer that is not known to be for once.
func mayLast(label string, strict bool) bool {
	if lasting.MatchString(label) {
		return true
	}
	label = strings.ToLower(strings.TrimSpace(label))
	if i := strings.LastIndex(label, " ("); i > 0 && strings.HasSuffix(label, ")") && len(label)-i <= len(" (enter)") {
		label = label[:i] // The key that some print after the answer.
	}
	return strict && !refusing(label) && !slices.Contains(onceAnswers, strings.TrimRight(label, "."))
}

var agrees = regexp.MustCompile(`(?i)^(?:yes|allow|approve|accept|trust|proceed|run|always)\b`)

// allows reports whether an answer to a dialog can allow something. Otherwise it is a question with answers of its own.
func allows(peek tuios.Peek) bool {
	return slices.Contains(peek.Actions, "approve") || slices.ContainsFunc(peek.Options, func(o tuios.Option) bool { return agrees.MatchString(line(o.Label, maxOption)) })
}

var numbered = regexp.MustCompile(`^[^\pL\pN\[]*(?:([0-9]{1,2})[.)]|\[([0-9]{1,2})\])\s+(\S.*)$`)

// wholeOption returns the text of an option with the lines into which it was broken on the screen. TUIOS gives only the
// first of them. It is "" when the option is not found there.
func wholeOption(lines []string, o tuios.Option) string {
	for i, l := range slices.Backward(lines) {
		m := numbered.FindStringSubmatch(unframed(l))
		if m == nil || m[1]+m[2] != strconv.Itoa(o.N) || !strings.HasPrefix(m[3], strings.TrimRight(o.Label, "…")) {
			continue
		}
		text := m[3]
		for _, more := range lines[i+1:] {
			if more = unframed(more); more == "" || numbered.MatchString(more) {
				break
			}
			text += " " + more
		}
		return text
	}
	return ""
}

// unframed takes off the frame that is drawn around a line.
func unframed(l string) string {
	return strings.TrimFunc(l, func(r rune) bool { return unicode.IsSpace(r) || r >= 0x2500 && r <= 0x259f })
}

// alwaysOnScreen says what approve_always covers in a dialog on the screen: the words of the option that it presses. TUIOS
// does not say which that is, so there has to be only one that it can be.
func alwaysOnScreen(peek tuios.Peek) []string {
	var found []string
	for _, o := range peek.Options {
		if mayLast(line(o.Label, maxOption), true) {
			found = append(found, wholeOption(peek.Lines, o))
		}
	}
	if len(found) != 1 || !mayLast(found[0], false) {
		return nil
	}
	return found
}

// approvesForGood reports whether the plain approve would press an option that allows more than this once. An older TUIOS
// takes the first that begins with "Yes". Trusting a folder is the one thing that can only be allowed for good.
func approvesForGood(peek tuios.Peek) bool {
	for _, o := range peek.Options {
		if label := strings.ToLower(line(o.Label, maxOption)); strings.HasPrefix(label, "yes") {
			return lasting.MatchString(label) && !strings.Contains(label, "trust")
		}
	}
	return false
}

// findTop is for an older TUIOS, which does not say whether a prompt is whole, and gives only the last lines of a dialog:
// a command of ten lines loses its first ones without a word. The rest is read from the screen, up to where the dialog
// begins. When that is not to be seen, the prompt is not whole.
func (l *Live) findTop(ctx context.Context, at desk, peek *tuios.Peek) error {
	var out tuios.Content
	err := l.call(ctx, "capture-pane", tuios.Params{"session": at.session, "window": at.pane}, &out)
	if err != nil && tuios.Code(err) == "" {
		return err
	}
	l.refused("capture-pane", err)
	screen, _ := steady(strings.Split(out.Content, "\n"))
	rows, found := wholeDialog(screen, peek.Lines)
	if found {
		peek.Lines = rows
	}
	missing := !found
	peek.Partial = &missing
	return nil
}

// steady takes off the wheel that some agents turn below a dialog, because with it every look would find another prompt.
// turns says that there was one. From the last option upwards nothing is taken away: that is what the person has to read.
func steady(rows []string) (out []string, turns bool) {
	last := lastIndex(rows, func(r string) bool { return numbered.MatchString(unframed(r)) })
	out = slices.Clone(rows)
	for i := last + 1; last >= 0 && i < len(out); i++ {
		if r, n := utf8.DecodeRuneInString(strings.TrimSpace(out[i])); r > 0x2800 && r <= 0x28ff {
			out[i], turns = strings.TrimSpace(strings.TrimSpace(out[i])[n:]), true
		}
	}
	return out, turns
}

// codexAsks begins a dialog of Codex, which draws no frame and no line above it.
var codexAsks = regexp.MustCompile(`^  (?:Would you like to (?:run|make|grant)|Do you trust the contents|Trust this folder|Allow command)`)

// folded is what an agent writes where it leaves out a part of a dialog that is too high for its pane, and cutOff what it
// writes above the answers alone.
var (
	folded = regexp.MustCompile(`(?i)(?:…|\.\.\.|↑|↓)\s*\+?[0-9]+ (?:more )?(?:lines|rows)|show more lines`)
	cutOff = regexp.MustCompile(`(?i)(?:…|\.\.\.).*\b[0-9]+ (?:more )?(?:lines?|rows?) (?:hidden|omitted|truncated|not shown)|…$`)
)

// wholeDialog returns the rows of the screen that hold the dialog of which tail are the last lines. The text of a command
// is always set in, so it cannot draw what is taken for the top here. For Codex, where it can, the dialog begins at the
// first of such rows, so there is rather too much to read than too little.
func wholeDialog(screen, tail []string) ([]string, bool) {
	blank := func(s string) bool { return unframed(s) == "" && !topLine(s) && !topOfBox(s) }
	var rows []string
	for _, r := range screen {
		rows = append(rows, strings.TrimRight(r, " "))
	}
	for len(rows) > 0 && blank(rows[len(rows)-1]) {
		rows = rows[:len(rows)-1]
	}
	first := len(rows) - 1
	for i, r := range slices.Backward(rows) {
		if m := numbered.FindStringSubmatch(unframed(r)); m != nil && m[1]+m[2] == "1" {
			first = i
			break
		}
	}
	top := -1
	framed := first >= 0 && strings.ContainsAny(firstRune(rows[first]), "│┃")
	if framed {
		top = lastIndex(rows[:first], topOfBox)
	} else if first >= 0 {
		if top = slices.IndexFunc(rows[:first], codexAsks.MatchString); top < 0 {
			top = lastIndex(rows[:first], topLine)
		}
	}
	if top < 0 {
		return nil, false
	}
	if rows = rows[top:]; topLine(rows[0]) {
		rows = rows[1:]
	}
	if slices.ContainsFunc(rows, folded.MatchString) || slices.ContainsFunc(rows[:first-top], func(r string) bool { return cutOff.MatchString(unframed(r)) }) {
		return nil, false
	}
	// The screen may show another prompt by now.
	words := func(from []string) (out []string) {
		for _, r := range from {
			if r = unframed(r); r != "" {
				out = append(out, r)
			}
		}
		return out
	}
	have, want := words(rows), words(tail)
	n := min(len(have), len(want))
	if framed { // The frame is wider than the glass of the game.
		for i, r := range rows {
			rows[i] = strings.TrimRight(strings.TrimPrefix(strings.Trim(strings.TrimSpace(r), "│┃"), " "), " ─╭╮╰╯┌┐└┘")
		}
		rows = rows[1:]
	}
	return rows, n > 0 && slices.Equal(have[len(have)-n:], want[len(want)-n:])
}

func lastIndex(rows []string, is func(string) bool) int {
	for i, r := range slices.Backward(rows) {
		if is(r) {
			return i
		}
	}
	return -1
}

// topLine reports whether a row is the line across the pane that Claude Code draws above a dialog.
func topLine(row string) bool {
	return utf8.RuneCountInString(row) >= 20 && strings.Trim(row, "─") == ""
}

// topOfBox reports whether a row is the upper side of a box.
func topOfBox(row string) bool {
	row = strings.TrimSpace(row)
	return strings.HasPrefix(row, "╭") || strings.HasPrefix(row, "┌")
}

func firstRune(s string) string {
	for _, r := range strings.TrimSpace(s) {
		return string(r)
	}
	return ""
}
