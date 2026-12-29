package world

import (
	"cmp"
	"strconv"
	"strings"
	"unicode"
)

type rgb [3]uint8

// The colours of text without one, for the cases where a colour has to be named: inverse and dim text.
var (
	plainFore = rgb{208, 208, 208}
	plainBack = rgb{16, 16, 16}
)

// ansi16 is what the first 16 colours look like in the keep: readable on a dark tube.
var ansi16 = [16]rgb{
	{0x2a, 0x2f, 0x38}, {0xe8, 0x5d, 0x5a}, {0x6a, 0xc0, 0x65}, {0xe6, 0xb8, 0x4f},
	{0x5a, 0x94, 0xe8}, {0xc6, 0x78, 0xc6}, {0x50, 0xb4, 0xc8}, {0xd0, 0xd0, 0xd0},
	{0x6e, 0x76, 0x82}, {0xff, 0x80, 0x7a}, {0x90, 0xe0, 0x8c}, {0xff, 0xd8, 0x80},
	{0x84, 0xb4, 0xff}, {0xe8, 0x9c, 0xe8}, {0x7a, 0xd8, 0xe6}, {0xff, 0xff, 0xff},
}

// color is one that a pane set, or none.
type color struct {
	rgb rgb
	set bool
}

type style struct {
	fore, back                                     color
	bold, dim, italic, underline, inverse, conceal bool
}

// shown is a style as the game draws it.
type shown struct {
	fore, back              color
	bold, italic, underline bool
}

func (s style) shown() shown {
	out := shown{fore: s.fore, back: s.back, bold: s.bold, italic: s.italic, underline: s.underline}
	if s.inverse {
		fore, back := plainFore, plainBack
		if s.fore.set {
			fore = s.fore.rgb
		}
		if s.back.set {
			back = s.back.rgb
		}
		out.fore, out.back = color{back, true}, color{fore, true}
	}
	if s.dim {
		fore, back := plainFore, plainBack
		if out.fore.set {
			fore = out.fore.rgb
		}
		if out.back.set {
			back = out.back.rgb
		}
		for i := range fore {
			fore[i] = uint8((int(fore[i])*3 + int(back[i])*2) / 5)
		}
		out.fore = color{fore, true}
	}
	return out
}

func (s shown) write(b *strings.Builder) {
	if s == (shown{}) {
		b.WriteString("\x1b[0m")
		return
	}
	b.WriteString("\x1b[0")
	for _, a := range []struct {
		on   bool
		code string
	}{{s.bold, ";1"}, {s.italic, ";3"}, {s.underline, ";4"}} {
		if a.on {
			b.WriteString(a.code)
		}
	}
	writeColor(b, ";38;2", s.fore)
	writeColor(b, ";48;2", s.back)
	b.WriteByte('m')
}

func writeColor(b *strings.Builder, code string, c color) {
	if !c.set {
		return
	}
	b.WriteString(code)
	for _, v := range c.rgb {
		b.WriteByte(';')
		b.WriteString(strconv.Itoa(int(v)))
	}
}

// reduce brings a captured screen down to what the protocol allows: lines of text and SGR sequences with
// 24-bit colours. Each line starts and ends plain. Every other control sequence is dropped.
func reduce(content string) string {
	var out strings.Builder
	out.Grow(len(content))
	var st style
	lines := strings.Split(strings.ReplaceAll(strings.ToValidUTF8(content, ""), "\r", ""), "\n")
	for i, l := range lines {
		if i > 0 {
			out.WriteByte('\n')
		}
		st = reduceLine(&out, l, st)
	}
	return strings.TrimRight(out.String(), "\n")
}

// run is text in one style.
type run struct {
	look shown
	text string
}

func reduceLine(out *strings.Builder, l string, st style) style {
	var runs []run
	marks := 0
	add := func(text string) {
		if text, marks = cells(text, marks); text == "" {
			return
		}
		if st.conceal {
			text = strings.Repeat(" ", len([]rune(text)))
		}
		look := st.shown()
		if n := len(runs); n > 0 && runs[n-1].look == look {
			runs[n-1].text += text
			return
		}
		runs = append(runs, run{look, text})
	}
	for l != "" {
		i := strings.IndexByte(l, 0x1b)
		if i < 0 {
			add(l)
			break
		}
		add(l[:i])
		params, final, rest := escape(l[i:])
		if final == 'm' {
			st.apply(params)
		}
		l = rest
	}
	// Blanks at the end say nothing unless they have a background or a line under them.
	for n := len(runs); n > 0; n-- {
		r := &runs[n-1]
		if r.look.back.set || r.look.underline {
			break
		}
		if r.text = strings.TrimRight(r.text, " "); r.text != "" {
			break
		}
		runs = runs[:n-1]
	}
	last := shown{}
	for _, r := range runs {
		if strings.Trim(r.text, " ") == "" && !r.look.back.set && !r.look.underline {
			r.look = plainer(r.look, last)
		}
		if r.look != last {
			r.look.write(out)
			last = r.look
		}
		out.WriteString(r.text)
	}
	if last != (shown{}) {
		out.WriteString("\x1b[0m")
	}
	return st
}

// maxMarks is how many marks one character of a screen may carry. No language needs more. The game draws every
// different stack once and keeps it, so a page of endless stacks is an attack on it.
const maxMarks = 4

// cells is visible for a screen, where the characters after one stand in their columns only when it is still there.
// So what draws as a blank stays, and the private characters that prompts use as icons, and what joins several emoji
// into one or keeps two letters of an Indian script apart. marks is how many the last character of the line has so far.
func cells(s string, marks int) (string, int) {
	return strings.Map(func(r rune) rune {
		switch {
		case r == 0x200c, r == 0x200d, r >= 0xe0020 && r <= 0xe007f: // The joiners, and the letters in the flags of regions.
			return r
		case unicode.IsControl(r), unicode.In(r, unicode.Cf, unicode.Zl, unicode.Zp):
			return -1
		case unicode.In(r, unicode.Mn, unicode.Me):
			if marks++; marks > maxMarks {
				return -1
			}
			return r
		}
		marks = 0
		return r
	}, s), marks
}

// plainer keeps the style before a blank when the blank would look the same in it.
func plainer(own, before shown) shown {
	if before.back.set || before.underline {
		return own
	}
	return before
}

// escape splits the control sequence at the start of s. final is 0 for anything but a CSI sequence.
func escape(s string) (params string, final byte, rest string) {
	if len(s) < 2 {
		return "", 0, ""
	}
	switch s[1] {
	case '[':
		for i := 2; i < len(s); i++ {
			if s[i] >= 0x40 && s[i] <= 0x7e {
				return s[2:i], s[i], s[i+1:]
			}
		}
		return "", 0, ""
	case ']', 'P', '_', '^', 'X':
		// A string that ends with BEL or ESC \.
		if i := strings.IndexByte(s, 0x07); i >= 0 {
			return "", 0, s[i+1:]
		}
		if i := strings.Index(s, "\x1b\\"); i >= 0 {
			return "", 0, s[i+2:]
		}
		return "", 0, ""
	case '(', ')', '*', '+', '#', '%':
		if len(s) > 2 {
			return "", 0, s[3:]
		}
		return "", 0, ""
	}
	return "", 0, s[2:]
}

func (s *style) apply(params string) {
	fields := strings.Split(params, ";")
	for i := 0; i < len(fields); i++ {
		f := fields[i]
		// 4:3 is a curly line and 38:2::r:g:b a colour in one field.
		head, sub, colons := strings.Cut(f, ":")
		code, err := strconv.Atoi(cmp.Or(head, "0"))
		if err != nil {
			continue
		}
		switch {
		case code == 0:
			*s = style{}
		case code == 1:
			s.bold = true
		case code == 2:
			s.dim = true
		case code == 3:
			s.italic = true
		case code == 4:
			s.underline = sub != "0"
		case code == 7:
			s.inverse = true
		case code == 8:
			s.conceal = true
		case code == 21:
			s.underline = true
		case code == 22:
			s.bold, s.dim = false, false
		case code == 23:
			s.italic = false
		case code == 24:
			s.underline = false
		case code == 27:
			s.inverse = false
		case code == 28:
			s.conceal = false
		case code == 39:
			s.fore = color{}
		case code == 49:
			s.back = color{}
		case code >= 30 && code <= 37:
			s.fore = color{ansi16[code-30], true}
		case code >= 90 && code <= 97:
			s.fore = color{ansi16[code-90+8], true}
		case code >= 40 && code <= 47:
			s.back = color{ansi16[code-40], true}
		case code >= 100 && code <= 107:
			s.back = color{ansi16[code-100+8], true}
		case code == 38, code == 48, code == 58:
			args := fields[i+1:]
			if colons {
				args = strings.Split(sub, ":")
				if len(args) == 5 && args[0] == "2" {
					args = append([]string{"2"}, args[2:]...) // The field after 2 names a colour space.
				}
			}
			c, used := extended(args)
			if !colons {
				i += used
			}
			switch code {
			case 38:
				s.fore = c
			case 48:
				s.back = c
			}
		}
	}
}

// extended reads 5;n or 2;r;g;b and says how many fields that took.
func extended(args []string) (color, int) {
	num := func(i int) uint8 {
		if i >= len(args) {
			return 0
		}
		n, _ := strconv.Atoi(args[i])
		return uint8(min(max(n, 0), 255))
	}
	switch {
	case len(args) == 0:
		return color{}, 0
	case args[0] == "5":
		return color{indexed(num(1)), true}, min(2, len(args))
	case args[0] == "2":
		return color{rgb{num(1), num(2), num(3)}, true}, min(4, len(args))
	}
	return color{}, 1
}

func indexed(n uint8) rgb {
	switch {
	case n < 16:
		return ansi16[n]
	case n >= 232:
		v := 8 + (n-232)*10
		return rgb{v, v, v}
	}
	step := func(v uint8) uint8 {
		if v == 0 {
			return 0
		}
		return 55 + v*40
	}
	n -= 16
	return rgb{step(n / 36), step(n / 6 % 6), step(n % 6)}
}
