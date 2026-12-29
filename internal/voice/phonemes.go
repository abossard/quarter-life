package voice

import (
	"bytes"
	"compress/gzip"
	_ "embed"
	"io"
	"sort"
	"strings"
	"sync"
)

// cmudict.gz is the CMU Pronouncing Dictionary, packed by gen_dict.go: sorted lines of a word and its
// phones, one byte each, with ' before the main stress.
//
//go:embed cmudict.gz
var cmudictGz []byte

var cmudict = sync.OnceValue(func() []byte {
	z, err := gzip.NewReader(bytes.NewReader(cmudictGz))
	if err != nil {
		return nil
	}
	b, err := io.ReadAll(z)
	if err != nil {
		return nil
	}
	return b
})

// lookupWord returns the phones of a word in lower case.
func lookupWord(w string) (string, bool) {
	d := cmudict()
	line := func(i int) (word, phones string, start int) { // the line that holds offset i
		start = bytes.LastIndexByte(d[:i], '\n') + 1
		end := start + bytes.IndexByte(d[start:], '\n')
		word, phones, _ = strings.Cut(string(d[start:end]), " ")
		return word, phones, start
	}
	i := sort.Search(len(d), func(i int) bool { got, _, _ := line(i); return got >= w })
	if i == len(d) {
		return "", false
	}
	got, phones, _ := line(i)
	return phones, got == w
}

// letterNames are the phones of a spelled letter, a to z.
var letterNames = [...]string{
	"'e", "b'Y", "s'Y", "d'Y", "'Y", "'Ef", "j'Y", "'ec", "'a", "j'e", "k'e", "'El", "'Em", "'En", "'o", "p'Y", "ky'U", "'Ar",
	"'Es", "t'Y", "y'U", "v'Y", "d'^bxlyU", "'Eks", "w'a", "z'Y",
}

// phone is one sound: a code of phonemes.go, a pause between sentences or a possible one between words.
type phone struct {
	code   byte
	stress bool
}

const (
	pauseLong  = '.' // the voice stops here
	pauseShort = ',' // the voice may stop here
	pauseWord  = ' ' // a word ends; seldom a pause
)

// phonemes gives the sounds of a line that pronounce has respelled.
func phonemes(text string) []phone {
	out := []phone{{code: pauseLong}}
	add := func(s string) {
		stress := false
		for i := range len(s) {
			if s[i] == '\'' {
				stress = true
				continue
			}
			out = append(out, phone{s[i], stress})
			stress = false
		}
	}
	pause := func(p byte) {
		if last := &out[len(out)-1]; strings.IndexByte("., ", last.code) >= 0 {
			if p != pauseWord && last.code != pauseLong {
				last.code = p
			}
			return
		}
		out = append(out, phone{code: p})
	}
	start := -1
	for i := 0; i <= len(text); i++ {
		if i < len(text) && (text[i] >= 'a' && text[i] <= 'z' || text[i] >= 'A' && text[i] <= 'Z' || text[i] == '\'' || text[i] >= 0x80) {
			if start < 0 {
				start = i
			}
			continue
		}
		if start >= 0 {
			add(wordPhones(text[start:i]))
			start = -1
		}
		if i == len(text) {
			break
		}
		switch text[i] {
		case '.', '!', '?', ';', ':':
			pause(pauseLong)
		case ',', '(', ')', '"':
			pause(pauseShort)
		default:
			pause(pauseWord)
		}
	}
	pause(pauseLong)
	return out
}

// wordPhones sounds out one word: an initialism, a dictionary word, a form or a compound of one, else by letters.
func wordPhones(w string) string {
	w = strings.Trim(w, "'")
	if w == "" {
		return ""
	}
	if w == "eh" { // the spelled letter A, see spellOut
		return letterNames[0]
	}
	plain := foldAccents(strings.ToLower(w))
	if len(w) == 1 && plain != "a" {
		return spellPhones(plain)
	}
	if isCaps(w) && !capsWords[w] {
		return spellPhones(plain)
	}
	if p, ok := knownPhones(plain); ok {
		return p
	}
	for i := len(plain) - 3; i >= 3; i-- { // codebase, workspace, webhook: the longest first half
		a, ok := lookupWord(plain[:i])
		if !ok {
			continue
		}
		if b, ok := knownPhones(plain[i:]); ok {
			return a + strings.ReplaceAll(b, "'", "")
		}
	}
	return soundOut(plain)
}

func spellPhones(w string) string {
	var b strings.Builder
	for i := range len(w) {
		switch {
		case w[i] < 'a' || w[i] > 'z':
		case w[i] == 's' && i > 0 && i == len(w)-1 && len(w) > 2:
			b.WriteByte('z') // APIs. A real final S is close enough on the lips.
		default:
			b.WriteString(letterNames[w[i]-'a'])
		}
	}
	return b.String()
}

// knownPhones finds a word or its regular forms.
func knownPhones(w string) (string, bool) {
	if p, ok := lookupWord(w); ok {
		return p, true
	}
	for _, s := range [...]struct{ suffix, add, phones string }{
		{"'s", "", "z"}, {"s'", "", "z"}, {"es", "", "xz"}, {"es", "e", "z"}, {"s", "", "z"}, {"ied", "y", "d"}, {"ed", "", "d"}, {"ed", "e", "d"},
		{"ing", "", "ig"}, {"ing", "e", "ig"}, {"er", "", "R"}, {"er", "e", "R"}, {"ers", "", "Rz"}, {"ly", "", "lY"}, {"able", "", "xbxl"},
		{"able", "e", "xbxl"}, {"ness", "", "nxs"}, {"less", "", "lxs"},
	} {
		stem, ok := strings.CutSuffix(w, s.suffix)
		if !ok || len(stem) < 2 {
			continue
		}
		for _, base := range []string{stem + s.add, undouble(stem)} {
			if p, ok := lookupWord(base); ok {
				return p + s.phones, true
			}
		}
	}
	for _, pre := range [...]struct{ prefix, phones string }{
		{"re", "rY"}, {"un", "^n"}, {"pre", "prY"}, {"de", "dY"}, {"sub", "s^b"}, {"non", "nAn"}, {"mis", "mis"}, {"multi", "m^ltY"}, {"auto", "Oto"},
		{"micro", "makro"}, {"meta", "mEtx"}, {"mono", "mAno"}, {"over", "ovR"},
	} {
		if stem, ok := strings.CutPrefix(w, pre.prefix); ok && len(stem) > 2 {
			if p, ok := lookupWord(stem); ok {
				return pre.phones + p, true
			}
		}
	}
	return "", false
}

func undouble(w string) string {
	if n := len(w); n > 3 && w[n-1] == w[n-2] {
		return w[:n-1]
	}
	return w
}

var accents = strings.NewReplacer(
	"ä", "e", "ö", "o", "ü", "u", "ß", "ss", "à", "a", "á", "a", "â", "a", "ã", "a", "å", "o", "æ", "e", "ç", "s", "è", "e", "é", "e", "ê", "e", "ë", "e",
	"ì", "i", "í", "i", "î", "i", "ï", "i", "ñ", "n", "ò", "o", "ó", "o", "ô", "o", "õ", "o", "ø", "o", "œ", "e", "ù", "u", "ú", "u", "û", "u", "ý", "y",
	"č", "ch", "š", "sh", "ž", "z", "ł", "w", "ń", "n", "ś", "sh", "ć", "ch", "ę", "en", "ą", "on", "ğ", "g", "ş", "sh", "ı", "i",
)

func foldAccents(w string) string {
	w = accents.Replace(w)
	return strings.Map(func(r rune) rune {
		if r >= 0x80 {
			return -1
		}
		return r
	}, w)
}

// spellings are the letter rules for words that no dictionary holds, longest first.
var spellings = [...]struct{ letters, phones string }{
	{"tion", "Sxn"}, {"sion", "Zxn"}, {"ough", "o"}, {"eigh", "e"}, {"ture", "cR"}, {"augh", "O"},
	{"igh", "a"}, {"tch", "c"}, {"dge", "j"}, {"sch", "S"}, {"eau", "o"}, {"ous", "xs"}, {"que", "k"}, {"air", "Er"}, {"ear", "ir"}, {"eer", "ir"},
	{"our", "Or"}, {"oor", "Or"}, {"ing", "ig"}, {"ch", "c"}, {"sh", "S"}, {"th", "0"}, {"ph", "f"}, {"gh", "G"}, {"ck", "k"}, {"ng", "g"},
	{"nk", "gk"}, {"qu", "kw"}, {"wh", "w"}, {"wr", "r"}, {"kn", "n"}, {"ps", "s"}, {"ee", "Y"}, {"ea", "Y"}, {"oo", "U"}, {"ou", "W"}, {"ow", "o"},
	{"oi", "X"}, {"oy", "X"}, {"ai", "e"}, {"ay", "e"}, {"ei", "e"}, {"ey", "Y"}, {"ie", "Y"}, {"au", "O"}, {"aw", "O"}, {"oa", "o"}, {"oe", "o"},
	{"ue", "U"}, {"ew", "U"}, {"ui", "U"}, {"eu", "U"}, {"ar", "Ar"}, {"er", "R"}, {"ir", "R"}, {"ur", "R"}, {"or", "Or"}, {"ss", "s"}, {"zz", "z"},
	{"ll", "l"}, {"tt", "t"}, {"dd", "d"}, {"pp", "p"}, {"bb", "b"}, {"mm", "m"}, {"nn", "n"}, {"ff", "f"}, {"gg", "G"}, {"rr", "r"}, {"cc", "k"},
	{"x", "ks"}, {"j", "j"}, {"b", "b"}, {"d", "d"}, {"f", "f"}, {"h", "h"}, {"k", "k"}, {"l", "l"}, {"m", "m"}, {"n", "n"}, {"p", "p"}, {"q", "k"},
	{"r", "r"}, {"s", "s"}, {"t", "t"}, {"v", "v"}, {"w", "w"}, {"z", "z"},
}

var shortVowel = map[byte]string{'a': "@", 'e': "E", 'i': "i", 'o': "A", 'u': "^", 'y': "i"}
var longVowel = map[byte]string{'a': "e", 'e': "Y", 'i': "a", 'o': "o", 'u': "U", 'y': "a"}

func isVowel(c byte) bool { return strings.IndexByte("aeiouy", c) >= 0 }

// soundOut applies the letter rules. The mouth only needs the rough shape of the word.
func soundOut(w string) string {
	var b strings.Builder
	stressed := false
	put := func(p string) {
		if !stressed && strings.ContainsAny(p, "A@^OWaEReiYoXuU") {
			b.WriteByte('\'')
			stressed = true
		}
		b.WriteString(p)
	}
next:
	for i := 0; i < len(w); {
		for _, r := range spellings {
			if strings.HasPrefix(w[i:], r.letters) {
				put(r.phones)
				i += len(r.letters)
				continue next
			}
		}
		c := w[i]
		after := byte(0)
		if i+1 < len(w) {
			after = w[i+1]
		}
		switch {
		case c == 'c':
			if after != 0 && strings.IndexByte("eiy", after) >= 0 {
				put("s")
			} else {
				put("k")
			}
		case c == 'g':
			if after != 0 && strings.IndexByte("eiy", after) >= 0 && i > 0 {
				put("j")
			} else {
				put("G")
			}
		case c == 'y' && i == 0 && isVowel(after):
			put("y")
		case c == 'y' && i == len(w)-1:
			put("Y")
		case c == 'e' && i == len(w)-1 && i > 2:
			// silent
		case isVowel(c):
			long := i == len(w)-1 || i == len(w)-3 && w[len(w)-1] == 'e' && !isVowel(after)
			if long {
				put(longVowel[c])
			} else {
				put(shortVowel[c])
			}
		}
		i++
	}
	return b.String()
}

// phones are the sounds of a respelled line in the mouth of one of the models.
func (k *sounds) phones(text string) []phone {
	ps := phonemes(text)
	if k.british {
		ps = british(ps)
	}
	return ps
}

// british turns the sounds of an American dictionary into those of southern England. The second voice model reads its
// lines that way for everybody, whatever accent the speaker has.
func british(ps []phone) []phone {
	out := make([]phone, 0, len(ps)+8)
	for i, p := range ps {
		next, after := byte(0), byte(0) // the next sound, across a word but not across a pause
		if i+1 < len(ps) {
			next = ps[i+1].code
		}
		if next == pauseWord && i+2 < len(ps) {
			after = ps[i+2].code
		} else {
			after = next
		}
		switch p.code {
		case 'r': // only before a vowel; near, square and cure end in a schwa instead
			switch {
			case isVowelCode(after):
				out = append(out, p)
			case i > 0 && (ps[i-1].code == 'i' || ps[i-1].code == 'E' || ps[i-1].code == 'u'):
				out = append(out, phone{code: 'x'})
			}
		case 'R': // nurse, letter
			if p.stress {
				out = append(out, phone{'^', true})
			} else {
				out = append(out, phone{code: 'x'})
			}
			if isVowelCode(after) {
				out = append(out, phone{code: 'r'})
			}
		case 'o': // goat
			out = append(out, phone{'x', p.stress}, phone{code: 'u'})
		case 'A': // lot has round lips, start and father do not
			if next != 'r' {
				p.code = 'O'
			}
			out = append(out, p)
		default:
			out = append(out, p)
		}
	}
	return out
}

func isVowelCode(c byte) bool { return c != 0 && strings.IndexByte("A@^xOWaEReiYoXuU", c) >= 0 }
