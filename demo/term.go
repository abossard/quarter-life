package demo

import (
	"bufio"
	"os"
	"strconv"
	"strings"
	"unicode/utf8"

	"golang.org/x/term"
)

// Colours of the crew's screens.
const (
	reset   = "\x1b[0m"
	bold    = "\x1b[1m"
	italic  = "\x1b[3m"
	orange  = "\x1b[38;2;217;119;87m"
	amber   = "\x1b[38;2;255;184;84m"
	red     = "\x1b[38;2;239;83;80m"
	green   = "\x1b[38;2;110;200;120m"
	blue    = "\x1b[38;2;110;168;254m"
	cyan    = "\x1b[38;2;94;205;214m"
	violet  = "\x1b[38;2;186;140;240m"
	grey    = "\x1b[38;2;136;140;150m"
	white   = "\x1b[38;2;226;228;232m"
	addBack = "\x1b[48;2;22;58;34m"
	delBack = "\x1b[48;2;72;28;32m"
	said    = "\x1b[48;2;48;50;58m"
)

func paint(color, s string) string { return color + s + reset }

// key is one thing that was typed.
type key struct {
	name string // enter esc backspace up down, or empty for text
	text string
}

// tty is the terminal of a pane in raw mode.
type tty struct {
	out  *bufio.Writer
	old  *term.State
	w, h int
	last []string
}

func openTTY() (*tty, error) {
	old, err := term.MakeRaw(int(os.Stdin.Fd()))
	if err != nil {
		return nil, err
	}
	t := &tty{out: bufio.NewWriterSize(os.Stdout, 16<<10), old: old}
	_, _ = t.out.WriteString("\x1b[?2004h\x1b[2J")
	return t, t.out.Flush()
}

func (t *tty) close() {
	_, _ = t.out.WriteString("\x1b[?2004l\x1b[?25h" + reset + "\r\n")
	_ = t.out.Flush()
	_ = term.Restore(int(os.Stdin.Fd()), t.old)
}

// size returns the columns and rows as they are now.
func (t *tty) size() (int, int) {
	w, h, err := term.GetSize(int(os.Stdout.Fd()))
	if err != nil || w < 20 || h < 6 {
		w, h = max(w, 20), max(h, 6)
	}
	if w != t.w || h != t.h {
		t.w, t.h, t.last = w, h, nil
	}
	return w, h
}

// draw shows lines from the top and puts the cursor at x, y. A negative x hides it. Only rows that differ are sent.
func (t *tty) draw(lines []string, x, y int) {
	_, h := t.size()
	t.str("\x1b[?2026h\x1b[?25l")
	for i := range h {
		l := ""
		if i < len(lines) {
			l = lines[i]
		}
		if t.last != nil && i < len(t.last) && t.last[i] == l {
			continue
		}
		t.str("\x1b[" + strconv.Itoa(i+1) + ";1H" + reset + "\x1b[K" + l + reset)
	}
	if x >= 0 {
		t.str("\x1b[" + strconv.Itoa(y+1) + ";" + strconv.Itoa(x+1) + "H\x1b[?25h")
	}
	t.str("\x1b[?2026l")
	_ = t.out.Flush()
	t.last = append(t.last[:0:0], lines...)
	for len(t.last) < h {
		t.last = append(t.last, "")
	}
}

func (t *tty) str(s string) { _, _ = t.out.WriteString(s) }

const (
	pasteStart = "\x1b[200~"
	pasteEnd   = "\x1b[201~"
)

// readKeys sends what is typed until the input ends.
func readKeys(keys chan<- key) {
	defer close(keys)
	buf := make([]byte, 32<<10)
	var rest string
	for {
		n, err := os.Stdin.Read(buf)
		if err != nil {
			return
		}
		var got []key
		got, rest = parseKeys(rest + string(buf[:n]))
		for _, k := range got {
			keys <- k
		}
	}
}

var sequences = map[string]string{"\x1b[A": "up", "\x1b[B": "down", "\x1bOA": "up", "\x1bOB": "down"}

// parseKeys splits input into keys. rest is the start of a paste or a character that has not ended yet.
func parseKeys(s string) (keys []key, rest string) {
	for s != "" {
		if body, ok := strings.CutPrefix(s, pasteStart); ok {
			text, after, ended := strings.Cut(body, pasteEnd)
			if !ended {
				return keys, s
			}
			keys = append(keys, key{text: text})
			s = after
			continue
		}
		switch s[0] {
		case '\r', '\n':
			keys, s = append(keys, key{name: "enter"}), s[1:]
			continue
		case 0x7f, 0x08:
			keys, s = append(keys, key{name: "backspace"}), s[1:]
			continue
		case 0x03:
			keys, s = append(keys, key{name: "esc"}), s[1:]
			continue
		case 0x1b:
			n := sequenceLen(s)
			if name := sequences[s[:n]]; name != "" {
				keys = append(keys, key{name: name})
			} else if n == 1 {
				keys = append(keys, key{name: "esc"})
			}
			s = s[n:]
			continue
		}
		if !utf8.FullRuneInString(s) {
			return keys, s
		}
		r, n := utf8.DecodeRuneInString(s)
		if r >= ' ' && r != utf8.RuneError {
			keys = append(keys, key{text: s[:n]})
		}
		s = s[n:]
	}
	return keys, ""
}

// sequenceLen returns the length of the escape sequence at the start of s.
func sequenceLen(s string) int {
	if len(s) < 2 || s[1] != '[' && s[1] != 'O' {
		return 1
	}
	for i := 2; i < len(s); i++ {
		if s[i] >= 0x40 && s[i] <= 0x7e {
			return i + 1
		}
	}
	return len(s)
}

// wrap breaks text into lines of at most width characters, at spaces where it can.
func wrap(text string, width int) []string {
	width = max(width, 8)
	var out []string
	for para := range strings.SplitSeq(text, "\n") {
		l := ""
		for word := range strings.FieldsSeq(para) {
			for utf8.RuneCountInString(word) > width {
				if l != "" {
					out, l = append(out, l), ""
				}
				r := []rune(word)
				out, word = append(out, string(r[:width])), string(r[width:])
			}
			switch {
			case l == "":
				l = word
			case utf8.RuneCountInString(l)+1+utf8.RuneCountInString(word) <= width:
				l += " " + word
			default:
				out, l = append(out, l), word
			}
		}
		out = append(out, l)
	}
	return out
}

// clip cuts plain text to width characters.
func clip(s string, width int) string {
	r := []rune(s)
	if len(r) <= width {
		return s
	}
	return string(r[:max(width-1, 0)]) + "…"
}

// pad fills plain text up to width characters.
func pad(s string, width int) string {
	return s + strings.Repeat(" ", max(width-utf8.RuneCountInString(s), 0))
}
