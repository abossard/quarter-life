package manager

import (
	"hash/fnv"
	"math/rand/v2"
	"regexp"
	"slices"
	"strings"
	"time"
	"unicode"
)

const (
	maxName     = 40
	maxTitle    = 60
	maxRoomName = 40
	maxMotto    = 80
	// recent is how long somebody who was asked about counts as present before the world shows them.
	recent = 30 * time.Second
)

var byID = func() map[string]*job {
	m := map[string]*job{}
	for i := range jobs {
		m[jobs[i].id] = &jobs[i]
	}
	return m
}()

var wordOf = regexp.MustCompile(`[a-z]+[0-9]*[a-z]*|[0-9]+[a-z]+`)

// tokens splits a name such as "e2e-testRunner_2" into lower-case words.
func tokens(s string) []string {
	if len(s) > 400 {
		s = s[:400]
	}
	var b strings.Builder
	lower := false
	for _, r := range s {
		if unicode.IsUpper(r) && lower {
			b.WriteByte(' ')
		}
		lower = unicode.IsLower(r)
		b.WriteRune(unicode.ToLower(r))
	}
	return wordOf.FindAllString(b.String(), -1)
}

// jobOf guesses what somebody does. Their own name says most, then their task, then the room.
func jobOf(p Person) string {
	score := map[string]int{}
	count := func(text string, weight int) {
		seen := map[string]bool{}
		for _, t := range tokens(text) {
			if seen[t] {
				continue
			}
			seen[t] = true
			for i := range jobs {
				j := &jobs[i]
				if slices.Contains(j.sure, t) {
					score[j.id] += 2 * weight
				} else if slices.Contains(j.words, t) {
					score[j.id] += weight
				}
			}
		}
	}
	name := p.Real
	if strings.EqualFold(name, p.Harness) || slices.Contains(harnessWords, strings.ToLower(name)) {
		name = "" // The name is that of the program, and says nothing.
	}
	count(name, 9)
	count(p.Task, 3)
	count(p.SessionName, 2)
	best, top := general, 0
	for i := range jobs {
		if s := score[jobs[i].id]; s > top {
			best, top = jobs[i].id, s
		}
	}
	return best
}

// harnessWords are window names that only name the program.
var harnessWords = []string{"claude", "claude code", "claude-code", "codex", "gemini", "gemini-cli", "opencode", "aider", "goose", "amp", "crush", "cursor-agent", "copilot", "agent", "shell", "bash", "zsh", "fish"}

func seedOf(parts ...string) uint64 {
	h := fnv.New64a()
	for _, p := range parts {
		h.Write([]byte(p))
		h.Write([]byte{0})
	}
	return h.Sum64()
}

// company is who a new person has to fit in with.
type company struct {
	// present and left hold whole names and first names as plain words: of those who are here, and of those who may come back.
	present, left map[string]bool
	titles        map[string]bool
	// women and all count the keep, room counts the pronouns of the room.
	women, all int
	room       map[string]int
}

func newCompany() *company {
	return &company{present: map[string]bool{}, left: map[string]bool{}, titles: map[string]bool{}, room: map[string]int{}}
}

func (c *company) add(n Name, sameRoom bool) {
	hold(c.present, n)
	c.titles[plain(n.Title)] = true
	c.all++
	if n.Pronouns == "she/her" {
		c.women++
	}
	if sameRoom {
		c.room[n.Pronouns]++
	}
}

// reserve keeps the name of somebody who left from being given again while others are free.
func (c *company) reserve(n Name) { hold(c.left, n) }

func hold(names map[string]bool, n Name) {
	first := firstOf(n.Display)
	names[plain(n.Display)], names[plain(first)], names[sameSound+soundOf(first)] = true, true, true
}

// sameSound marks how a first name sounds, so that Hana and Hannah are not both here for a voice to mix up.
const sameSound = "sounds like "

// dealPronouns keeps at least half of the people women, mixes each room, and leaves the rest to a shuffled deck.
func (c *company) dealPronouns(r *rand.Rand) string {
	if 2*c.women < c.all+1 {
		return "she/her"
	}
	deck := []string{"she/her", "she/her", "she/her", "she/her", "he/him", "he/him", "he/him", "he/him", "they/them", "they/them"}
	r.Shuffle(len(deck), func(i, j int) { deck[i], deck[j] = deck[j], deck[i] })
	pick := deck[0]
	if n := len(c.room); n == 1 && c.room[pick] >= 2 {
		i := slices.IndexFunc(deck, func(d string) bool { return d != pick })
		pick = deck[i]
	}
	return pick
}

// makeName gives somebody a name from the tables. The same seed in the same company gives the same name.
func makeName(seed uint64, jobID, pronouns string, c *company) Name {
	r := rand.New(rand.NewPCG(seed, 0x51))
	if pronouns == "" {
		pronouns = c.dealPronouns(r)
	}
	pool, ok := firstNames[pronouns]
	if !ok {
		pool = firstNames["they/them"]
	}
	j := byID[jobID]
	if j == nil {
		j = byID[general]
	}
	first := pickFree(r, pool, c.present, c.left)
	surname := pickFree(r, j.surnames)
	for range 40 {
		if whole := plain(first + " " + surname); !c.present[whole] && !c.left[whole] {
			break
		}
		// Of the first names, those of people who are here stay taken for as long as another is free.
		if c.present[plain(first)] {
			first = pool[r.IntN(len(pool))]
		}
		surname = j.surnames[r.IntN(len(j.surnames))]
	}
	return Name{Display: first + " " + surname, Title: pickFree(r, j.titles, c.titles), Pronouns: pronouns}
}

// pickFree picks one that is in none of the sets. When there is none, the last set counts no longer, and so on.
func pickFree(r *rand.Rand, from []string, taken ...map[string]bool) string {
	start := r.IntN(len(from))
	for ; len(taken) > 0; taken = taken[:len(taken)-1] {
		for i := range from {
			s := from[(start+i)%len(from)]
			if !slices.ContainsFunc(taken, func(t map[string]bool) bool { return t[plain(s)] || t[sameSound+soundOf(s)] }) {
				return s
			}
		}
	}
	return from[start]
}

// cleanName makes a name fit for a badge, and refuses what is none.
func cleanName(s string, limit int) (string, error) {
	s = strings.Trim(oneLine(s), `"'*_`+"` ")
	letters := 0
	for _, r := range s {
		switch {
		case unicode.Is(unicode.Ideographic, r):
			letters += 2 // One is a whole word.
		case unicode.IsLetter(r):
			letters++
		case unicode.IsMark(r) && r >= 0x900:
			letters++ // In many scripts of Asia it is a vowel, and a letter with one is a syllable.
		case unicode.IsMark(r), unicode.IsDigit(r), r == '\u200c', r == '\u200d', strings.ContainsRune(" -'.,&’ʻʼ·・:;!()/", r):
		default:
			return "", refuse("bad_name", "A name has letters, not %q.", r)
		}
	}
	if n := len([]rune(s)); letters < 2 || n > limit {
		return "", refuse("bad_name", "That needs at least two letters and at most %d characters.", limit)
	}
	return s, nil
}

// oneLine drops control characters and line breaks, so that no text can pretend to be more than one line.
func oneLine(s string) string {
	s = strings.Map(func(r rune) rune {
		switch {
		case r == '\n' || r == '\r' || r == '\t' || r == '\u2028' || r == '\u2029':
			return ' '
		case unicode.IsControl(r) || unicode.Is(unicode.Cf, r) && r != '\u200c' && r != '\u200d' || r == unicode.ReplacementChar:
			return -1
		}
		return r
	}, s)
	return strings.Join(strings.Fields(s), " ")
}

// cut shortens a text to limit characters.
func cut(s string, limit int) string {
	r := []rune(s)
	if len(r) <= limit {
		return s
	}
	return strings.TrimSpace(string(r[:limit-1])) + "…"
}
