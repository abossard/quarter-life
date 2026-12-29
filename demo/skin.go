package demo

import (
	"fmt"
	"strings"
	"time"
	"unicode/utf8"
)

// skin draws the screen of one kind of agent. The lower part of each follows what tuios looks for on the
// screen of the real program, so that states and prompts are read the way they are read there.
type skin struct {
	harness string
	color   string
	bullet  string // before what the agent says or does
	prompt  string // before what the person says
	verbs   []string
}

var skins = map[string]skin{
	"claude-code": {"claude-code", orange, "●", "❯", []string{"Hoisting", "Pondering", "Masoning", "Scrivening", "Tinkering", "Percolating"}},
	"codex":       {"codex", cyan, "•", "›", []string{"Working"}},
	"gemini-cli":  {"gemini-cli", blue, "✦", ">", []string{"Consulting the charts", "Polishing the lens", "Counting the stars"}},
	"opencode":    {"opencode", violet, "◆", "┃", []string{"Build"}},
}

// view is what the lower part of the screen shows.
type view struct {
	width   int
	working bool
	verb    string
	since   time.Duration
	frame   int
	tokens  int
	draft   string
	queued  int
}

// box returns the lower part of the screen and the cursor's place in it.
func (s skin) box(v view) (lines []string, x, y int) {
	switch s.harness {
	case "codex":
		return s.codexBox(v)
	case "gemini-cli":
		return s.geminiBox(v)
	case "opencode":
		return s.opencodeBox(v)
	}
	return s.claudeBox(v)
}

func seconds(d time.Duration) string { return fmt.Sprintf("%ds", max(int(d.Seconds()), 1)) }

func draftTail(draft string, width int) string {
	r := []rune(strings.ReplaceAll(draft, "\n", " "))
	return string(r[max(len(r)-width, 0):])
}

var stars = []string{"·", "✢", "✳", "✶", "✻", "✽"}

func (s skin) claudeBox(v view) (lines []string, x, y int) {
	if v.working {
		lines = append(lines, "", fmt.Sprintf("%s %s", paint(orange, stars[v.frame%len(stars)]+" "+v.verb+"…"),
			paint(grey, fmt.Sprintf("(%s · ↑ %.1fk tokens · esc to interrupt)", seconds(v.since), float64(v.tokens)/1000))))
	}
	if v.queued > 0 {
		lines = append(lines, paint(grey, fmt.Sprintf("  %d message waits for the end of this turn", v.queued)))
	}
	draft := draftTail(v.draft, v.width-4)
	rule := paint(grey, strings.Repeat("─", v.width))
	lines = append(lines, "", rule, "❯ "+draft, rule)
	x, y = 2+utf8.RuneCountInString(draft), len(lines)-2
	if v.working {
		lines = append(lines, paint(amber, "  ⏵⏵ accept edits on")+paint(grey, " · esc to interrupt"))
	} else {
		lines = append(lines, paint(amber, "  ⏵⏵ accept edits on")+paint(grey, " · ? for shortcuts"))
	}
	return lines, x, y
}

func (s skin) codexBox(v view) (lines []string, x, y int) {
	if v.working {
		lines = append(lines, "", fmt.Sprintf("%s %s", paint(bold, "• "+v.verb), paint(grey, "("+seconds(v.since)+" • esc to interrupt)")))
	}
	draft := draftTail(v.draft, v.width-4)
	shown := draft
	if draft == "" {
		shown = paint(grey, "Ask Codex to do anything")
	}
	lines = append(lines, "", "› "+shown, "", paint(grey, "  ? for shortcuts"))
	return lines, 2 + utf8.RuneCountInString(draft), len(lines) - 3
}

var dots = []string{"⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏"}

func (s skin) geminiBox(v view) (lines []string, x, y int) {
	if v.working {
		lines = append(lines, "", fmt.Sprintf("%s %s", paint(blue, dots[v.frame%len(dots)]+" "+v.verb), paint(grey, "(esc to cancel, "+seconds(v.since)+")")))
	}
	inner := v.width - 4
	draft := draftTail(v.draft, inner-3)
	shown := pad(draft, inner-2)
	if draft == "" {
		shown = paint(grey, pad("Type your message or @path/to/file", inner-2))
	}
	edge := func(l, r string) string { return paint(blue, l+strings.Repeat("─", v.width-2)+r) }
	lines = append(lines, "", edge("╭", "╮"), paint(blue, "│")+" > "+shown+paint(blue, " │"), edge("╰", "╯"),
		paint(grey, " "+pad("~/keep", 24)+"no sandbox"))
	return lines, 4 + utf8.RuneCountInString(draft), len(lines) - 3
}

func (s skin) opencodeBox(v view) (lines []string, x, y int) {
	bar := paint(violet, " ┃")
	draft := draftTail(v.draft, v.width-6)
	shown := draft
	if draft == "" {
		shown = paint(grey, `Ask anything… "Fix a TODO in the codebase"`)
	}
	lines = append(lines, "", paint(grey, "  ▣ Build"), bar, bar+" "+shown, bar, bar+" "+paint(violet, "Build")+paint(grey, " · demo"),
		paint(violet, " ╹"+strings.Repeat("▀", max(v.width-4, 8))))
	y = len(lines) - 4
	if v.working {
		const cells = 8
		at := v.frame % cells
		lines = append(lines, " "+paint(violet, strings.Repeat("⬝", at)+"■■■■"[:3*min(4, cells-at)]+strings.Repeat("⬝", max(cells-at-4, 0)))+paint(grey, " esc interrupt"))
	} else {
		lines = append(lines, paint(grey, pad("  ~/keep", 24)+"tab agents  ctrl+p commands"))
	}
	return lines, 3 + utf8.RuneCountInString(draft), y
}

// dialog is a question that stops an agent.
type dialog struct {
	title   string
	body    []string
	ask     string
	options []string
	// free lets the person type an answer of their own.
	free bool
}

// lower draws a dialog in place of the box.
func (s skin) dialog(d dialog, v view, picked int, draft string) []string {
	mark := func(i int, label string) string {
		l := fmt.Sprintf("%d. %s", i+1, label)
		on := map[string]string{"codex": "› ", "gemini-cli": "● "}[s.harness]
		if on == "" {
			on = "❯ "
		}
		if i == picked {
			return paint(s.color, on+l)
		}
		return "  " + l
	}
	var lines []string
	switch s.harness {
	case "codex":
		lines = append(lines, "", paint(bold, "  "+d.ask), "")
		for _, l := range d.body {
			lines = append(lines, "  "+paint(cyan, clip(l, v.width-4)))
		}
		lines = append(lines, "")
		for i, o := range d.options {
			lines = append(lines, mark(i, o))
		}
		return append(lines, "", paint(grey, "  Press enter to confirm or esc to cancel"))
	case "gemini-cli":
		side := paint(amber, "│")
		lines = append(lines, "", paint(amber, "╭"+strings.Repeat("─", v.width-2)+"╮"), side+" "+paint(bold, d.title))
		for _, l := range d.body {
			lines = append(lines, side+" "+clip(l, v.width-4))
		}
		lines = append(lines, side+" "+d.ask)
		for i, o := range d.options {
			lines = append(lines, side+" "+mark(i, o))
		}
		return append(lines, paint(amber, "╰"+strings.Repeat("─", v.width-2)+"╯"), paint(grey, " waiting for user confirmation"))
	}
	lines = append(lines, "", paint(s.color, strings.Repeat("─", v.width)), " "+paint(bold+s.color, d.title), "")
	for _, l := range d.body {
		lines = append(lines, "   "+clip(l, v.width-6))
	}
	if len(d.body) > 0 {
		lines = append(lines, "")
	}
	lines = append(lines, " "+d.ask)
	for i, o := range d.options {
		lines = append(lines, " "+mark(i, o))
	}
	if d.free {
		// tuios looks for these words to type an answer of the person's own.
		own, enter := "Type something else", "select"
		if draft != "" {
			own = draftTail(draft, v.width-10)
		}
		if picked == len(d.options) {
			enter = "submit"
		}
		lines = append(lines, " "+mark(len(d.options), own), "", paint(grey, " ↑/↓ to navigate · enter to "+enter+" · esc to cancel"))
	}
	return lines
}
