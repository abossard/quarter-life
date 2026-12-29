package voice

import (
	"strconv"
	"strings"
	"unicode"
)

// pronounce respells a speakable line for the voice: numbers as words and the names that espeak gets
// wrong. The listener still sees the original spelling. The mouth shapes come from the same words,
// so they stay in step with the audio.
func pronounce(text string) string {
	// Both espeak and the macOS voice read [[...]] as a command.
	text = strings.NewReplacer("[", " ", "]", " ", "<", " ", ">", " ", "\n", " ", "\u2212", "-", "\u00a0", " ").Replace(text)
	var out []string
	month := false
	for f := range strings.FieldsSeq(text) {
		core := strings.TrimLeft(f, `"'(`)
		lead := f[:len(f)-len(core)]
		end := len(core)
		for end > 0 && strings.IndexByte(`"'),;:!?.`, core[end-1]) >= 0 {
			end--
		}
		trail := core[end:]
		core = core[:end]
		w := pronounceWord(core)
		if month { // December 29, 2026
			if n, err := strconv.Atoi(core); err == nil && n >= 1 && n <= 31 {
				w = ordinal(n)
			}
		}
		month = monthSet[core]
		if w == "" && trail == "" {
			continue
		}
		if w == "" && len(out) > 0 {
			out[len(out)-1] += trail
			continue
		}
		out = append(out, lead+w+trail)
	}
	return strings.Join(out, " ")
}

var monthSet = set(strings.Join(monthNames[:], " "))

func pronounceWord(w string) string {
	if w == "" {
		return ""
	}
	low := strings.ToLower(w)
	if s, ok := sayAs[low]; ok {
		return s
	}
	if stem, ok := strings.CutSuffix(low, "'s"); ok {
		if s, ok := sayAs[stem]; ok {
			return s + "'s"
		}
	}
	if s := sayNumber(w); s != "" {
		return s
	}
	if s, ok := digitsAndLetters(w); ok {
		return s
	}
	if i := strings.LastIndexByte(w, '.'); i > 0 && i < len(w)-1 {
		// router.go, Node.js, example.com, rc.1
		return pronounceWord(w[:i]) + " dot " + sayExtension(w[i+1:])
	}
	if strings.IndexByte(w, '-') > 0 {
		parts := strings.FieldsFunc(w, func(r rune) bool { return r == '-' })
		for i, p := range parts {
			parts[i] = pronounceWord(p)
		}
		return strings.Join(parts, " ")
	}
	if isCaps(w) && len(w) <= 6 && !espeakSpells[w] && w != "APIs" && w != "URLs" && !capsWords[w] {
		if _, ok := lookupWord(low); !ok || len(w) == 2 || spelledCaps[w] || strings.HasSuffix(w, "s") {
			return spellOut(w)
		}
		return low // FAIL, NULL, DONE: a shouted word
	}
	return w
}

// isCaps says whether w is all capitals, but for a plural s.
func isCaps(w string) bool {
	w = strings.TrimSuffix(w, "s")
	if len(w) < 2 {
		return false
	}
	for i := range len(w) {
		if w[i] < 'A' || w[i] > 'Z' {
			return false
		}
	}
	return true
}

// spellOut separates letters. "A" on its own would be read as the article.
func spellOut(w string) string {
	var b strings.Builder
	for i, r := range w {
		if i > 0 && r == 's' {
			b.WriteString("'s")
			break
		}
		if i > 0 {
			b.WriteByte(' ')
		}
		if r == 'A' || r == 'a' {
			b.WriteString("eh")
			continue
		}
		b.WriteRune(unicode.ToUpper(r))
	}
	return b.String()
}

func sayExtension(e string) string {
	if n := sayNumber(e); n != "" {
		return n
	}
	low := strings.ToLower(e)
	if s, ok := sayAs["."+low]; ok {
		return s
	}
	if _, ok := lookupWord(low); ok && len(low) > 1 {
		return low
	}
	if len(low) <= 4 {
		return spellOut(strings.ToUpper(low))
	}
	return low
}

// digitsAndLetters reads p95, x86, h264, utf8 and k8s: letters, then the number.
func digitsAndLetters(w string) (string, bool) {
	var parts []string
	start, digit := 0, false
	for i, r := range w {
		d := r >= '0' && r <= '9'
		if !d && !unicode.IsLetter(r) {
			return "", false
		}
		if i > start && d != digit {
			parts = append(parts, w[start:i])
			start = i
		}
		digit = d
	}
	parts = append(parts, w[start:])
	if len(parts) < 2 {
		return "", false
	}
	for i, p := range parts {
		if n := sayNumber(p); n != "" {
			parts[i] = n
		} else if _, ok := lookupWord(strings.ToLower(p)); !ok || len(p) < 3 {
			parts[i] = spellOut(strings.ToUpper(p))
		}
	}
	return strings.Join(parts, " "), true
}

var (
	smallNumbers = strings.Fields(`zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen
		fifteen sixteen seventeen eighteen nineteen`)
	tens     = strings.Fields(`zero ten twenty thirty forty fifty sixty seventy eighty ninety`)
	ordinals = map[string]string{"one": "first", "two": "second", "three": "third", "five": "fifth", "eight": "eighth", "nine": "ninth", "twelve": "twelfth"}
)

// cardinal gives the words of n, which must not be negative.
func cardinal(n int) string {
	switch {
	case n < 20:
		return smallNumbers[n]
	case n < 100:
		if n%10 == 0 {
			return tens[n/10]
		}
		return tens[n/10] + " " + smallNumbers[n%10]
	}
	for _, p := range []struct {
		size int
		name string
	}{{1_000_000_000, "billion"}, {1_000_000, "million"}, {1000, "thousand"}, {100, "hundred"}} {
		if n >= p.size {
			s := cardinal(n/p.size) + " " + p.name
			if n%p.size != 0 {
				s += " " + cardinal(n%p.size)
			}
			return s
		}
	}
	return ""
}

func ordinal(n int) string {
	w := strings.Fields(cardinal(n))
	last := w[len(w)-1]
	switch o, ok := ordinals[last]; {
	case ok:
		last = o
	case strings.HasSuffix(last, "y"):
		last = last[:len(last)-1] + "ieth"
	default:
		last += "th"
	}
	w[len(w)-1] = last
	return strings.Join(w, " ")
}

func sayDigits(s string) string {
	out := make([]string, 0, len(s))
	for i := range len(s) {
		if s[i] >= '0' && s[i] <= '9' {
			out = append(out, smallNumbers[s[i]-'0'])
		}
	}
	return strings.Join(out, " ")
}

// sayNumber reads 42, 1,234, 3.25, 42%, 3:45, 1.12.40, 127.0.0.1 and 2nd. It returns "" for anything else.
func sayNumber(w string) string {
	if w == "" || strings.Trim(w, "0123456789") == w {
		return ""
	}
	if s, ok := strings.CutSuffix(w, "%"); ok {
		if n := sayNumber(s); n != "" {
			return n + " percent"
		}
		return ""
	}
	if len(w) > 2 {
		switch n, suffix := w[:len(w)-2], strings.ToLower(w[len(w)-2:]); suffix {
		case "st", "nd", "rd", "th":
			if v, err := strconv.Atoi(n); err == nil && v < 1_000_000 {
				return ordinal(v)
			}
		}
	}
	if s, ok := strings.CutPrefix(w, "-"); ok {
		if n := sayNumber(s); n != "" {
			return "minus " + n
		}
		return ""
	}
	if strings.Trim(w, "0123456789.,:") != "" {
		return ""
	}
	if h, m, ok := strings.Cut(w, ":"); ok {
		var parts []string
		for _, p := range append([]string{h}, strings.Split(m, ":")...) {
			switch v, err := strconv.Atoi(p); {
			case err != nil:
				return ""
			case v == 0 && len(parts) > 0:
				parts = append(parts, "o'clock")
			case len(p) == 2 && p[0] == '0' && len(parts) > 0:
				parts = append(parts, "oh "+cardinal(v))
			default:
				parts = append(parts, cardinal(v))
			}
		}
		return strings.Join(parts, " ")
	}
	parts := strings.Split(w, ".")
	switch len(parts) {
	case 1:
	case 2:
		if whole, frac := sayWhole(parts[0]), sayDigits(parts[1]); whole != "" && frac != "" {
			return whole + " point " + frac
		}
		return ""
	default:
		sep := " point "
		if len(parts) == 4 {
			sep = " dot " // an address
		}
		for i, p := range parts {
			if parts[i] = sayWhole(p); parts[i] == "" {
				return ""
			}
		}
		return strings.Join(parts, sep)
	}
	return sayWhole(w)
}

func sayWhole(s string) string {
	plain := strings.ReplaceAll(s, ",", "")
	n, err := strconv.Atoi(plain)
	switch {
	case plain == "":
		return ""
	case err != nil, len(plain) > 12, len(plain) > 1 && plain[0] == '0':
		return sayDigits(plain)
	case len(s) == 4 && n%1000 != 0 && n/100%10 == 0 && n%100 < 10:
		return cardinal(n) // 2005
	case len(s) == 4 && n%1000 != 0:
		// Years, ports and sizes are said in pairs: 2026, 8080, 1024.
		if n%100 == 0 {
			return cardinal(n/100) + " hundred"
		}
		if n%100 < 10 {
			return cardinal(n/100) + " oh " + cardinal(n%100)
		}
		return cardinal(n/100) + " " + cardinal(n%100)
	}
	return cardinal(n)
}

// espeakSpells are initialisms that espeak already reads letter by letter, and more smoothly than
// letters that stand apart.
var espeakSpells = set(`API URL URI HTTP HTTPS HTML XML CSS CSV PDF ID PR UI UX DB CD CPU GPU SSH SSL TLS TCP UDP DNS CLI TTY TTL
	JWT MCP LLM SDK RPC CRT PC TV USA UK FAQ DIY OK HPA`)

// spelledCaps are initialisms that look like a word of the dictionary.
var spelledCaps = set(`IDE AWS ETA GPT ESP DOM SAN PID TAO`)

// capsWords are capitals that are read as a word.
var capsWords = set(`JSON YAML TOML RAM ROM REST CRUD NASA ASCII CORS SAML README TODO CLAUDE AGENTS LICENSE MAKE CHANGELOG`)

// sayAs respells what espeak gets wrong. Every entry was checked against espeak's phonemes.
var sayAs = map[string]string{
	"todo": "to do", "todos": "to do's", "kubectl": "kube control", "k8s": "kubernetes", "async": "eh sync", "stdin": "standard in",
	"stdout": "standard out", "stderr": "standard error", "goroutine": "go routine", "goroutines": "go routines", "enum": "ee num",
	"enums": "ee nums", "tuios": "tooey O S", "sql": "sequel", "mysql": "my sequel", "sqlite": "sequel light",
	"postgres": "post gress", "postgresql": "post gress", "websocket": "web socket", "websockets": "web sockets", "regex": "redgex",
	"devops": "dev ops", "golang": "go lang", "numpy": "num pie", "pytest": "pie test", "nextjs": "next J S", "nginx": "engine X",
	"nosql": "no sequel", "wasm": "wazm", "tmux": "tee mux", "vscode": "V S code", "vite": "veet",
	"ios": "eye O S", "macos": "mac O S", "latex": "lay tech", "grpc": "G R P C", "ebpf": "E B P F", "rc": "R C", "i18n": "internationalization", "a11y": "accessibility", "l10n": "localization", "pm": "P M", "gui": "gooey", "guis": "gooeys",
	"eslint": "E S lint", "zsh": "Z shell", "yml": "yammel", "yaml": "yammel", "toml": "tommel", "config": "con-fig", "oauth": "oh auth",
	"cwd": "current folder", "impl": "implementation", "ctx": "context", "cfg": "config", "msg": "message", "pkg": "package", "ascii": "ascii",
	"src": "source", "utils": "you tills", "util": "you till", "init": "in it", "github": "git hub",
	"gitlab": "git lab", "graphql": "graph Q L", "redis": "reddis", "scss": "S C S S", "o'clock": "o'clock", "webp": "web P",
	"%": "percent", "&": "and", "+": "plus", "=": "equals", "/": "slash", "@": "at", "*": "star", "#": "hash", "$": "dollar", "-": "",
	".md": "M D", ".ts": "T S", ".go": "go", ".rs": "R S", ".js": "J S", ".py": "pie", ".h": "H", ".c": "C", ".sh": "S H",
	".json": "jason", "json": "jason", ".yml": "yammel", ".yaml": "yammel", ".toml": "tommel", ".cfg": "config", ".sql": "sequel",
	".io": "I O", ".ai": "eh I", ".app": "app", ".wasm": "wazm", ".lock": "lock", ".log": "log", ".env": "env", ".txt": "text",
	".mod": "mod", ".md5": "M D five", ".zip": "zip", ".tar": "tar", ".gz": "G Z", ".html": "HTML", ".css": "CSS", ".tsx": "T S X",
	".jsx": "J S X", ".gd": "G D", ".com": "com", ".org": "org", ".net": "net", ".dev": "dev", ".co": "co",
}
