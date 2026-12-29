package voice

import (
	"slices"
	"strings"
	"unicode"
	"unicode/utf8"
)

// Speech recognition writes a name that it does not know as the nearest one that it does: Riza for Rizal, Marley for
// Malee. It still writes it as a name, with a capital in the middle of a sentence. Whoever listens knows who is in the
// room, so useHints puts the name there that sounds nearly the same. It touches nothing else, so that a hint never
// shows up in a sentence that has no name in it.

const (
	maxHints     = 200
	maxHintLen   = 60
	maxHintWords = 4
	shortestTerm = 5   // sounds
	cheapest     = 0.4 // what one sound more or less costs at least

	// alike is how far apart a name and what was heard may be, from 0 for the same sounds to 1. A word that the
	// dictionary has is often meant as it is, so it must be nearer.
	alike, alikeKnown = 0.36, 0.2
	// ahead is how much closer a name must be than the next one.
	ahead = 0.06
	// alikeTerm is for a term like goroutine. It sounds like ordinary words, so it must fit exactly.
	alikeTerm = 0.04
)

// hint is a name or a term that may come up.
type hint struct {
	text    string
	words   string // plain, to see whether it was heard as it is written
	sounds  []byte
	letters []byte
	name    bool // of a person, a room or a thing, written with a capital
}

// useHints writes the hints that were spoken the way they are spelled.
func useHints(text string, hints []string) string {
	hs := readHints(hints)
	if len(hs) == 0 {
		return text
	}
	ws := splitWords(text)
	var b strings.Builder
	at := 0
	for i := 0; i < len(ws); {
		h, n := matchHint(ws[i:], hs)
		if n == 0 {
			i++
			continue
		}
		b.WriteString(text[at:ws[i].start])
		b.WriteString(h.text)
		if strings.HasSuffix(ws[i+n-1].text, "'s") && !strings.HasSuffix(h.words, "s") {
			b.WriteString("'s")
		}
		at = ws[i+n-1].end
		i += n
	}
	b.WriteString(text[at:])
	return b.String()
}

func readHints(hints []string) []hint {
	var out []hint
	for _, s := range hints[:min(len(hints), maxHints)] {
		s = strings.Join(strings.Fields(s), " ")
		h := hint{text: s, words: plainWords(s), sounds: soundsOf(s), letters: lettersOf(s)}
		first, _ := utf8.DecodeRuneInString(s)
		h.name = unicode.IsUpper(first) && strings.ToUpper(s) != s
		if len(s) <= maxHintLen && len(h.letters) >= 2 && len(h.sounds) >= 2 {
			out = append(out, h)
		}
	}
	return out
}

// heardWord is a word of the transcript with its place.
type heardWord struct {
	text       string
	sounds     []byte
	letters    []byte
	start, end int
	opens      bool // a sentence
	closed     bool // by a mark, so that no name goes on behind it
	comma      bool
}

func splitWords(text string) []heardWord {
	var out []heardWord
	opens := true
	for i := 0; i < len(text); {
		r, n := utf8.DecodeRuneInString(text[i:])
		if !unicode.IsLetter(r) && !unicode.IsDigit(r) {
			if len(out) > 0 && r != ' ' {
				w := &out[len(out)-1]
				w.closed = true
				w.comma = w.comma || r == ','
			}
			opens = opens || strings.ContainsRune(".!?", r)
			i += n
			continue
		}
		start := i
		for i < len(text) {
			r, n := utf8.DecodeRuneInString(text[i:])
			if !unicode.IsLetter(r) && !unicode.IsDigit(r) && !(strings.ContainsRune("'’-", r) && i+n < len(text) && text[i+n] != ' ') {
				break
			}
			i += n
		}
		w := strings.ReplaceAll(text[start:i], "’", "'")
		bare := strings.TrimSuffix(w, "'s")
		out = append(out, heardWord{text: w, sounds: soundsOf(bare), letters: lettersOf(bare), start: start, end: i, opens: opens})
		opens = false
	}
	return out
}

// matchHint finds the hint that the first words are, and how many words it takes.
func matchHint(ws []heardWord, hs []hint) (best hint, taken int) {
	score, next := 1.0, 1.0
	var said string
	var sounds, letters []byte
	for n := 1; n <= min(maxHintWords, len(ws)); n++ {
		said = strings.TrimSpace(strings.TrimSuffix(said, "'s") + " " + strings.TrimSuffix(ws[n-1].text, "'s"))
		sounds, letters = append(sounds, ws[n-1].sounds...), append(letters, ws[n-1].letters...)
		plain := plainWords(said)
		if i := slices.IndexFunc(hs, func(h hint) bool { return h.words == plain }); i >= 0 {
			// Mark and May are names and words, so what is written already stays, but Grafana gets its capital.
			if hs[i].name && slices.ContainsFunc(strings.Fields(hs[i].words), isKnown) {
				return hint{text: said}, n
			}
			return hs[i], n
		}
		limit := 0.0
		if areNames(ws[:n]) {
			limit = alike
			if n == 1 && isKnown(said) {
				limit = alikeKnown
			}
		}
		for _, h := range hs {
			most := float64(alikeTerm)
			if h.name {
				most = 2 * limit // the letters may be nearer
			}
			if most == 0 || !h.name && len(h.sounds) < shortestTerm || tooLong(sounds, h.sounds, most) {
				continue
			}
			d := distance(sounds, h.sounds, soundCost)
			if h.name {
				d = (d + distance(letters, h.letters, letterCost)) / 2
				most = limit
			}
			switch {
			case d > most:
			case d < score && h.text != best.text:
				best, taken, score, next = h, n, d, score
			case d < score:
				taken, score = n, d
			case h.text != best.text:
				next = min(next, d)
			}
		}
		if ws[n-1].closed {
			break
		}
	}
	if taken == 0 || best.name && next-score < ahead {
		return hint{}, 0
	}
	return best, taken
}

// areNames says whether the recognizer wrote these words as a name: with capitals inside a sentence, or as somebody
// who is called at its start. JSON is no name.
func areNames(ws []heardWord) bool {
	for _, w := range ws {
		first, size := utf8.DecodeRuneInString(w.text)
		if !unicode.IsUpper(first) || strings.HasPrefix(w.text, "I'") || w.text == "I" || size < len(w.text) && strings.ToUpper(w.text) == w.text {
			return false
		}
	}
	if !ws[0].opens {
		return true
	}
	last := ws[len(ws)-1]
	return last.comma && !openers[strings.ToLower(ws[0].text)]
}

// openers are words that stand in front of a comma at the start of a sentence and are no names.
var openers = set("a after again ah all also alright and anyway as at before besides but by careful correct cool damn done exactly " +
	"finally fine first for from good great hello hey hi hm honestly however if in indeed instead it just last later listen look " +
	"maybe meanwhile my next nice no nope not now of oh ok okay on once otherwise perfect perhaps please right say second see she " +
	"since so sometimes sorry still sure thank thanks that the then there they third this though thus to today tomorrow " +
	"true uh um wait we well what when while with yeah yep yes yesterday you")

// isKnown says whether the dictionary has a word. Common names are in it too.
func isKnown(w string) bool {
	_, ok := lookupWord(strings.ToLower(w))
	return ok
}

func plainWords(s string) string {
	return strings.Join(strings.FieldsFunc(strings.ToLower(s), func(r rune) bool { return !unicode.IsLetter(r) && !unicode.IsDigit(r) }), " ")
}

func soundsOf(s string) []byte {
	var out []byte
	for _, p := range phonemes(pronounce(s)) {
		if p.code != pauseLong && p.code != pauseShort && p.code != pauseWord {
			out = append(out, p.code)
		}
	}
	return out
}

// lettersOf gives the letters of a name in a form in which languages differ less.
func lettersOf(s string) []byte {
	s = lettersAlike.Replace(strings.ToLower(s))
	var out []byte
	for i := range len(s) {
		if s[i] >= 'a' && s[i] <= 'z' && (len(out) == 0 || out[len(out)-1] != s[i]) {
			out = append(out, s[i])
		}
	}
	return out
}

var lettersAlike = strings.NewReplacer("ph", "f", "ck", "k", "qu", "kw", "q", "k", "x", "ks", "sch", "sh", "ee", "i", "oo", "u", "ou", "u",
	"y", "i", "é", "e", "è", "e", "á", "a", "à", "a", "ä", "a", "ã", "a", "ö", "o", "ó", "o", "ô", "o", "ü", "u", "ú", "u", "í", "i", "ñ", "n", "ç", "s")

// tooLong says whether the lengths alone put two words further apart than most.
func tooLong(a, b []byte, most float64) bool {
	return cheapest*float64(max(len(a), len(b))-min(len(a), len(b))) > most*float64(max(len(a), len(b)))
}

// distance is the cost of turning one word into the other, from 0 to about 1.
func distance(a, b []byte, cost func(a, b byte) float64) float64 {
	if len(a) == 0 || len(b) == 0 {
		return 1
	}
	row := make([]float64, len(b)+1)
	for j, y := range b {
		row[j+1] = row[j] + cost(0, y)
	}
	for _, x := range a {
		diagonal := row[0]
		row[0] += cost(x, 0)
		for j, y := range b {
			c := min(diagonal+cost(x, y), row[j]+cost(0, y), row[j+1]+cost(x, 0))
			diagonal, row[j+1] = row[j+1], c
		}
	}
	return row[len(b)] / float64(max(len(a), len(b)))
}

func soundCost(a, b byte) float64 {
	return classCost(a, b, isVowelCode, []string{"pb", "td", "kg", "fv", "szSZ", "SZjC", "TDtdfs", "mn", "nN", "lr", "wv", "yj"}, "hr")
}

func letterCost(a, b byte) float64 {
	return classCost(a, b, func(c byte) bool { return strings.IndexByte("aeiou", c) >= 0 }, []string{"pb", "td", "kgc", "fv", "sz", "sc", "mn", "lr", "wv", "ij", "gj"}, "h")
}

// classCost compares two sounds or letters. 0 stands for nothing.
func classCost(a, b byte, vowel func(byte) bool, near []string, faint string) float64 {
	if a == b {
		return 0
	}
	if a == 0 || b == 0 {
		switch c := a + b; {
		case strings.IndexByte(faint, c) >= 0:
			return cheapest
		case vowel(c):
			return 0.6
		}
		return 0.9
	}
	if vowel(a) && vowel(b) || slices.ContainsFunc(near, func(s string) bool { return strings.IndexByte(s, a) >= 0 && strings.IndexByte(s, b) >= 0 }) {
		return 0.4
	}
	return 1
}
