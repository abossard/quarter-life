package voice

import (
	"net/url"
	"regexp"
	"strconv"
	"strings"
	"unicode"
	"unicode/utf8"
)

// What a person says instead of reading a block of code or a table aloud.
const (
	saidCode  = "The code is on my screen."
	saidTable = "The table is on my screen."
	saidTrace = "The stack trace is on my screen."
)

// maxSource bounds the work on a very long answer. Only its beginning is ever spoken.
const maxSource = 48 << 10

// Speakable makes text fit to be read out: no markdown, code blocks, long paths, hashes or emoji,
// and at most limit characters, cut at a sentence. A limit of 0 or less means no limit.
// The result is one line that also reads well as a subtitle.
func Speakable(text string, limit int) string {
	if len(text) > maxSource {
		text = text[:maxSource]
	}
	text = strings.ToValidUTF8(text, "")
	text = strings.NewReplacer("\r\n", "\n", "\r", "\n", "\t", " ", "\u00a0", " ", "\u2028", "\n", "\u2029", "\n").Replace(text)
	text = ansiSeq.ReplaceAllString(text, "")
	text = htmlComment.ReplaceAllString(text, " ")
	return clip(tidy(speakBlocks(text)), limit)
}

var (
	ansiSeq     = regexp.MustCompile(`\x1b\[[0-9;:?]*[ -/]*[@-~]|\x1b\][^\x07\x1b]*(?:\x07|\x1b\\)|\x1b.|\[\d{1,3}(?:;\d{1,3})*m`)
	htmlComment = regexp.MustCompile(`(?s)<!--.*?-->`)

	fenceLine   = regexp.MustCompile("^(`{3,}|~{3,})")
	headingLine = regexp.MustCompile(`^#{1,6}\s+(.*?)\s*#*$`)
	bulletLine  = regexp.MustCompile(`^(?:[-*+•‣◦▪●○·–]|\(?\d{1,3}[.)])\s+(.*)$`)
	checkbox    = regexp.MustCompile(`^\[[ xX~-]\]\s+`)
	ruleLine    = regexp.MustCompile(`^(?:[-*_=]\s*){3,}$`)
	tableLine   = regexp.MustCompile(`^\|.*\|$`)
	tableRule   = regexp.MustCompile(`^\|?\s*:?-{2,}:?\s*(?:\|\s*:?-{2,}:?\s*)+\|?$`)
	diffHead    = regexp.MustCompile(`^(?:diff --git |index [0-9a-f]{6,}|--- (?:a/|/dev/null)|\+\+\+ (?:b/|/dev/null)|@@ .*@@)`)
	traceLine   = regexp.MustCompile(`^(?:at \S.*[:(]\d+|File ".*", line \d+|\$ \S|❯ \S|➜ \S|>>> )`)
	traceHead   = regexp.MustCompile(`^(?:goroutine \d+ \[|Traceback \(most recent call last\))`)
)

// speakBlocks walks the lines, drops what cannot be read out and ends every item with a stop.
func speakBlocks(text string) string {
	var b strings.Builder
	var para []string
	flush := func() {
		if len(para) == 0 {
			return
		}
		line := speakInline(strings.Join(para, " "))
		para = para[:0]
		if !hasSpeech(line) {
			return
		}
		b.WriteString(line)
		if !endsClause(line) {
			b.WriteByte('.')
		}
		b.WriteByte(' ')
	}
	// skipped notes a dropped block: "Here is the fix:" must not lead into nothing.
	skipped := func(say string) {
		flush()
		s := strings.TrimRight(b.String(), " ")
		if strings.HasSuffix(s, ":") {
			s = s[:len(s)-1] + "."
		}
		if say != "" && !strings.HasSuffix(s, say) {
			if s != "" {
				s += " "
			}
			s += say
		}
		b.Reset()
		b.WriteString(s)
		if s != "" {
			b.WriteByte(' ')
		}
	}

	lines := strings.Split(text, "\n")
	fence, inDiff, inTrace, sawTrace, blank := "", false, false, false, true
	for i := 0; i < len(lines); i++ {
		raw := strings.TrimRight(lines[i], " ")
		line := strings.TrimSpace(raw)
		if fence != "" {
			if strings.HasPrefix(line, fence) && strings.Trim(line, fence[:1]) == "" {
				fence = ""
			}
			continue
		}
		line = strings.TrimSpace(strings.Trim(line, "│┃║▌▐"))
		for strings.HasPrefix(line, ">") && !strings.HasPrefix(line, ">>>") && !strings.HasPrefix(line, ">=") {
			line = strings.TrimSpace(line[1:])
		}
		wasBlank := blank
		blank = line == ""
		if m := fenceLine.FindString(line); m != "" {
			skipped(saidCode)
			// A fence that opens and closes on one line is not a block.
			if !strings.Contains(line[len(m):], m) {
				fence = m
			}
			continue
		}
		if diffHead.MatchString(line) {
			if !inDiff {
				skipped(saidCode)
			}
			inDiff = true
			continue
		}
		if inDiff {
			if line == "" || !strings.ContainsAny(raw[:1], "+- \\") {
				inDiff = false
			} else {
				continue
			}
		}
		if inTrace = traceHead.MatchString(line) || inTrace && line != "" &&
			(strings.HasPrefix(raw, " ") || !strings.Contains(line, ": ")); inTrace {
			sawTrace = true
			skipped("")
			continue
		}
		switch {
		case line == "":
			flush()
			continue
		case ruleLine.MatchString(line):
			flush()
			continue
		case tableLine.MatchString(line), tableRule.MatchString(line),
			i+1 < len(lines) && strings.Contains(line, "|") && tableRule.MatchString(strings.TrimSpace(lines[i+1])):
			skipped(saidTable)
			for i+1 < len(lines) && strings.Contains(lines[i+1], "|") {
				i++
			}
			continue
		case traceLine.MatchString(line):
			sawTrace = true
			skipped("")
			continue
		case !hasSpeech(line): // a frame, a separator
			flush()
			continue
		case strings.HasPrefix(raw, "    ") && (wasBlank || len(para) == 0) && looksLikeCode(line),
			looksLikeNoise(line):
			skipped(saidCode)
			continue
		}
		if m := headingLine.FindStringSubmatch(line); m != nil {
			flush()
			para = append(para, m[1])
			flush()
			continue
		}
		if m := bulletLine.FindStringSubmatch(line); m != nil {
			flush()
			para = append(para, checkbox.ReplaceAllString(m[1], ""))
			continue
		}
		para = append(para, line)
	}
	flush()
	s := strings.TrimSpace(b.String())
	if strings.HasSuffix(s, ":") {
		s = s[:len(s)-1] + "."
	}
	if s == "" && sawTrace { // next to words a trace is left out in silence
		return saidTrace
	}
	return s
}

// looksLikeCode says whether an indented line is a statement rather than prose.
func looksLikeCode(line string) bool {
	return strings.ContainsAny(line, "{};=<>$") || strings.Contains(line, "()") || strings.HasSuffix(line, ",")
}

// looksLikeNoise finds lines that are mostly symbols: progress bars, separators, minified code.
func looksLikeNoise(line string) bool {
	n, plain := 0, 0
	for _, r := range line {
		n++
		if unicode.IsLetter(r) || unicode.IsDigit(r) || r == ' ' {
			plain++
		}
	}
	return n > 16 && float64(plain) < 0.55*float64(n)
}

func hasSpeech(s string) bool {
	return strings.IndexFunc(s, func(r rune) bool { return unicode.IsLetter(r) || unicode.IsDigit(r) }) >= 0
}

func endsClause(s string) bool {
	return s != "" && strings.ContainsRune(".!?:;", rune(s[len(s)-1]))
}

var (
	mdImage    = regexp.MustCompile(`!\[([^\]]*)\]\([^)]*\)`)
	mdLink     = regexp.MustCompile(`\[([^\]]+)\]\((?:[^()\s]|\([^()]*\))*(?:\s+"[^"]*")?\)`)
	mdRef      = regexp.MustCompile(`\[([^\]]+)\]\[[^\]]*\]`)
	mdFootnote = regexp.MustCompile(`\[\^[^\]]+\]`)
	mdAuto     = regexp.MustCompile(`<((?:https?|mailto):[^>\s]+)>`)
	htmlTag    = regexp.MustCompile(`</?[a-zA-Z][a-zA-Z0-9-]*(?:\s[^<>]*)?/?>`)
	mdCode     = regexp.MustCompile("(`+)(.+?)(`+)")
	mdStrong   = regexp.MustCompile(`\*\*(\S(?:.*?\S)?)\*\*|(^|[\s(])__(\S(?:.*?\S)?)__`)
	mdStrike   = regexp.MustCompile(`~~(\S(?:.*?\S)?)~~`)
	mdEmStar   = regexp.MustCompile(`(^|[\s("'])\*(\S(?:[^*]*?\S)?)\*`)
	mdEmLow    = regexp.MustCompile(`(^|[\s("'])_(\S(?:[^_]*?\S)?)_($|[\s)"'.,:;!?])`)
	inlineJSON = regexp.MustCompile(`\{\s*"[^"{}]*"\s*:(?:[^{}]|\{[^{}]*\})*\}`)
	bigO       = regexp.MustCompile(`\bO\(([^()]*(?:\([^()]*\))?[^()]*)\)`)
	globExt    = regexp.MustCompile(`(^|[\s/])\*\.([a-z]{1,5})\b`)
	diffStat   = regexp.MustCompile(`\(?\+(\d[\d,]*)\s*[/, ]\s*[-−–](\d[\d,]*)\)?`)
	keyChord   = regexp.MustCompile(`\b(Ctrl|Control|Cmd|Command|Alt|Option|Opt|Shift|Super|Meta)((?:\s?[+-]\s?[A-Za-z0-9]+)+)\b`)
	opened     = regexp.MustCompile(`(\w)\(([^()\s]+[ ,])`) // users(id INT, name TEXT): the bracket goes on
	spacedOp   = regexp.MustCompile(`(^|\s)(===|==|!==|!=|<=|>=|&&|\|\||=>|->|<-|→|←|↔|⇒|⟶|➜|\+=|-=|:=|=|\+|\*|/|&|\||≈|≠|≤|≥|×|±)($|\s)`)
)

var (
	compare = regexp.MustCompile(`\s[<>]\s+[-\d$]`)
	option  = regexp.MustCompile(`,?(^|\s)\(([a-zA-Z]|\d{1,2})\)\s+`)
)

var opWords = map[string]string{
	"===": "equals", "==": "equals", "!==": "is not", "!=": "is not", "<=": "is at most", ">=": "is at least",
	"&&": "and", "||": "or", "=>": "to", "->": "to", "<-": "from", "→": "to", "←": "from", "↔": "and", "⇒": "to",
	"⟶": "to", "➜": "to", "+=": "plus", "-=": "minus", ":=": "is", "=": "equals", "+": "plus", "*": "times", "/": "or",
	"&": "and", "|": "or", "≈": "about", "≠": "is not",
	"≤": "is at most", "≥": "is at least", "×": "times", "±": "plus or minus",
}

var keyNames = map[string]string{
	"ctrl": "Control", "cmd": "Command", "opt": "Option", "esc": "Escape", "del": "Delete", "ins": "Insert",
}

// speakInline turns the marks inside a paragraph into words.
func speakInline(s string) string {
	s = mdImage.ReplaceAllString(s, "$1")
	s = mdLink.ReplaceAllString(s, "$1")
	s = mdRef.ReplaceAllString(s, "$1")
	s = mdFootnote.ReplaceAllString(s, "")
	s = mdAuto.ReplaceAllString(s, "$1")
	s = mdCode.ReplaceAllStringFunc(s, func(m string) string { return speakCode(strings.Trim(m, "` ")) })
	s = htmlTag.ReplaceAllStringFunc(s, func(m string) string {
		if name := strings.Fields(strings.Trim(m, "</>"))[0]; !markupTags[strings.ToLower(name)] {
			return " " + name + " "
		}
		return " "
	})
	s = inlineJSON.ReplaceAllString(s, " some JSON ")
	s = bigO.ReplaceAllString(s, "O of $1")
	s = globExt.ReplaceAllString(s, "$1$2 files")
	s = strings.ReplaceAll(s, "`", "")
	for range 2 { // emphasis can be nested one level
		s = mdStrong.ReplaceAllString(s, "$1$2$3")
		s = mdStrike.ReplaceAllString(s, "$1")
		s = mdEmStar.ReplaceAllString(s, "$1$2")
		s = mdEmLow.ReplaceAllString(s, "$1$2$3")
	}
	s = option.ReplaceAllStringFunc(s, func(m string) string {
		return ", " + strings.ToUpper(strings.Trim(m, ", ()")) + ", "
	})
	s = diffStat.ReplaceAllString(s, "$1 lines added, $2 removed")
	s = keyChord.ReplaceAllStringFunc(s, func(m string) string {
		keys := strings.FieldsFunc(m, func(r rune) bool { return r == '+' || r == '-' || r == ' ' })
		for i, k := range keys {
			if n := keyNames[strings.ToLower(k)]; n != "" {
				keys[i] = n
			}
		}
		return strings.Join(keys, " ")
	})
	s = markup.Replace(s)
	s = opened.ReplaceAllString(s, "$1, $2")
	for range 2 { // neighbours share their space
		s = spacedOp.ReplaceAllStringFunc(s, func(m string) string {
			return " " + opWords[strings.TrimSpace(m)] + " "
		})
	}
	s = compare.ReplaceAllStringFunc(s, func(m string) string {
		if strings.Contains(m, "<") {
			return " is less than " + m[len(m)-1:]
		}
		return " is greater than " + m[len(m)-1:]
	})
	s = strings.NewReplacer(" > ", ", ", " < ", ", ").Replace(s) // a trail: File > Settings

	fields := strings.Fields(s)
	out := make([]string, 0, len(fields))
	prev := ""
	for i, f := range fields {
		if u := unitWord(strings.TrimRight(f, ".,;:!?)"), prev); u != "" && len(u) > 4 && allDigits(strings.ReplaceAll(prev, ".", "")) && loneUnit[strings.TrimRight(f, ".,;:!?)")] {
			f = u + f[len(strings.TrimRight(f, ".,;:!?)")):]
		}
		w := speakToken(f, prev)
		if strings.HasSuffix(w, ".") && abbreviations[strings.ToLower(strings.Trim(f, "(.,"))] != "" && i+1 < len(fields) {
			if r, _ := utf8.DecodeRuneInString(fields[i+1]); !unicode.IsUpper(r) || w != "et cetera." {
				w = w[:len(w)-1] // the dot of "e.g." is not a stop
			}
		}
		if w == "" {
			// Keep the stop of a dropped word: "Fixed in a1b2c3d." still ends there.
			if i := len(f) - 1; len(out) > 0 && strings.IndexByte(".!?;:,", f[i]) >= 0 && !endsClause(out[len(out)-1]) {
				out[len(out)-1] = strings.TrimRight(out[len(out)-1], ",") + f[i:]
			}
			continue
		}
		out = append(out, w)
		prev = strings.ToLower(strings.Trim(w, `.,;:!?"'()`))
	}
	return strings.Join(out, " ")
}

// markup maps marks that would be spelled out or trip the phonemizer. Square brackets matter:
// both espeak and the macOS voice take [[...]] as a command.
var markup = strings.NewReplacer(
	"“", `"`, "”", `"`, "„", `"`, "«", `"`, "»", `"`, "‘", "'", "’", "'", "…", "...",
	" — ", ", ", "—", ", ", " – ", ", ", " -- ", ", ", " - ", ", ",
	"[", " ", "]", " ", "{", "", "}", "", "\\n", " ", "\\", " ", "→", " → ", "⇒", " → ", "≈", " ≈ ", "§", " section ", "^2", " squared", "^3", " cubed",
)

// speakCode reads a short code span as words and refuses to read out a statement.
func speakCode(code string) string {
	if s, ok := emptyCode[code]; ok {
		return s
	}
	if tag := htmlTag.FindString(code); tag == code && tag != "" {
		return strings.Fields(strings.Trim(tag, "</>"))[0]
	}
	if utf8.RuneCountInString(code) > 60 || strings.ContainsAny(code, ";") || strings.Contains(code, "{ ") {
		return "some code"
	}
	if i := strings.IndexByte(code, '('); i > 0 && isIdent(code[:i]) {
		code = code[:i] // a call: its name is enough
	}
	return code
}

// markupTags format text and are not said. Any other tag is something that the writer talks about.
var markupTags = set(`a b i u s em strong br hr p img span sub sup kbd code pre details summary table thead tbody tr td th ul ol li
	h1 h2 h3 h4 h5 h6 blockquote center font small mark picture source speak break prosody voice`)

var emptyCode = map[string]string{
	"[]": "an empty list", "{}": "an empty object", `""`: "an empty string", "''": "an empty string", "()": "an empty tuple",
	"*": "a star", "/": "the root path", ".": "the current folder", "..": "the parent folder", "/dev/null": "dev null",
}

func isIdent(s string) bool {
	for _, r := range s {
		if !unicode.IsLetter(r) && !unicode.IsDigit(r) && r != '_' && r != '.' && r != ':' && r != '$' {
			return false
		}
	}
	return s != ""
}

var (
	reURL     = regexp.MustCompile(`^[a-zA-Z][a-zA-Z0-9+.-]*://\S+$`)
	reAssign  = regexp.MustCompile(`^([A-Za-z][\w.-]*)=([^=\s]+)$`)
	reAt      = regexp.MustCompile(`^(\w+)@(\d\S*)$`)
	reWWW     = regexp.MustCompile(`^www\.\S+\.\S+$`)
	reEmail   = regexp.MustCompile(`^[\w.+-]+@[\w-]+(?:\.[\w-]+)+$`)
	reHost    = regexp.MustCompile(`^(localhost|\d{1,3}(?:\.\d{1,3}){3}):(\d{2,5})(/\S*)?$`)
	reUUID    = regexp.MustCompile(`^[0-9a-fA-F]{8}-(?:[0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$`)
	reHex     = regexp.MustCompile(`^[0-9a-fA-F]{7,128}$`)
	reDigest  = regexp.MustCompile(`^sha(?:1|256|384|512)[:-][0-9A-Za-z+/=]{16,}$`)
	reAddr    = regexp.MustCompile(`^0x[0-9a-fA-F]+$`)
	reIP      = regexp.MustCompile(`^\d{1,3}(?:\.\d{1,3}){3}$`)
	reMoney   = regexp.MustCompile(`^([$€£])(\d[\d,]*(?:\.\d+)?)$`)
	reBlob    = regexp.MustCompile(`^[A-Za-z0-9+/_=-]{28,}$`)
	reVersion = regexp.MustCompile(`^[vV](\d+(?:\.\d+)+)([.-][0-9A-Za-z.-]+)?$`)
	reSemver  = regexp.MustCompile(`^[\^~]?(\d+\.\d+\.\d+)(?:-([a-z]+)\.?(\d*))?$`)
	reDate    = regexp.MustCompile(`^(\d{4})-(\d{2})-(\d{2})(?:T[\d:.]+Z?)?$`)
	reUnit    = regexp.MustCompile(`^([~≈<>+-]?)(\d[\d,]*(?:\.\d+)?)([a-zA-Zµμ×%°]{1,5})(/s|/sec)?$`)
	reRange   = regexp.MustCompile(`^(\d+(?:\.\d+)?)[-–](\d+(?:\.\d+)?)([a-zA-Z%]*)$`)
	reRatio   = regexp.MustCompile(`^(\d+)/(\d+)$`)
	reNumber  = regexp.MustCompile(`^([+−-]?)(\d[\d,]*(?:\.\d+)?%?)$`)
	reIssue   = regexp.MustCompile(`^(?:[\w.-]+/[\w.-]+)?#(\d+)$`)
	reFlag    = regexp.MustCompile(`^(--?)([A-Za-z][\w-]*)(?:=(\S*))?$`)
	reFileLn  = regexp.MustCompile(`^(.+?\.[A-Za-z]\w*):(\d+)(?:[:-]\d+)?$`)
	reHome    = regexp.MustCompile(`^(?:~|\.{1,2}|/|[A-Za-z]:\\?)?/`)
	reExt     = regexp.MustCompile(`^\.?[\w@+-]+(?:\.[\w-]+)*\.([A-Za-z][A-Za-z0-9]{0,9})$`)
	reDotFile = regexp.MustCompile(`^\.[a-z][\w.-]*$`)
	reDomain  = regexp.MustCompile(`^(?:[a-z0-9-]+\.)+(?:com|org|net|io|dev|ai|app|co|sh|de|at|eu|uk|gov|edu)$`)
	rePlural  = regexp.MustCompile(`^[A-Z]{2,5}s$`)
)

// speakToken reads one word. prev is the word that was spoken before it, in lower case.
func speakToken(tok, prev string) string {
	tok = dropSymbols(tok)
	lead, core, trail := peel(tok)
	if core == "" {
		return ""
	}
	if w := speakCore(core, prev); w != "" {
		return lead + w + trail
	}
	return ""
}

// dropSymbols removes emoji, box drawing, private-use icons and scripts that the voice cannot say.
func dropSymbols(s string) string {
	return strings.Map(func(r rune) rune {
		switch {
		case r < 0x80:
			if r < 0x20 || r == 0x7f {
				return -1
			}
			return r
		case r == 'µ', r == 'μ', r == '×', r == '°', r == '−', r == '–', r == '≈', r == '€', r == '£':
			return r
		case unicode.Is(unicode.Latin, r) || unicode.Is(unicode.Greek, r):
			return r
		case unicode.Is(unicode.Mn, r) && r < 0x0370: // accents that were typed on their own
			return r
		}
		return -1
	}, s)
}

// peel takes the punctuation off a word. Brackets and quotes are dropped, stops are kept.
func peel(s string) (lead, core, trail string) {
	core = strings.TrimLeft(s, `"'(<*,;:!?|=`)
	if strings.HasPrefix(core, "_") {
		core = strings.TrimLeft(core, "_")
	}
	end := len(core)
	for end > 0 && strings.IndexByte(`"')>*,;:!?.|_=`, core[end-1]) >= 0 {
		end--
	}
	if end < len(core) && core[end] == ')' && strings.IndexByte(core[:end], '(') >= 0 && !strings.Contains(core[:end], ")") {
		end++ // foo(bar) keeps its own bracket
	}
	tail := core[end:]
	core = core[:end]
	open := strings.IndexByte(s, '(') == 0
	bracket := strings.IndexByte(tail, ')') >= 0
	stop := ""
	for _, r := range tail {
		switch r {
		case '.', '!', '?':
			if !strings.ContainsAny(stop, ".!?") || (r == '.' && strings.Trim(stop, ".") == "" && len(stop) < 3) {
				stop = strings.TrimRight(stop, ",;:") + string(r)
			}
		case ',', ';', ':':
			if stop == "" {
				stop = string(r)
			}
		}
	}
	if bracket && stop == "" {
		stop = "," // a bracket ends with a small pause
	}
	if open && core != "" {
		lead = "" // the pause before a bracket is set in tidy
		core = "(" + core
	}
	return lead, core, stop
}

// speakCore reads a word without its punctuation.
func speakCore(w, prev string) string {
	if strings.HasPrefix(w, "(") {
		// tidy turns this mark into the pause that goes before a bracket.
		if s := speakCore(w[1:], prev); s != "" {
			return "(" + s
		}
		return ""
	}
	if a, ok := abbreviations[strings.ToLower(w)]; ok {
		return a
	}
	if s, ok := spelledNames[strings.ToLower(w)]; ok {
		return s
	}
	if properNames[w] {
		return w
	}
	switch {
	case reIP.MatchString(w):
		return w
	case reURL.MatchString(w) || reWWW.MatchString(w):
		return speakURL(w)
	case reEmail.MatchString(w):
		return strings.Replace(w, "@", " at ", 1)
	case reUUID.MatchString(w):
		return afterNoun(prev, "ID", "session", "window", "pane", "uuid", "request")
	case reAddr.MatchString(w):
		return afterNoun(prev, "address", "at")
	case isCommit(w):
		return afterNoun(prev, "commit", "hash", "sha", "revision")
	case isDigest(w):
		return afterNoun(prev, "hash", "digest", "checksum", "sha256")
	case isSecret(w):
		return afterNoun(prev, "token", "key", "secret", "password", "id")
	}
	if m := reMoney.FindStringSubmatch(w); m != nil {
		return m[2] + map[string]string{"$": " dollars", "€": " euros", "£": " pounds"}[m[1]]
	}
	if m := reAssign.FindStringSubmatch(w); m != nil {
		if v := speakCore(m[2], strings.ToLower(m[1])); v != "" {
			return splitIdent(m[1]) + " equals " + v
		}
		return splitIdent(m[1])
	}
	if m := reAt.FindStringSubmatch(w); m != nil {
		return m[1] + " at " + speakCore(m[2], "")
	}
	if m := reHost.FindStringSubmatch(w); m != nil {
		return m[1] + " port " + m[2]
	}
	if m := reVersion.FindStringSubmatch(w); m != nil {
		v := m[1] + strings.NewReplacer("-", " ", ".", " ").Replace(m[2])
		if prev == "version" {
			return v
		}
		return "version " + v
	}
	if m := reSemver.FindStringSubmatch(w); m != nil {
		return strings.TrimSpace(m[1] + " " + m[2] + " " + m[3])
	}
	if m := reDate.FindStringSubmatch(w); m != nil {
		month, _ := strconv.Atoi(m[2])
		day, _ := strconv.Atoi(m[3])
		if month >= 1 && month <= 12 && day >= 1 && day <= 31 {
			return monthNames[month-1] + " " + strconv.Itoa(day) + ", " + m[1]
		}
	}
	if m := reIssue.FindStringSubmatch(w); m != nil {
		switch prev {
		case "pr", "issue", "request", "ticket", "bug", "mr", "number", "task", "step", "requests", "issues", "prs":
			return m[1]
		}
		return "number " + m[1]
	}
	if m := reRange.FindStringSubmatch(w); m != nil {
		if u := unitWord(m[3], m[2]); u != "" || m[3] == "" {
			return strings.TrimSpace(m[1] + " to " + m[2] + " " + u)
		}
	}
	if m := reRatio.FindStringSubmatch(w); m != nil {
		return m[1] + " of " + m[2]
	}
	if m := reNumber.FindStringSubmatch(w); m != nil {
		switch m[1] {
		case "-", "−":
			return "minus " + m[2]
		case "+":
			return "plus " + m[2]
		}
		return m[2]
	}
	if m := reUnit.FindStringSubmatch(w); m != nil {
		if u := unitWord(m[3], m[2]); u != "" {
			sign := map[string]string{"~": "about ", "≈": "about ", "<": "under ", ">": "over ", "-": "minus ", "+": "plus "}[m[1]]
			if m[4] != "" {
				u += " per second"
			}
			return sign + m[2] + " " + u
		}
	}
	if strings.HasPrefix(w, "~") && len(w) > 1 && w[1] >= '0' && w[1] <= '9' {
		return "about " + speakCore(w[1:], prev)
	}
	if m := reFlag.FindStringSubmatch(w); m != nil {
		s := splitIdent(m[2])
		if m[1] == "-" {
			s = "dash " + s
		}
		if m[3] != "" {
			s += " " + speakCore(m[3], "")
		}
		return s
	}
	if m := reFileLn.FindStringSubmatch(w); m != nil {
		return speakPath(m[1]) + " line " + m[2]
	}
	if strings.ContainsAny(w, "/") {
		return speakPath(w)
	}
	return speakName(w)
}

// afterNoun names a thing that has no readable form, unless the word before already did.
func afterNoun(prev string, nouns ...string) string {
	for _, n := range nouns {
		if prev == strings.ToLower(n) {
			return ""
		}
	}
	return "that " + nouns[0]
}

func isCommit(w string) bool {
	return len(w) <= 40 && reHex.MatchString(w) && strings.ContainsAny(w, "0123456789") && strings.ContainsAny(w, "abcdefABCDEF")
}

func isDigest(w string) bool {
	return reDigest.MatchString(w) || len(w) > 40 && reHex.MatchString(w)
}

// isSecret finds tokens and base64: long, no words, digits and both cases mixed.
func isSecret(w string) bool {
	return reBlob.MatchString(w) && strings.Count(w, "/") <= 2 && strings.Count(w, "-") <= 2 && strings.Count(w, "_") <= 2 &&
		strings.ContainsAny(w, "0123456789") && strings.ToLower(w) != w
}

var siteNames = map[string]string{
	"github.com": "GitHub", "gitlab.com": "GitLab", "stackoverflow.com": "Stack Overflow", "youtube.com": "YouTube",
	"huggingface.co": "Hugging Face", "npmjs.com": "npm", "pypi.org": "PyPI", "pkg.go.dev": "the Go docs",
	"developer.mozilla.org": "MDN", "docs.rs": "the Rust docs", "crates.io": "crates.io",
}

// speakURL names the place that a link goes to instead of spelling it.
func speakURL(w string) string {
	if !strings.Contains(w, "://") {
		w = "https://" + w
	}
	u, err := url.Parse(w)
	if err != nil || u.Host == "" {
		return "a link"
	}
	host := strings.TrimPrefix(u.Hostname(), "www.")
	if host == "localhost" || strings.HasPrefix(host, "127.") {
		if u.Port() != "" {
			return "localhost port " + u.Port()
		}
		return "localhost"
	}
	part := strings.Split(strings.Trim(u.Path, "/"), "/")
	for i, p := range part {
		if i+1 >= len(part) || !allDigits(part[i+1]) {
			continue
		}
		switch p {
		case "pull", "merge_requests":
			return "pull request " + part[i+1]
		case "issues":
			return "issue " + part[i+1]
		case "runs":
			return "the CI run"
		}
	}
	if u.Scheme != "http" && u.Scheme != "https" {
		return "a " + splitIdent(u.Scheme) + " address" // it may hold a password
	}
	name := host
	if n, ok := siteNames[host]; ok {
		name = n
	}
	return "a link to " + name
}

func allDigits(s string) bool {
	return s != "" && strings.Trim(s, "0123456789") == ""
}

var systemRoots = set("home Users usr tmp var etc opt app apps srv root mnt private proc dev sys bin lib src workspace workspaces code data Volumes Applications")

// speakPath keeps the last element of a path, which is what people say.
func speakPath(w string) string {
	if v, ok := slashWords[strings.ToLower(w)]; ok {
		return v
	}
	w, _, _ = strings.Cut(w, "?")
	rooted := reHome.MatchString(w)
	parts := strings.FieldsFunc(w, func(r rune) bool { return r == '/' || r == '\\' })
	keep := parts[:0]
	for _, p := range parts {
		if strings.Trim(p, ".*~") != "" {
			keep = append(keep, p)
		}
	}
	if len(keep) == 0 {
		return ""
	}
	if w[0] == '/' && len(keep) > 1 && len(keep) < 6 && !systemRoots[keep[0]] && !reExt.MatchString(keep[len(keep)-1]) {
		rooted = false // a route such as /v1/users/:id
		if len(keep) > 3 {
			keep = keep[len(keep)-3:]
		}
	}
	if reDomain.MatchString(keep[0]) {
		rooted = true // github.com/owner/module
	}
	last := keep[len(keep)-1]
	isFile := reExt.MatchString(last) || strings.HasPrefix(last, ".")
	if len(keep) == 1 || rooted || isFile || len(keep) > 3 {
		if m := reFileLn.FindStringSubmatch(last); m != nil {
			return speakName(m[1]) + " line " + m[2]
		}
		return speakName(last)
	}
	// client/server, feat/router-fix, owner/repo: say every part.
	for i, p := range keep {
		keep[i] = speakName(p)
	}
	return strings.Join(keep, " ")
}

// speakName reads a word, a file name or an identifier.
func speakName(w string) string {
	w = strings.Trim(w, "@$%^*~")
	if i := strings.IndexByte(w, '('); i > 0 {
		w = w[:i]
	}
	if w == "" {
		return ""
	}
	if properNames[w] {
		return w
	}
	if reDomain.MatchString(w) {
		return w
	}
	if m := reExt.FindStringSubmatch(w); m != nil && (fileExts[strings.ToLower(m[1])]) {
		stem := w[:len(w)-len(m[1])-1]
		return splitIdent(strings.ReplaceAll(stem, ".", " ")) + "." + m[1]
	}
	if reDotFile.MatchString(w) {
		return "dot " + splitIdent(strings.ReplaceAll(w[1:], ".", " "))
	}
	if strings.ContainsAny(w, "._-:#+=&|<>*$%@") || hasInnerUpper(w) {
		return splitIdent(w)
	}
	return w
}

func hasInnerUpper(w string) bool {
	if rePlural.MatchString(w) { // APIs, PRs
		return false
	}
	lower, upper := false, false
	for i, r := range w {
		if i > 0 && unicode.IsUpper(r) {
			upper = true
		}
		if unicode.IsLower(r) {
			lower = true
		}
	}
	return lower && upper
}

// splitIdent turns parseConfig, parse_config, HTTPServer, --dry-run and voice.Open into words.
func splitIdent(w string) (said string) {
	var out []string
	if w = decimal.ReplaceAllString(w, "$1\x00$2"); strings.Contains(w, "\x00") {
		// The dot of 3.8 is not a separator.
		defer func() { said = strings.ReplaceAll(said, "\x00", ".") }()
	}
	for _, part := range strings.FieldsFunc(w, func(r rune) bool { return strings.ContainsRune("._-:#+=&|<>*$%@~^\\,;!?()\"'/", r) && r != '\'' }) {
		if properNames[part] {
			out = append(out, part)
			continue
		}
		rs := []rune(part)
		start := 0
		for i := 1; i <= len(rs); i++ {
			if i < len(rs) {
				a, b := rs[i-1], rs[i]
				camel := unicode.IsLower(a) && unicode.IsUpper(b)
				// The last capital of a run starts a word: HTTPServer. APIs stays whole.
				acronym := i+1 < len(rs) && unicode.IsUpper(a) && unicode.IsUpper(b) && unicode.IsLower(rs[i+1]) && !(i+2 == len(rs) && rs[i+1] == 's')
				if !camel && !acronym {
					continue
				}
			}
			out = append(out, string(rs[start:i]))
			start = i
		}
	}
	// SCREAMING_SNAKE is a name, not an acronym. PascalCase reads as plain words.
	screaming := len(out) > 1 && strings.ToUpper(w) == w && strings.ContainsRune(w, '_')
	for i, p := range out {
		switch {
		case properNames[p] || len(out) == 1:
		case screaming && !knownAcronym[p], strings.ToUpper(p) != p:
			out[i] = strings.ToLower(p)
		}
	}
	return strings.Join(out, " ")
}

var decimal = regexp.MustCompile(`(\d)\.(\d)`)

var unitWords = map[string][2]string{
	"ms": {"millisecond", "milliseconds"}, "µs": {"microsecond", "microseconds"}, "μs": {"microsecond", "microseconds"},
	"us": {"microsecond", "microseconds"}, "ns": {"nanosecond", "nanoseconds"}, "s": {"second", "seconds"},
	"sec": {"second", "seconds"}, "secs": {"second", "seconds"}, "m": {"minute", "minutes"}, "min": {"minute", "minutes"},
	"mins": {"minute", "minutes"}, "h": {"hour", "hours"}, "hr": {"hour", "hours"}, "hrs": {"hour", "hours"}, "d": {"day", "days"},
	"B": {"byte", "bytes"}, "kB": {"kilobyte", "kilobytes"}, "KB": {"kilobyte", "kilobytes"}, "kb": {"kilobyte", "kilobytes"},
	"MB": {"megabyte", "megabytes"}, "mb": {"megabyte", "megabytes"}, "GB": {"gigabyte", "gigabytes"}, "gb": {"gigabyte", "gigabytes"},
	"TB": {"terabyte", "terabytes"}, "KiB": {"kibibyte", "kibibytes"}, "MiB": {"mebibyte", "mebibytes"}, "GiB": {"gibibyte", "gibibytes"},
	"Mbps": {"megabit per second", "megabits per second"}, "Gbps": {"gigabit per second", "gigabits per second"},
	"k": {"thousand", "thousand"}, "K": {"thousand", "thousand"}, "M": {"million", "million"},
	"x": {"times", "times"}, "×": {"times", "times"}, "px": {"pixel", "pixels"}, "pt": {"point", "points"},
	"fps": {"frame per second", "frames per second"}, "Hz": {"hertz", "hertz"}, "kHz": {"kilohertz", "kilohertz"},
	"MHz": {"megahertz", "megahertz"}, "GHz": {"gigahertz", "gigahertz"}, "%": {"percent", "percent"}, "°": {"degree", "degrees"},
	"Ki": {"kibibyte", "kibibytes"}, "Mi": {"mebibyte", "mebibytes"}, "Gi": {"gibibyte", "gibibytes"},
	"pp": {"percentage point", "percentage points"}, "loc": {"line", "lines"}, "LOC": {"line", "lines"},
}

// loneUnit are the units that are safe to expand when they stand apart from their number.
var loneUnit = set("ms µs μs us ns kB KB MB mb GB gb TB KiB MiB GiB fps px kHz MHz GHz Hz Mbps Gbps secs mins hrs")

func unitWord(unit, n string) string {
	w, ok := unitWords[unit]
	if !ok {
		return ""
	}
	if n == "1" {
		return w[0]
	}
	return w[1]
}

var monthNames = [...]string{
	"January", "February", "March", "April", "May", "June", "July",
	"August", "September", "October", "November", "December",
}

var abbreviations = map[string]string{
	"e.g": "for example", "eg": "for example", "i.e": "that is", "ie": "that is", "etc": "et cetera", "vs": "versus",
	"w/": "with", "w/o": "without", "aka": "also known as", "approx": "about", "tbd": "to be decided",
	"wip": "work in progress", "lgtm": "looks good to me", "ptal": "please take a look", "afaik": "as far as I know",
	"iirc": "if I remember right", "imo": "in my opinion", "imho": "in my opinion", "fyi": "for your information",
	"btw": "by the way", "asap": "as soon as possible", "nvm": "never mind", "tl;dr": "in short", "tldr": "in short",
	"atm": "at the moment", "n/a": "not available", "afaict": "as far as I can tell",
}

// spelledNames are names that are made of symbols.
var spelledNames = map[string]string{
	"c++": "C plus plus", "g++": "G plus plus", "c#": "C sharp", "f#": "F sharp", ".net": "dot net", "node.js": "Node.js",
	"next.js": "Next.js", "vue.js": "Vue.js", "three.js": "Three.js", "p.s": "P.S",
}

var slashWords = map[string]string{
	"and/or": "and or", "i/o": "I O", "tcp/ip": "TCP IP", "ci/cd": "CI CD", "n/a": "not available", "24/7": "24 7",
	"he/she": "he or she", "yes/no": "yes or no", "on/off": "on off", "a/b": "A B", "w/": "with", "w/o": "without",
}

// properNames are words with inner capitals that must not be split.
var properNames = set(`GitHub GitLab TypeScript JavaScript PostgreSQL MySQL SQLite NoSQL GraphQL WebSocket WebSockets WebGL WebGPU
	OAuth OpenAI ChatGPT macOS iOS iPadOS tvOS iPhone iPad YouTube LinkedIn VSCode NeoVim JetBrains IntelliJ PyTorch TensorFlow
	NumPy SciPy DevOps FastAPI NestJS NextJS NodeJS ReactJS VueJS DynamoDB MongoDB CouchDB RocksDB LevelDB BigQuery CloudFront
	LaTeX PowerShell PowerPoint WiFi FreeBSD OpenBSD NetBSD OpenSSL OpenAPI CoreML DuckDB ClickHouse RabbitMQ JUnit PyPI
	MacBook AirPods McDonald gRPC eBPF kB mTLS`)

var knownAcronym = set(`API APIS HTTP HTTPS URL URI JSON SQL CI CD CPU GPU RAM SSH TLS SSL TCP UDP IP DNS ID IDS UI UX CLI TUI TTY PTY PR
	AWS GCP TTL CSS HTML XML YAML TOML CSV PDF JWT ORM SDK IDE LLM AI MCP RPC VM OS DB`)

var fileExts = map[string]bool{}

func init() {
	for e := range set(`go py js ts tsx jsx mjs cjs rs c h cc cpp hpp cs java kt swift rb php pl lua sh bash zsh fish ps1 bat
		json jsonc yaml yml toml ini cfg conf env lock mod sum xml html css scss sass less svg png jpg jpeg gif webp ico
		md mdx txt rst log csv tsv sql db sqlite proto graphql tf hcl nix gd tscn tres gdshader glsl wgsl vue svelte astro
		zip gz tar bz2 xz wasm so dll dylib exe pdf wav mp3 ogg mp4 patch diff snap pem key crt service plist gradle zig
		ex exs erl hs ml clj scala dart r jl ipynb onnx`) {
		fileExts[e] = true
	}
}

func set(words string) map[string]bool {
	m := map[string]bool{}
	for w := range strings.FieldsSeq(words) {
		m[w] = true
	}
	return m
}

var (
	spaces      = regexp.MustCompile(`\s+`)
	beforeStop  = regexp.MustCompile(`\s+([,;:.!?])`)
	manyStops   = regexp.MustCompile(`([.!?;:,])(?:\s*,)+`)
	commaStop   = regexp.MustCompile(`[,;:]+\s*([.!?])`)
	stopStop    = regexp.MustCompile(`([.!?])(?:\s+[.!?])+`)
	leadingJunk = regexp.MustCompile(`^[\s,;:.)]+`)
)

// tidy makes one clean line: brackets become pauses and stray stops go.
func tidy(s string) string {
	var b strings.Builder
	for i, r := range s {
		if r == '(' {
			t := strings.TrimRight(b.String(), " ")
			if i > 0 && t != "" && !endsClause(t) && !strings.HasSuffix(t, ",") {
				b.Reset()
				b.WriteString(t + ", ")
			}
			continue
		}
		b.WriteRune(r)
	}
	s = b.String()
	s = spaces.ReplaceAllString(s, " ")
	s = beforeStop.ReplaceAllString(s, "$1")
	s = manyStops.ReplaceAllString(s, "$1")
	s = commaStop.ReplaceAllString(s, "$1")
	s = stopStop.ReplaceAllString(s, "$1")
	s = leadingJunk.ReplaceAllString(s, "")
	s = strings.TrimSpace(s)
	if r, n := utf8.DecodeRuneInString(s); unicode.IsLower(r) && (len(s) == n || !unicode.IsUpper(rune(s[n]))) {
		s = string(unicode.ToUpper(r)) + s[n:]
	}
	return s
}

// clip cuts at the last sentence that fits, else at a clause, else at a word.
func clip(s string, limit int) string {
	if limit <= 0 || utf8.RuneCountInString(s) <= limit {
		return s
	}
	end, n := 0, 0
	for i := range s { // byte offset of the limit
		if n == limit {
			end = i
			break
		}
		n++
	}
	head := s[:end]
	best := 0
	for _, e := range sentenceEnds(s) {
		if e <= end {
			best = e
		}
	}
	if best > 0 {
		return strings.TrimSpace(s[:best])
	}
	if end > 1 { // room for the stop
		_, n := utf8.DecodeLastRuneInString(head)
		head = head[:len(head)-n]
	}
	if i := strings.LastIndexAny(head, ",;:"); i > len(head)/3 {
		return strings.TrimSpace(head[:i]) + "."
	}
	if i := strings.LastIndexByte(head, ' '); i > 0 {
		return strings.TrimRight(head[:i], " ,;:") + "."
	}
	return head
}

// sentenceEnds returns the byte offset after each sentence. A dot inside router.go, 1.5 or "Dr." is not an end.
func sentenceEnds(s string) []int {
	var ends []int
	for i := 0; i < len(s); i++ {
		if s[i] != '.' && s[i] != '!' && s[i] != '?' {
			continue
		}
		j := i + 1
		for j < len(s) && strings.IndexByte(".!?\"')", s[j]) >= 0 {
			j++
		}
		if j < len(s) && s[j] != ' ' {
			continue
		}
		if s[i] == '.' && j == i+1 {
			w := s[strings.LastIndexByte(s[:i], ' ')+1 : i]
			if titles[strings.ToLower(w)] {
				continue
			}
		}
		ends = append(ends, j)
		i = j - 1
	}
	if len(s) > 0 && (len(ends) == 0 || ends[len(ends)-1] < len(s)) {
		ends = append(ends, len(s))
	}
	return ends
}

var titles = set(`dr mr mrs ms prof st no fig jr sr inc`)
