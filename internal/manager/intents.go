package manager

import (
	"encoding/json"
	"errors"
	"math"
	"slices"
	"strconv"
	"strings"
	"time"
	"unicode"
)

// This is the built-in manager: it understands plain requests about rooms, names and directions without a model.
// Each reader takes the words that it knows. When words are left over, the match is not certain, and with an agent
// hired the request goes there instead. Without one, a likely match is good enough, because undo takes it back. Words that
// are left over and name something else, such as a button or a database, are never taken for this room.

// phrase is what somebody said, as single words, together with how speech recognition wrote them.
type phrase struct {
	low, as []string
}

func (w phrase) len() int          { return len(w.low) }
func (w phrase) from(i int) phrase { return phrase{w.low[i:], w.as[i:]} }
func (w phrase) upTo(i int) phrase { return phrase{w.low[:i], w.as[:i]} }
func (w phrase) String() string    { return strings.Join(w.low, " ") }
func (w phrase) written() string   { return strings.Join(w.as, " ") }
func (w phrase) at(i int) string   { return pickAt(w.low, i) }
func (w phrase) end() string       { return pickAt(w.low, len(w.low)-1) }

// drop gives the words without those from i to j.
func (w phrase) drop(i, j int) phrase {
	return phrase{slices.Concat(w.low[:i], w.low[j:]), slices.Concat(w.as[:i], w.as[j:])}
}

func pickAt(s []string, i int) string {
	if i < 0 || i >= len(s) {
		return ""
	}
	return s[i]
}

// slips are what speech recognition makes of the words that matter here.
var slips = map[string]string{
	"undue": "undo", "undoo": "undo", "whom": "who", "whose": "who is", "who's": "who is", "what's": "what is", "where's": "where is", "how's": "how is",
	"it's": "it is", "that's": "that is", "i'd": "i would", "i'm": "i am", "let's": "let us", "there's": "there is", "she's": "she is", "he's": "he is",
	"isn't": "is not", "they're": "they are", "colour": "color", "colours": "color", "colors": "color", "cosy": "cozy", "cosier": "cozier", "gray": "grey", "lear": "clear",
	"blew": "blue", "websight": "website", "worm": "warm", "wormer": "warmer", "fogger": "foggier", "wanna": "want to", "gimme": "give me", "dont": "don't", "anyone": "anybody", "someone": "somebody", "everyone": "everybody",
}

func readWords(s string) phrase {
	var w phrase
	for _, f := range strings.Fields(strings.NewReplacer("’", "'", "/", " ", "—", " ", "_", " ").Replace(s)) {
		f = strings.TrimFunc(f, func(r rune) bool { return !isWord(r) })
		if f == "" || !strings.ContainsFunc(f, func(r rune) bool { return unicode.IsLetter(r) || unicode.IsDigit(r) }) {
			continue
		}
		low := strings.ToLower(f)
		if s, ok := slips[low]; ok {
			for _, part := range strings.Fields(s) {
				w.low, w.as = append(w.low, part), append(w.as, part)
			}
			continue
		}
		w.low, w.as = append(w.low, low), append(w.as, f)
	}
	return w
}

// polite is what surrounds a request without meaning anything.
var polite = []string{
	"please", "hey", "hi", "hello", "ok", "okay", "um", "uh", "er", "erm", "hmm", "well", "so", "now", "just", "and", "then", "right", "alright", "maybe", "perhaps",
	"can you", "could you", "would you", "will you", "can we", "could we", "i want you to", "i would like you to", "i need you to", "you can", "you should", "go ahead", "be so kind",
	"let us", "for me", "thanks", "thank you", "manager", "dear", "actually",
}

// bareWords takes politeness and the manager's own name off both ends.
func (m *Manager) bareWords(w phrase) phrase {
	known := append([]string{strings.ToLower(firstOf(m.ownName())), strings.ToLower(m.ownName())}, polite...)
	for again := true; again && w.len() > 0; {
		again = false
		for _, p := range known {
			n := len(strings.Fields(p))
			if n >= w.len() {
				continue // What is left would be nothing, and then it was the request itself.
			}
			if strings.Join(w.low[:n], " ") == p {
				w, again = w.from(n), true
			}
			if n < w.len() && strings.Join(w.low[w.len()-n:], " ") == p && p != "right" && p != "so" && p != "well" {
				// "Take me to now" is how speech recognition writes Nao.
				if last := w.at(w.len() - n - 1); last != "to" && last != "is" && last != "call" {
					w, again = w.upTo(w.len()-n), true
				}
			}
		}
	}
	return w
}

// after gives what follows the first of the openings that the words begin with.
func (w phrase) after(openings ...string) (phrase, bool) {
	best, found := 0, false
	for _, o := range openings {
		f := strings.Fields(o)
		if len(f) >= w.len() || len(f) <= best {
			continue
		}
		if slices.EqualFunc(f, w.low[:len(f)], sounds) {
			best, found = len(f), true
		}
	}
	return w.from(best), found
}

// sounds says whether speech recognition could have written b for a.
func sounds(a, b string) bool { return a == b || len(a) >= 5 && len(b) >= 5 && near(a, b) }

func (w phrase) is(lines ...string) bool {
	return slices.ContainsFunc(lines, func(l string) bool { return slices.EqualFunc(strings.Fields(l), w.low, sounds) })
}

func (w phrase) has(any ...string) bool {
	return slices.ContainsFunc(w.low, func(s string) bool { return slices.Contains(any, s) })
}

// only says whether every word is one of these.
func (w phrase) only(fill string) bool {
	known := strings.Fields(fill)
	return !slices.ContainsFunc(w.low, func(s string) bool { return !slices.Contains(known, s) })
}

// without gives the words that are none of these.
func (w phrase) without(fill string) phrase {
	known := strings.Fields(fill)
	var out phrase
	for i, s := range w.low {
		if !slices.Contains(known, s) {
			out.low, out.as = append(out.low, s), append(out.as, w.as[i])
		}
	}
	return out
}

// asking are words that begin a question. Nobody changes a room by asking about it.
var asking = strings.Fields("what why how who where when which whether is are am was were do does did has have can could should would will may if")

// orders are the verbs that begin a request to the manager.
var orders = strings.Fields("make take put add turn show tell ask set change rename call name paint dim give bring remove get go open close clear undo lead switch")

// split gives the requests in "call her Ada and make it warmer".
func (w phrase) split() []phrase {
	var out []phrase
	start := 0
	for i := 1; i+1 < w.len(); i++ {
		if w.low[i] != "and" && w.low[i] != "then" {
			continue
		}
		n := i + 1
		for n+1 < w.len() && slices.Contains([]string{"then", "please", "also"}, w.low[n]) {
			n++
		}
		if slices.Contains(orders, w.low[n]) {
			out = append(out, phrase{w.low[start:i], w.as[start:i]})
			start, i = n, n
		}
	}
	return append(out, w.from(start))
}

// understand does what the person asked for, when it is one of the plain requests. loose takes a likely match too.
// m.mu is held.
func (m *Manager) understand(heard string, loose bool) (reply string, ok bool) {
	if !loose && !strings.HasPrefix(strings.ToLower(m.cfg.cfg.Manager.Language), "en") {
		return "", false // The hired agent speaks the person's language, and this does not.
	}
	all := readWords(heard)
	w := m.bareWords(all)
	if w.len() == 0 {
		return "", false
	}
	if first := strings.ToLower(firstOf(m.ownName())); loose && w.has(first) && w.len() == 1 && all.len() > 1 {
		w = all.without(first)
	}
	if p := m.talk.pending; p != nil {
		m.talk.pending = nil
		if m.now().Before(p.until) && w.len() <= 6 {
			if reply, ok := p.again(w); ok {
				return reply, true
			}
		}
	}
	if reply, ok := m.hearSlip(all, loose); ok {
		return reply, true
	}
	parts := w.split()
	if reply, ok := m.read(w, loose, len(parts) > 1); ok || !loose || len(parts) == 1 {
		return reply, ok // A hired agent does several things at once better.
	}
	var lines []string
	lost := false
	for _, p := range parts[:min(len(parts), 4)] {
		if reply, ok := m.read(m.bareWords(p), loose, false); ok {
			lines = append(lines, reply)
		} else {
			lost = true
		}
	}
	if len(lines) == 0 {
		return "", false
	}
	if lost {
		lines = append(lines, "The rest I did not get.")
	}
	return strings.Join(lines, " "), true
}

// read takes one request. several says that there is more than one in it, which only the reader of looks may do in one go.
func (m *Manager) read(w phrase, loose, several bool) (string, bool) {
	w = w.enough()
	if several {
		if w.has("not", "don't", "never", "without", "instead", "unless") {
			return "", false
		}
		return m.hearLook(w, false)
	}
	if w.has("not", "don't", "never", "stop", "without", "instead", "unless") {
		if loose && w.has("not", "don't", "never") {
			return m.talk.phrase("left"), true
		}
		return "", false
	}
	readers := []func(phrase, bool) (string, bool){
		m.hearSmallTalk, m.hearUndo, m.hearWaiting, m.hearStatus, m.hearWay, m.hearWho, m.hearPronouns, m.hearRename, m.hearMotto, m.hearProp, m.hearLook,
	}
	for _, read := range readers {
		if reply, ok := read(w, loose); ok {
			return reply, true
		}
	}
	return "", false
}

// enough writes "not bright enough" as "too dark", which is the same.
func (w phrase) enough() phrase {
	i := slices.Index(w.low, "enough")
	if i < 2 || w.at(i-2) != "not" {
		return w
	}
	for bad, cure := range tooMuch {
		if dials[cure].key == dialOf(w.at(i-1)) && dials[cure].step*signOf(w.at(i-1)) > 0 {
			return phrase{slices.Concat(w.low[:i-2], []string{"too", bad}, w.low[i+1:]), slices.Concat(w.as[:i-2], []string{"too", bad}, w.as[i+1:])}
		}
	}
	return w
}

// answer turns a refusal into a line, and keeps the request when only the room or the person is missing.
func (m *Manager) answer(err error, again func(answer phrase) (string, bool)) (string, bool) {
	r := (*Refusal)(nil)
	if !errors.As(err, &r) {
		return "", false
	}
	switch r.Code {
	case "which_room", "which", "who":
		if again != nil {
			m.ask(func(w phrase) (string, bool) {
				if rest, ok := w.after("the one in", "i mean", "in", "for", "it is"); ok {
					w = rest
				}
				for _, a := range []phrase{w, w.without("the one room")} {
					if a.len() > 0 {
						if reply, ok := again(a); ok {
							return reply, true
						}
					}
				}
				return "", false
			})
		}
	}
	return r.Message, true
}

// ask keeps a question open for the next thing that the person says. m.mu is held.
func (m *Manager) ask(again func(answer phrase) (string, bool)) {
	m.talk.pending = &pending{until: m.now().Add(40 * time.Second), again: again}
}

// confirm asks a question that takes a yes, and does do then.
func (m *Manager) confirm(question string, do func() (string, bool)) (string, bool) {
	m.ask(func(w phrase) (string, bool) {
		switch {
		case w.is("yes", "yeah", "yep", "yes please", "yes i did", "yes do it", "do it", "sure", "correct", "right", "exactly", "that is right", "of course", "please do", "undo", "undo that"):
			return do()
		case w.is("no", "nope", "never mind", "no thanks", "forget it", "leave it"):
			return m.talk.phrase("left"), true
		}
		return "", false
	})
	return question, true
}

// choose asks whether a room or somebody elsewhere is meant, when both have the name that was said.
func (m *Manager) choose(e *either, person func(*someone) (string, bool), room func(*keepRoom) (string, bool)) (string, bool) {
	m.ask(func(w phrase) (string, bool) {
		if w.has("room", "place", "sign") {
			return room(e.room)
		}
		if who := w.without("the one i mean person agent him her them").String(); who == "" || e.who.fit(who) >= fitsSurname && match(who, e.room.Name) == 0 {
			return person(&e.who)
		}
		return "", false
	})
	return e.Message, true
}

// hearSlip finds an order in what speech recognition is known to make of one. It is only a guess, so it asks.
func (m *Manager) hearSlip(w phrase, loose bool) (string, bool) {
	if w.is("and do that", "and do it", "and do this", "do that", "on do that") {
		// "Do that" may also be the answer to a question of the manager.
		if m.talk.asked || m.last == (change{}) || !loose && (w.at(0) != "and" || m.now().Sub(m.last.at) > 2*time.Minute) {
			return "", false
		}
		return m.confirm("Did you say undo?", func() (string, bool) { return m.hearUndo(readWords("undo that"), true) })
	}
	var meant phrase
	if rest, ok := w.after("i named"); ok && slices.Contains(rest.low, "to") {
		meant = phrase{append([]string{"rename"}, rest.low...), append([]string{"rename"}, rest.as...)}
	} else if w.at(0) == "all" && slices.Contains([]string{"the", "this", "her", "him", "them"}, w.at(1)) {
		meant = phrase{append([]string{"call"}, w.low[1:]...), append([]string{"call"}, w.as[1:]...)}
	} else {
		return "", false
	}
	r, ok := m.readRename(m.bareWords(meant), false)
	if !ok || r.name == "" || r.either != nil {
		return "", false
	}
	who := "this room"
	if r.person != nil {
		who = r.person.Name.Display
	} else if r.room != nil {
		who = m.callName(r.room)
	}
	return m.confirm("Did you say: call "+who+" "+r.name+"?", func() (string, bool) { return m.doRename(r) })
}

// hearUndo takes back a look or a name.
func (m *Manager) hearUndo(w phrase, _ bool) (string, bool) {
	if slices.Contains(asking, w.at(0)) || w.has("me") {
		return "", false
	}
	back := slices.Index(w.low, "back")
	old := w.has("old", "previous", "former", "earlier", "last", "original") && w.has("name") && (w.has("call") && w.has("by") || back > 0)
	undo := w.has("undo", "revert") || old
	if !undo && back > 0 {
		// "Go back" is about walking. "Put it back" is not.
		between := w.from(1).upTo(back - 1)
		switch w.at(0) {
		case "take", "put", "change", "bring", "set":
			undo = true
		case "go", "turn", "switch":
			undo = between.len() > 0 && between.only("it that this the last change thing")
		case "give":
			undo = w.has("name")
		}
	}
	if !undo && w.has("make", "put", "change", "turn", "leave") && indexOf(w, "way it was", "how it was", "like it was") > 0 {
		undo = true
	}
	if !undo || w.has("normal", "default") || w.has("original") && !old {
		return "", false
	}
	rest := w.without("undo revert back take put change turn bring go set switch make call give by it that this the last old previous former earlier original thing step one again a how way was before to like as you did please in of for room here once more name names look")
	if w.has("here", "room", "this") && rest.len() == 0 && !w.has("name") && (w.has("here", "room") || w.is("undo this")) && w.has("here", "room") {
		return m.undoRoom("")
	}
	if isPronoun(rest.String()) {
		return m.undoPerson("this person")
	}
	if rest.len() > 0 {
		who, r, err := m.seek(rest.String(), false)
		if who != nil && (w.has("name") || r == nil) {
			return m.undoPerson(who.Window)
		}
		if err != nil {
			return "", false
		}
		return m.undoRoom(r.ID)
	}
	if m.last.window != "" {
		return m.undoPerson(m.last.window)
	}
	if r := m.lastRoom(); r != nil {
		return m.undoRoom(r.ID)
	}
	return m.undoRoom("")
}

func (m *Manager) undoRoom(target string) (string, bool) {
	undo := func(target string) (string, error) {
		r, err := m.findRoom(target)
		if err != nil {
			return "", err
		}
		if _, err := m.undoLook(r, byPerson); err != nil {
			return "", err
		}
		return m.talk.phrase("undo", m.callName(r)), nil
	}
	return m.orAsk(undo, target, true)
}

func (m *Manager) undoPerson(target string) (string, bool) {
	return m.orAsk(func(target string) (string, error) {
		s, err := m.findPerson(target)
		if err != nil {
			return "", err
		}
		n, err := m.undoName(s.Window, byPerson)
		if err != nil {
			return "", err
		}
		return m.talk.phrase("undo-name", n.Display), nil
	}, target, true)
}

const fillWaiting = "who what anybody somebody anything something need needs needing wait waits waiting is are there does do me my for us attention help on right now at the moment else any one people still stuck blocked a hand open questions question have has to be with i of all of"

func (m *Manager) hearWaiting(w phrase, _ bool) (string, bool) {
	asks := w.has("who", "what", "anybody", "somebody", "anything", "something", "any")
	if !asks || !w.has("need", "needs", "waiting", "waits", "wait", "needing", "stuck", "blocked", "question", "questions") && !w.is("anything for me", "is there anything for me", "anybody for me") {
		return "", false
	}
	if !w.only(fillWaiting) {
		return "", false
	}
	return m.whoWaits(), true
}

func (m *Manager) whoWaits() string {
	why := map[string]string{"approval": "wants a permission", "plan": "has a plan to show you", "auth": "needs you to sign in", "error": "ran into an error"}
	var all []someone
	for _, s := range m.everybody() {
		if s.waits() != "" {
			all = append(all, s)
		}
	}
	reason := func(s someone) string {
		if r, ok := why[s.waits()]; ok {
			return r
		}
		return "has a question"
	}
	switch len(all) {
	case 0:
		return m.talk.phrase("needs-none")
	case 1:
		return m.talk.phrase("needs-one", all[0].Name.Display, m.callName(all[0].Room), reason(all[0]))
	}
	var parts []string
	for i, s := range all {
		if i == 3 {
			parts = append(parts, "and "+strconv.Itoa(len(all)-3)+" more")
			break
		}
		parts = append(parts, s.Name.Display+" in "+m.callName(s.Room)+" "+reason(s))
	}
	return m.talk.phrase("needs-many", number(len(all)), strings.Join(parts, "; ")+".")
}

func number(n int) string {
	names := []string{"none", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"}
	if n < len(names) {
		return names[n]
	}
	return strconv.Itoa(n)
}

// hearStatus answers how things are, who does what, and where the person is.
func (m *Manager) hearStatus(w phrase, _ bool) (string, bool) {
	if w.is("where am i", "which room is this", "what room is this", "what is this room", "which room am i in", "what room am i in") {
		r, err := m.findRoom("")
		if err != nil {
			return m.answer(err, nil)
		}
		line := capital(m.callName(r))
		if real := cut(oneLine(r.Name), 60); plain(real) != plain(line) {
			line += ", which is " + real + " in TUIOS"
		}
		n := 0
		for _, s := range m.everybody() {
			n += boolInt(s.Room == r)
		}
		return line + ". " + capital(count(n)) + " here.", true
	}
	all := m.everybody()
	if w.is("status", "report", "what is going on", "what is happening", "how is it going", "how are things", "how are we doing", "how is everybody", "how is everybody doing", "what is everybody doing",
		"how many people are here", "how many people are there", "how many are here", "status report", "give me a status", "give me a report", "how does it look") {
		if len(all) == 0 {
			return m.talk.phrase("nobody"), true
		}
		working, waiting := 0, 0
		for _, s := range all {
			working += boolInt(s.Agent.State == "working")
			waiting += boolInt(s.waits() != "")
		}
		last := "Nobody needs you."
		if waiting > 0 {
			last = capital(number(waiting)) + " " + map[bool]string{true: "waits", false: "wait"}[waiting == 1] + " for you."
		}
		return m.talk.phrase("status", count(len(all)), number(working), last), true
	}
	rest, ok := w.after("who is", "who are", "is anybody", "anybody")
	if !ok {
		return "", false
	}
	states := map[string][]string{"working": {"working"}, "busy": {"working"}, "idle": {"idle", "done"}, "free": {"idle", "done"}, "asleep": {"idle", "done"}, "sleeping": {"idle", "done"},
		"done": {"done"}, "finished": {"done"}, "broken": {"errored"}}
	want, ok := states[rest.at(0)]
	if !ok || !rest.from(1).only("here right now at the moment in this room today") {
		return "", false
	}
	var names []string
	for _, s := range all {
		if slices.Contains(want, s.Agent.State) && (!rest.has("here", "room") || s.Room.ID == m.here.Session) {
			names = append(names, s.Name.Display)
		}
	}
	switch n := len(names); {
	case n == 0:
		return m.talk.phrase("nobody"), true
	case n > 4:
		return strings.Join(names[:3], ", ") + ", and " + number(n-3) + " more.", true
	case n > 1:
		return strings.Join(names[:n-1], ", ") + " and " + names[n-1] + ".", true
	}
	return names[0] + ".", true
}

// count says how many people.
func count(n int) string {
	if n == 1 {
		return "one person"
	}
	if n == 0 {
		return "nobody"
	}
	return number(n) + " people"
}

func (m *Manager) hearWay(w phrase, loose bool) (string, bool) {
	rest, ok := w.after("show me the way to", "show me the way", "show me to", "show me where", "show me", "show the way to", "tell me the way to", "tell me where", "take me to", "take me over to", "take me back to", "take me", "bring me to", "bring me", "lead me to",
		"lead the way to", "lead me", "guide me to", "walk me to", "where is", "where can i find", "where do i find", "where does", "where are", "how do i get to", "how do i find", "how can i find",
		"i want to go to", "i would like to go to", "i want to see", "i want to talk to", "i need to see", "go to", "go back to", "back to", "find me", "find", "i am looking for", "which way to", "which way is")
	if !ok || rest.is("normal", "how it was", "the way it was", "default", "the default", "the original") {
		return "", false
	}
	if n := rest.len(); n > 1 && (rest.at(n-1) == "is" || rest.at(n-1) == "sits" || rest.at(n-1) == "sit" || rest.at(n-1) == "works") {
		rest = rest.upTo(n - 1)
	}
	if rest.only("who whoever what the one person somebody that need needs is are waiting waits wait for me my help attention") && rest.has("need", "needs", "waiting", "waits", "help") {
		for _, s := range m.everybody() {
			if s.waits() != "" {
				return m.lead(m.wayToPerson(&s))
			}
		}
		return m.talk.phrase("needs-none"), true
	}
	reply, err := m.leadTo(rest)
	if err == nil {
		return reply, true
	}
	if e := (*either)(nil); errors.As(err, &e) {
		return m.choose(e, func(s *someone) (string, bool) { return m.lead(m.wayToPerson(s)) }, func(r *keepRoom) (string, bool) { return m.lead(m.wayToRoom(r)) })
	}
	if r := (*Refusal)(nil); errors.As(err, &r) && r.Code == "no_such_place" && !loose {
		return "", false
	}
	return m.answer(err, func(a phrase) (string, bool) {
		reply, err := m.leadTo(a)
		return reply, err == nil
	})
}

func (m *Manager) leadTo(target phrase) (string, error) {
	to, err := m.wayTo(target.String())
	if err != nil {
		return "", err
	}
	reply, _ := m.lead(to)
	return reply, nil
}

func (m *Manager) lead(to way) (string, bool) {
	m.emit(to.message)
	return m.talk.phrase("way", to.name), true
}

func (m *Manager) hearWho(w phrase, _ bool) (string, bool) {
	if w.is("who are you", "what is your name", "who is the manager", "what are you called") {
		return m.talk.phrase("self", m.ownName()), true
	}
	var target phrase
	switch rest, ok := w.after("who is", "what is", "tell me about", "who am"); {
	case w.is("who am i looking at"):
		target = readWords("this person")
	case !ok:
		return "", false
	case rest.is("this", "that", "she", "he", "they", "it", "this person", "that person", "her name", "his name", "their name", "the name of this person"):
		if w.at(0) == "what" && rest.is("this", "that", "it") {
			return "", false
		}
		target = readWords("this person")
	default:
		if n := rest.len(); n > 1 && (rest.at(n-1) == "doing" || rest.at(n-1) == "on" && rest.at(n-2) == "working") {
			if rest = rest.upTo(n - 1); rest.at(n-2) == "working" {
				rest = rest.upTo(n - 2)
			}
		} else if w.at(0) == "what" {
			return "", false
		}
		target = rest
	}
	s, err := m.findPerson(target.String())
	if err != nil {
		if r := (*Refusal)(nil); errors.As(err, &r) && r.Code == "who" {
			return m.answer(err, func(a phrase) (string, bool) {
				s, err := m.findPerson(a.String())
				if err != nil {
					return "", false
				}
				return m.describe(s), true
			})
		}
		return "", false
	}
	return m.describe(s), true
}

func (m *Manager) describe(s *someone) string {
	line := s.Name.Display + ", " + s.Name.Title + ", in " + m.callName(s.Room) + "."
	who := subjectOf(s.Name)
	is := verbFor(s.Name.Pronouns, "is", "are")
	var says []string
	if real := s.real(); plain(real) != plain(s.Name.Display) {
		says = append(says, is+" "+cut(real, 40)+" in TUIOS")
	}
	switch s.Agent.State {
	case "working":
		says = append(says, is+" working")
	case "needs_input":
		says = append(says, verbFor(s.Name.Pronouns, "waits", "wait")+" for you")
	case "idle":
		says = append(says, is+" free")
	case "done":
		says = append(says, is+" done")
	case "errored":
		says = append(says, verbFor(s.Name.Pronouns, "has", "have")+" an error")
	case "limit_reached":
		says = append(says, is+" over the limit")
	}
	if len(says) == 0 {
		return line
	}
	return line + " " + who + " " + strings.Join(says, " and ") + "."
}

// subjectOf begins a sentence about somebody. Pronouns that an English voice may stumble over, and any, give the first name.
func subjectOf(n Name) string {
	first, _, _ := strings.Cut(n.Pronouns, "/")
	if first == "she" || first == "he" || first == "they" {
		return capital(first)
	}
	return firstOf(n.Display)
}

func verbFor(pronouns, one, many string) string {
	if strings.HasPrefix(pronouns, "they") {
		return many
	}
	return one
}

// roomWords begins a request about a room, not a person.
func roomWords(w phrase) (rest phrase, ok bool) {
	for _, o := range []string{"this room", "the room", "this place", "my room", "it", "here"} {
		f := strings.Fields(o)
		if len(f) <= w.len() && slices.Equal(f, w.low[:len(f)]) {
			return w.from(len(f)), true
		}
	}
	return w, false
}

// renaming is a request to call somebody or a room something.
type renaming struct {
	person *someone
	room   *keepRoom // nil with no person is the room that they are in
	either *either
	name   string // "" when they did not say it
}

// notNames begin what follows "call her" when it is no name: call her back, call it a day, call the tester about that.
var notNames = strings.Fields("back later again over off up out down now then soon tomorrow today tonight about and or done quits even a an by for by if when because before after instead " +
	"something anything whatever differently better properly in at of from with like what how that which who as to is are was were has have needs need do does did not please me my your team endpoint function api immediately quickly first next names maybe")

// hearRename gives somebody or a room another name.
func (m *Manager) hearRename(w phrase, loose bool) (string, bool) {
	r, ok := m.readRename(w, loose)
	if !ok {
		return "", false
	}
	if r.either != nil {
		e := *r.either
		return m.choose(&e, func(s *someone) (string, bool) { return m.nameOrAsk(renaming{person: s, name: r.name}, loose) },
			func(room *keepRoom) (string, bool) { return m.nameOrAsk(renaming{room: room, name: r.name}, loose) })
	}
	return m.nameOrAsk(r, loose)
}

func (m *Manager) nameOrAsk(r renaming, loose bool) (string, bool) {
	if r.name != "" {
		return m.doRename(r)
	}
	if !loose {
		return "", false // The hired agent may think of a name.
	}
	question := "What should it be called?"
	if r.person != nil {
		question = "What should " + firstOf(r.person.Name.Display) + " be called?"
	}
	m.ask(func(w phrase) (string, bool) {
		if w.is("nothing", "never mind", "forget it", "no", "leave it", "cancel") {
			return m.talk.phrase("left"), true
		}
		if rest, ok := w.after("call it", "call her", "call him", "call them", "name it", "it is", "the name is", "how about", "what about"); ok {
			w = rest
		}
		if slices.Contains(orders, w.at(0)) || slices.Contains(asking, w.at(0)) || w.len() > 5 || r.person != nil && w.len() > 4 {
			return "", false
		}
		r.name = spokenName(w)
		return m.doRename(r)
	})
	return question, true
}

// readRename finds out who or what gets which name. loose takes a request without a name too, and asks for it.
func (m *Manager) readRename(w phrase, loose bool) (r renaming, ok bool) {
	var rest phrase
	bare := false // "call" can mean something else.
	if of, ok := w.after("call"); ok {
		rest, bare = of, true
	} else if of, ok := w.after("rename", "name", "change the name of", "set the name of"); ok {
		rest = of
	} else if of, ok := w.after("change her name", "change his name", "change their name"); ok {
		rest = phrase{append([]string{"them"}, of.low...), append([]string{"them"}, of.as...)}
	} else if w.is("change her name", "change his name", "change their name") {
		rest = readWords("them")
	} else if i := indexOf(w, "should be called", "shall be called", "is now called", "is called now"); i > 0 {
		rest = w.drop(i, i+3)
	} else {
		return r, false
	}
	// The name after the first "to" is a name whatever it is. Without one it has to look like it.
	said := func(target phrase, name phrase, room bool) (string, bool) {
		clear := !bare
		if n := name.at(0); name.len() > 1 && (n == "to" || n == "as" || n == "into") {
			name, clear = name.from(1), true
		}
		if name.len() == 0 {
			return "", !bare && loose
		}
		if vague(name) || slices.Contains(notNames, name.at(0)) && !(clear && room) {
			return "", false
		}
		if !room && name.len() > 4 || room && name.len() > 8 {
			return "", false
		}
		written := spokenName(name)
		if clear {
			return written, true
		}
		if room {
			// "Call this room mission control", but not "call the website team".
			_, here := roomWords(target)
			return written, here && target.String() != "it" || name.at(0) == "the" || looksWritten(w, name)
		}
		return written, name.len() <= 3 && name.at(0) != "the" && (looksWritten(w, name) || isFirstName(name.as[0]))
	}
	if after, ok := roomWords(rest); ok {
		if _, ok := roomOnly(rest.String()); !ok || after.len() == 0 {
			name, ok := said(rest.upTo(rest.len()-after.len()), after, true)
			return renaming{name: name}, ok
		}
	}
	// Somebody that they look at.
	for n := min(2, rest.len()); n > 0; n-- {
		if target := rest.upTo(n).String(); isPronoun(target) {
			who, err := m.findPerson(target)
			name, ok := said(rest.upTo(n), rest.from(n), false)
			if !ok {
				return r, false
			}
			if err != nil {
				who = &someone{} // Nobody is looked at, and doRename asks.
			}
			return renaming{person: who, name: name}, true
		}
	}
	// Somebody or a room by name: the longest beginning that names one.
	last := rest.len()
	if bare {
		if _, _, err := m.seek(rest.String(), false); err == nil {
			return r, false // "Call Petra Falsepass" is about talking to her.
		}
		last--
	}
	if i := slices.Index(rest.low, "to"); i > 0 {
		last = i
	}
	for n := min(last, 5); n > 0; n-- {
		who, room, err := m.seek(rest.upTo(n).String(), true)
		e := (*either)(nil)
		if err != nil && !errors.As(err, &e) {
			continue
		}
		name, ok := said(rest.upTo(n), rest.from(n), who == nil && e == nil)
		if !ok {
			return r, false
		}
		return renaming{person: who, room: room, either: e, name: name}, true
	}
	return r, false
}

// looksWritten says that a name was written with capitals in a text that has small letters too. Speech recognition does
// that for names, and for nothing else in the middle of a sentence.
func looksWritten(w, name phrase) bool {
	small := false
	for i, s := range w.as {
		small = small || i > 0 && s == strings.ToLower(s)
	}
	letters := []rune(name.as[0])
	return unicode.IsUpper(letters[0]) && (small || w.len() == name.len()+2) || !unicode.IsUpper(letters[0]) && !unicode.IsLower(letters[0])
}

// isFirstName says whether this is a first name from the tables, or sounds like one.
func isFirstName(word string) bool {
	for _, pool := range firstNames {
		for _, n := range pool {
			if joined(n) == joined(word) {
				return true
			}
		}
	}
	return false
}

// vague says that this describes a name and is none, such as "something funny" or "after my cat".
func vague(w phrase) bool {
	return w.len() == 0 || slices.Contains(strings.Fields("something anything whatever after differently better properly in at of from with like what how"), w.at(0))
}

func indexOf(w phrase, lines ...string) int {
	for i := range w.low {
		for _, l := range lines {
			if f := strings.Fields(l); i+len(f) <= w.len() && slices.Equal(f, w.low[i:i+len(f)]) {
				return i
			}
		}
	}
	return -1
}

// spokenName writes a name the way a sign has it.
func spokenName(w phrase) string {
	joined := w.written()
	shouted := joined == strings.ToUpper(joined) && joined != strings.ToLower(joined) && w.len() > 1
	small := strings.Fields("of the and in for to a an at on")
	out := make([]string, w.len())
	for i := range w.low {
		out[i] = w.as[i]
		if shouted {
			out[i] = w.low[i]
		}
		if i == 0 || !slices.Contains(small, w.low[i]) {
			out[i] = capital(out[i])
		} else {
			out[i] = w.low[i]
		}
	}
	return strings.Join(out, " ")
}

func (m *Manager) doRename(r renaming) (string, bool) {
	if r.person != nil {
		target := r.person.Window
		if target == "" {
			target = "this person"
		}
		return m.renamePerson(target, r.name)
	}
	target := ""
	if r.room != nil {
		target = r.room.ID
	}
	return m.renameRoom(target, r.name)
}

func (m *Manager) renameRoom(target, name string) (string, bool) {
	name, err := cleanName(name, maxRoomName)
	if err != nil {
		return "", false
	}
	apply := func(target string) (string, error) {
		r, err := m.findRoom(target)
		if err != nil {
			return "", err
		}
		raw, _ := json.Marshal(map[string]string{"name": name})
		if _, err := m.changeLook(r, raw, byVoice); err != nil {
			return "", err
		}
		return m.talk.phrase("room-name", name), nil
	}
	return m.orAsk(apply, target, true)
}

// orAsk does something for a room or a person, or asks which one.
func (m *Manager) orAsk(apply func(target string) (string, error), target string, loose bool) (string, bool) {
	reply, err := apply(target)
	if err == nil {
		return reply, true
	}
	if r := (*Refusal)(nil); !loose && errors.As(err, &r) && (r.Code == "no_such_person" || r.Code == "no_such_room") {
		return "", false // The hired agent may know who is meant.
	}
	return m.answer(err, func(a phrase) (string, bool) {
		reply, err := apply(a.String())
		return reply, err == nil
	})
}

func (m *Manager) renamePerson(target, name string) (string, bool) {
	name, err := cleanName(name, maxName)
	if err != nil {
		return "", false
	}
	return m.orAsk(func(target string) (string, error) {
		s, err := m.findPerson(target)
		if err != nil {
			return "", err
		}
		// The person chose it, so nobody else may change it.
		n := s.Name
		n.Display, n.Locked = name, true
		if err := m.rename(s.Window, n, newObject(), byPerson); err != nil {
			return "", err
		}
		return m.talk.phrase("person-name", name), nil
	}, target, true)
}

// pairs are pronouns as they are said, without the stroke between them.
var pairs = []struct{ said, means string }{
	{"she her", "she/her"}, {"he him", "he/him"}, {"they them", "they/them"}, {"she they", "she/they"}, {"he they", "he/they"}, {"they she", "they/she"}, {"they he", "they/he"},
	{"xe xem", "xe/xem"}, {"ze zir", "ze/zir"}, {"ze hir", "ze/hir"}, {"zee zeer", "ze/zir"}, {"ey em", "ey/em"}, {"fae faer", "fae/faer"}, {"ve ver", "ve/ver"}, {"any pronouns", "any"}, {"any pronoun", "any"},
}

// takePronouns takes the pronouns that somebody should have out of the words.
func (w phrase) takePronouns() (want string, rest phrase) {
	for _, p := range pairs {
		f := strings.Fields(p.said)
		// The last ones count: "she uses she they".
		for i := w.len() - len(f); i >= 0; i-- {
			if slices.Equal(f, w.low[i:i+len(f)]) {
				return p.means, w.drop(i, i+len(f))
			}
		}
	}
	if w.has("pronoun", "pronouns") {
		if i := indexOf(w, "it its"); i >= 0 {
			return "it/its", w.drop(i, i+2)
		}
	}
	// "The builder goes by they."
	if n := w.len() - 1; n > 1 && (w.at(n-1) == "by" || w.at(n-1) == "use" || w.at(n-1) == "uses") {
		if want := map[string]string{"she": "she/her", "he": "he/him", "they": "they/them"}[w.at(n)]; want != "" {
			return want, w.upTo(n)
		}
	}
	return "", w
}

func (m *Manager) hearPronouns(w phrase, loose bool) (string, bool) {
	if slices.Contains(asking, w.at(0)) {
		return "", false
	}
	for _, line := range []string{"is non-binary", "is nonbinary", "is non binary", "is enby"} {
		i := indexOf(w, line)
		if i < 1 {
			continue
		}
		s, err := m.findPerson(w.upTo(i).String())
		if err != nil {
			return "", false
		}
		// Not everybody who is non-binary uses they. The person knows.
		m.ask(func(a phrase) (string, bool) {
			want, _ := a.takePronouns()
			if want == "" && a.is("yes", "yeah", "yes please", "they", "correct", "right", "exactly", "sure") {
				want = "they/them"
			}
			if want == "" {
				return "", false
			}
			return m.setPronouns(s.Window, want, true)
		})
		return "Noted. Is it they, them, for " + firstOf(s.Name.Display) + "?", true
	}
	want, rest := w.takePronouns()
	if want == "" {
		return "", false
	}
	if rest.has("my", "i", "mine", "me", "myself") {
		if !loose {
			return "", false // The hired agent hears it, and talks accordingly.
		}
		return m.talk.phrase("your-pronouns"), true
	}
	who := strings.TrimSuffix(rest.without("use uses using pronouns pronoun for are is goes go by with should be change to set of make the has have as please").String(), "'s")
	switch who {
	case "", "her", "his", "their", "she", "he", "they":
		who = "this person"
	}
	return m.setPronouns(who, want, loose)
}

func (m *Manager) setPronouns(who, want string, loose bool) (string, bool) {
	return m.orAsk(func(target string) (string, error) {
		s, err := m.findPerson(target)
		if err != nil {
			return "", err
		}
		n := s.Name
		n.Pronouns = want
		if err := m.rename(s.Window, n, newObject(), byPerson); err != nil {
			return "", err
		}
		if want == "any" {
			want = "any pronouns"
		}
		return m.talk.phrase("pronouns", s.Name.Display, strings.Replace(want, "/", " ", 1)), nil
	}, who, loose)
}

func (m *Manager) hearMotto(w phrase, loose bool) (string, bool) {
	i := slices.Index(w.low, "motto")
	if i < 0 || !w.upTo(i).only("set change make give put the a new this room's rooms") {
		return "", false
	}
	rest := w.from(i + 1)
	j := slices.IndexFunc(rest.low, func(s string) bool { return slices.Contains(strings.Fields("is to be says say as reads read"), s) })
	if j < 0 || j+1 >= rest.len() {
		return "", false
	}
	target := rest.upTo(j).without("of for in should shall must").String()
	text := rest.from(j + 1)
	for text.len() > 1 && (text.at(0) == "be" || text.at(0) == "say" || text.at(0) == "read") {
		text = text.from(1)
	}
	motto := capital(strings.Join(text.as, " "))
	return m.orAsk(func(target string) (string, error) {
		r, err := m.findRoom(target)
		if err != nil {
			return "", err
		}
		raw, _ := json.Marshal(map[string]string{"motto": motto})
		if _, err := m.changeLook(r, raw, byVoice); err != nil {
			return "", err
		}
		return m.talk.phrase("room-motto", m.callName(r)), nil
	}, target, loose)
}

// things are words for props, the longest first where one is part of another.
var things = []struct{ word, id string }{
	{"wet floor sign", "wetfloorsign_01"}, {"grandfather clock", "vintage_grandfather_clock_01"}, {"fire extinguisher", "korean_fire_extinguisher_01"},
	{"treasure chest", "treasure_chest"}, {"garden gnome", "garden_gnome"}, {"rubber duck", "rubber_duck_toy"}, {"coffee cart", "coffeecart_01"},
	{"coffee machine", "coffeecart_01"}, {"coffee table", "coffee_table_round_01"}, {"cat statue", "concrete_cat_statue"}, {"fire pit", "stone_fire_pit"},
	{"wine barrel", "wine_barrel_01"}, {"book shelf", "wooden_bookshelf_worn"}, {"chess board", "chess_set"}, {"chess set", "chess_set"}, {"trash can", "metal_trash_can"},
	{"filing cabinet", "drawer_cabinet"}, {"tool box", "metal_toolbox"}, {"arm chair", "armchair_01"}, {"big plant", "potted_plant_01"}, {"small plant", "potted_plant_04"}, {"little plant", "potted_plant_04"},
	{"tv", "television_01"}, {"plant", "potted_plant_01"}, {"fern", "fern_02"}, {"cat", "concrete_cat_statue"}, {"duck", "rubber_duck_toy"}, {"gnome", "garden_gnome"},
	{"armchair", "armchair_01"}, {"sofa", "sofa_01"}, {"couch", "sofa_01"}, {"chair", "greenchair_01"}, {"stool", "metal_stool_01"}, {"chalkboard", "standing_chalkboard_01"}, {"blackboard", "standing_chalkboard_01"},
	{"barrel", "barrel_01"}, {"crate", "wooden_crate_01"}, {"box", "cardboard_box_01"}, {"bookshelf", "wooden_bookshelf_worn"}, {"bookcase", "wooden_bookshelf_worn"}, {"shelf", "wooden_display_shelves_01"},
	{"clock", "vintage_grandfather_clock_01"}, {"lantern", "wooden_lantern_01"}, {"chandelier", "chandelier_01"}, {"bust", "marble_bust_01"}, {"statue", "gothic_statue"}, {"cannon", "cannon_01"},
	{"rat", "street_rat"}, {"radio", "vintage_radio_transceiver"}, {"television", "television_01"}, {"coffee", "coffeecart_01"}, {"kettle", "vintage_electric_kettle"}, {"campfire", "stone_fire_pit"},
	{"stove", "barrel_stove"}, {"table", "wooden_table_02"}, {"bucket", "wooden_bucket_01"}, {"ladder", "wooden_ladder"}, {"shield", "kite_shield"}, {"toolbox", "metal_toolbox"}, {"generator", "portable_generator"},
	{"searchlight", "portable_searchlight"}, {"chess", "chess_set"}, {"boombox", "boombox"}, {"candlestick", "wooden_candlestick"}, {"candles", "brass_candleholders"}, {"microscope", "vintage_microscope"},
	{"projector", "filmstrip_projector_8mm"}, {"telephone", "korean_public_payphone_01"}, {"payphone", "korean_public_payphone_01"}, {"crowbar", "crowbar_01"}, {"chest", "treasure_chest"}, {"cabinet", "gothiccabinet_01"},
}

// takeThing takes the word for a prop out of w. A word that is there exactly comes before one that sounds like it.
func (w phrase) takeThing() (id, word string, rest phrase) {
	for _, same := range []func(a, b string) bool{func(a, b string) bool { return a == b || b == a+"s" || b == a+"es" }, sounds} {
		for _, t := range things {
			f := strings.Fields(t.word)
			for i := 0; i+len(f) <= w.len(); i++ {
				if slices.EqualFunc(f, w.low[i:i+len(f)], same) {
					return t.id, t.word, w.drop(i, i+len(f))
				}
			}
		}
	}
	return "", "", w
}

const fillProp = "a an the one another some more here in into this room it there to of on by at next near from with corner wall side for us me again over away out and nice new old big little small"

func (m *Manager) hearProp(w phrase, loose bool) (string, bool) {
	rest, taking := w.after("remove", "take away", "take out", "take", "get rid of", "throw out", "clear away", "clear out", "clear")
	if taking && w.at(0) == "take" && (w.at(1) == "me" || !w.has("away", "out")) {
		return "", false // "Take me to coffee" is about Kofi.
	}
	if taking && (rest.has("everything", "props", "prop", "things", "stuff", "all") || w.at(0) == "clear" && rest.has("room")) && rest.only(fillProp+" everything props prop things stuff all you added put we i") {
		return m.orAsk(func(target string) (string, error) {
			r, err := m.findRoom(target)
			if err != nil {
				return "", err
			}
			if len(m.lookOf(r.Name).Props) == 0 {
				return "", m.noProp(Look{})
			}
			if _, err := m.changeLook(r, json.RawMessage(`{"props":null}`), byVoice); err != nil {
				return "", err
			}
			return m.talk.phrase("props-clear", m.callName(r)), nil
		}, "", loose)
	}
	if !taking {
		var ok bool
		if rest, ok = w.after("put", "add", "place", "bring", "get", "give", "set up", "i want", "i would like", "we need", "this room needs", "have"); !ok {
			return "", false
		}
	}
	type thing struct{ id, word string }
	var all []thing
	for id, word, left := rest.takeThing(); id != "" && len(all) < 5; id, word, left = rest.takeThing() {
		all, rest = append(all, thing{id, word}), left
	}
	if len(all) == 0 || taking && len(all) > 1 {
		return "", false
	}
	place := ""
	for _, p := range []struct{ word, place string }{{"door", "door"}, {"entrance", "door"}, {"left", "left"}, {"right", "right"}, {"back", "back"}, {"middle", "middle"}, {"center", "middle"}, {"centre", "middle"}} {
		if rest.has(p.word) {
			place = p.place
			rest = rest.without(p.word)
		}
	}
	target := rest.without(fillProp).String()
	if target != "" {
		if _, err := m.findRoom(target); err != nil {
			if !loose || !w.has("room") {
				return "", false // What is left names something else than a room, such as a button.
			}
			return m.whichRoom(func(a phrase) (string, bool) { return m.hearProp(putRoom(w.without(target), a), true) })
		}
	}
	return m.orAsk(func(target string) (string, error) {
		r, err := m.findRoom(target)
		if err != nil {
			return "", err
		}
		var words []string
		for _, t := range all {
			a := newObject()
			set := func(key, value string) {
				raw, _ := json.Marshal(value)
				a.set(key, raw)
			}
			set("id", t.id)
			if taking {
				set("action", "remove")
				// Any prop with that word will do.
				for _, p := range m.lookOf(r.Name).Props {
					if strings.Contains(p.ID, strings.ReplaceAll(t.word, " ", "_")) {
						set("id", p.ID)
					}
				}
			} else if place != "" {
				set("place", place)
			}
			if _, err := m.furnish(r, a, byVoice); err != nil {
				return "", err
			}
			words = append(words, article(t.word))
		}
		if taking {
			return m.talk.phrase("prop-gone", thingName(all[0].word), m.callName(r)), nil
		}
		if n := len(words); n > 1 {
			return capital(strings.Join(words[:n-1], ", ")) + " and " + words[n-1] + ", in " + m.callName(r) + ".", nil
		}
		return m.talk.phrase("prop", words[0], m.callName(r)), nil
	}, target, loose)
}

// whichRoom asks for a room when the one that they said is unknown. again gets a room that exists.
func (m *Manager) whichRoom(again func(answer phrase) (string, bool)) (string, bool) {
	m.ask(func(w phrase) (string, bool) {
		for _, a := range []phrase{w, w.without("the one in i mean room")} {
			if r, err := m.findRoom(a.String()); a.len() > 0 && err == nil {
				return again(readWords(r.ID))
			}
		}
		return "", false
	})
	return "Which room? There are " + m.roomNames() + ".", true
}

// dials are the words that turn a light up or down.
var dials = map[string]struct {
	key  string
	step float64
}{
	"warmer": {"warmth", 0.35}, "cozier": {"warmth", 0.35}, "colder": {"warmth", -0.35}, "cooler": {"warmth", -0.35}, "chillier": {"warmth", -0.35},
	"brighter": {"brightness", 0.2}, "lighter": {"brightness", 0.2}, "brighten": {"brightness", 0.2}, "darker": {"brightness", -0.2}, "dimmer": {"brightness", -0.2},
	"dim": {"brightness", -0.25}, "darken": {"brightness", -0.2},
	"foggier": {"fog", 0.5}, "mistier": {"fog", 0.5}, "hazier": {"fog", 0.5}, "clearer": {"fog", -0.5},
}

// tooMuch is what to do when it is too something.
var tooMuch = map[string]string{"dark": "brighter", "gloomy": "brighter", "dim": "brighter", "bright": "darker", "light": "darker", "cold": "warmer", "chilly": "warmer", "freezing": "warmer", "cool": "warmer",
	"warm": "cooler", "hot": "cooler", "cozy": "cooler", "foggy": "clearer", "misty": "clearer", "hazy": "clearer", "clear": "foggier"}

// bad are the words that say what is wrong, also without "too". The others need a "so" or "really" in front, and cool,
// warm and clear are praise with one too.
var (
	bad     = strings.Fields("dark gloomy dim cold chilly freezing hot foggy misty hazy")
	badMore = strings.Fields("bright")
)

// settled are words for a fixed value.
var settled = map[string]struct {
	key   string
	value float64
}{
	"warm": {"warmth", 0.5}, "cozy": {"warmth", 0.6}, "cold": {"warmth", -0.5}, "cool": {"warmth", -0.4}, "chilly": {"warmth", -0.5},
	"bright": {"brightness", 1.35}, "dark": {"brightness", 0.55}, "gloomy": {"brightness", 0.5}, "foggy": {"fog", 1.7}, "misty": {"fog", 1.6}, "hazy": {"fog", 1.5}, "clear": {"fog", 0.3},
}

func dialOf(word string) string { return dials[tooMuch[word]].key }

// signOf says which way a word points on its dial: bright is up, dark is down.
func signOf(word string) float64 {
	if dials[tooMuch[word]].step > 0 {
		return -1
	}
	return 1
}

const fillLook = "make turn change set switch paint give it this that the room place here in into to a an be become and with of light lights lighting lamp lamps color accent theme style look please some us want like have i we would can let more for is should too all up bit little much lot slightly touch tad way far even still again my tone shade whole entire use as very really bathe add need could fill quite rather pretty so keep"

// here are the words that say that a request is about a room at all.
const hereWords = "it this room here place light lights lighting lamp lamps theme style accent color fog mist"

// hearLook changes the light, the colour or the theme of a room. It needs a request: an order, a bare "warmer", or a
// complaint such as "it is too dark". A remark such as "that is cool" or "the tests are green" changes nothing.
func (m *Manager) hearLook(w phrase, loose bool) (string, bool) {
	if slices.Contains(asking, w.at(0)) && w.at(0) != "have" {
		return "", false
	}
	order := slices.Contains(strings.Fields("make turn change set switch paint give dim darken brighten light use bathe add reset fill keep back"), w.at(0))
	wish := false
	if _, ok := w.after("i want", "i would like", "we want", "we need", "i need", "have"); ok || w.has("should") || indexOf(w, "could be") > 0 {
		if !w.has(strings.Fields(hereWords)...) {
			return "", false // A library for parsing dates.
		}
		wish = true
	}
	is := indexOf(w, "is", "are", "was", "were", "looks", "feels", "got", "feel", "seems", "looked")
	size := 1.0
	if w.has("much", "lot", "way", "far", "very", "really") {
		size = 2
	} else if w.has("bit", "little", "slightly", "touch", "tad") {
		size = 0.5
	}
	patch := map[string]any{}
	steps := map[string]float64{}
	used := make([]bool, w.len())
	reset := w.at(0) == "reset" || w.has("back") && w.has("normal", "original", "default")
	complaint, bare := false, false
	turn := func(i int, dial string, by float64) {
		steps[dials[dial].key] += dials[dial].step * by
		used[i] = true
	}
	for i, s := range w.low {
		before, next := w.at(i-1), w.at(i+1)
		lamps := w.has("light", "lights", "lamps", "lamp")
		_, colour := colours[s]
		switch d, dial := dials[s]; {
		case used[i]:
		case before == "too" && tooMuch[s] != "":
			turn(i, tooMuch[s], size)
			complaint = true
		case before == "less" && dial:
			turn(i, s, -size)
			used[i-1], bare = true, true
		case before == "less" && tooMuch[s] != "" && s != "light":
			turn(i, tooMuch[s], size)
			used[i-1], bare = true, true
		case before == "less" && colour:
			return "", false // Nobody can say which colour that is, but a hired agent can.
		case before == "more" && tooMuch[s] != "" && s != "light":
			steps[dialOf(s)] += signOf(s) * math.Abs(dials[tooMuch[s]].step) * size
			used[i], bare = true, true
		case is >= 0 && i > is && !order && !wish && (slices.Contains(bad, s) || slices.Contains(badMore, s) && size+boolFloat(w.has("so", "quite", "pretty", "awfully")) != 1):
			turn(i, tooMuch[s], size)
			complaint = true
		case dial:
			if s == "clearer" && !loose && !w.has("room", "here", "air", "fog") {
				return "", false // The hired agent may have said something that was not clear.
			}
			steps[d.key] += d.step * size
			used[i], bare = true, true
		case settled[s].key != "" && before != "the":
			if s == "cool" && (!loose || w.has("look", "looks")) || s == "clear" && !w.has("room", "here", "air", "fog") {
				continue // "Make it cool" and "make it clear" are not about the air.
			}
			patch[settled[s].key] = settled[s].value
			used[i] = true
		case colour && !(before == "the" && next == "room") && !(s == "green" && next == "house"):
			if s == "green" && next == "light" && !w.has("room", "here") && w.at(0) != "make" {
				return "", false // The green light is a permission.
			}
			patch["accent"] = s
			used[i] = true
		case (s == "down" || s == "off" || s == "low" || s == "out") && lamps:
			used[i] = true
			switch {
			case is >= 0 && !order:
				if s == "off" || s == "out" {
					patch["brightness"], complaint = 1.0, true
				}
			case s == "off" || s == "out":
				patch["brightness"], bare = lights["brightness"].low, true
			default:
				steps["brightness"] -= 0.25 * size
				bare = true
			}
		case (s == "up" || s == "on") && lamps && is < 0:
			if used[i], bare = true, true; s == "on" {
				patch["brightness"] = 1.0
			} else {
				steps["brightness"] += 0.25 * size
			}
		case (s == "light" || s == "fog" || s == "mist") && (before == "more" || before == "less" || before == "no"):
			key, step := "fog", 0.5
			if s == "light" {
				key, step = "brightness", 0.2
			}
			used[i], used[i-1], bare = true, true, true
			switch before {
			case "less":
				step = -step
			case "no":
				step = -2
			}
			steps[key] += step
		case s == "fog" || s == "mist":
			patch["fog"] = 1.6
			used[i] = true
		}
	}
	// "a library" is what it should become, "the library" is where.
	for _, t := range themes {
		for _, line := range append([]string{strings.ReplaceAll(t.id, "_", " ")}, t.words...) {
			f := strings.Fields(line)
			for i := 0; i+len(f) <= w.len() && patch["theme"] == nil; i++ {
				before, next := w.at(i-1), w.at(i+len(f))
				fits := slices.Contains([]string{"a", "an", "into", "like", "to"}, before) || next == "theme" || next == "style" || before == "theme"
				if fits && !slices.Contains(used[i:i+len(f)], true) && slices.EqualFunc(f, w.low[i:i+len(f)], sounds) {
					patch["theme"] = t.id
					for j := range f {
						used[i+j] = true
					}
				}
			}
		}
	}
	if len(patch) == 0 && len(steps) == 0 && !reset {
		return "", false
	}
	if !order && !wish && !complaint && !(bare && is < 0) && !reset {
		return "", false // A remark.
	}
	var rest phrase
	for i := range w.low {
		if !used[i] {
			rest.low, rest.as = append(rest.low, w.low[i]), append(rest.as, w.as[i])
		}
	}
	fill := fillLook
	if reset {
		fill += " reset back normal original default start over how was"
	}
	if complaint {
		fill += " looks feels seems are lamp air"
	}
	target := rest.without(fill).String()
	if target != "" {
		if _, err := m.findRoom(target); err != nil {
			if !loose || !order || !w.has("room") {
				return "", false // What is left names something else than a room, such as a button.
			}
			return m.whichRoom(func(a phrase) (string, bool) { return m.hearLook(putRoom(w.without(target), a), true) })
		}
	} else if patch["theme"] != nil && !w.has(strings.Fields(hereWords)...) {
		return "", false // "Make a library" is work for the others.
	}
	apply := func(target string) (string, bool) { return m.applyLook(target, patch, steps, reset, loose) }
	// Red and green say how tests are, unless it is plainly about the light.
	if c := patch["accent"]; (c == "red" || c == "green") && (target != "" || w.has("again")) && !w.has("room", "light", "lights", "lamp", "lamps", "accent", "color", "here") {
		if !loose {
			return "", false
		}
		r, err := m.findRoom(target)
		if err != nil {
			return "", false
		}
		return m.confirm("Do you mean the light in "+m.callName(r)+"?", func() (string, bool) { return apply(r.ID) })
	}
	return apply(target)
}

// putRoom says a request again for another room.
func putRoom(w, room phrase) phrase {
	return phrase{slices.Concat(w.low, []string{"in"}, room.low), slices.Concat(w.as, []string{"in"}, room.as)}
}

func boolFloat(b bool) float64 { return float64(boolInt(b)) }

func (m *Manager) applyLook(target string, patch map[string]any, steps map[string]float64, reset, loose bool) (string, bool) {
	return m.orAsk(func(target string) (string, error) {
		r, err := m.findRoom(target)
		if err != nil {
			return "", err
		}
		was := m.lookOf(r.Name)
		if reset {
			_, err := m.changeLook(r, json.RawMessage("null"), byVoice)
			return m.talk.phrase("look-reset", m.callName(r)), err
		}
		want := map[string]any{}
		for k, v := range patch {
			want[k] = v
		}
		for key, step := range steps {
			now := lights[key].own
			if at := *was.light(key); at != nil {
				now = *at
			}
			want[key] = round(min(max(now+step, lights[key].low), lights[key].high))
		}
		raw, err := json.Marshal(want)
		if err != nil {
			return "", err
		}
		is, err := m.changeLook(r, raw, byVoice)
		if err != nil {
			return "", err
		}
		switch id, ok := patch["theme"].(string); {
		case is.Look.equal(was):
			return m.talk.phrase("look-same", m.callName(r)), nil
		case ok:
			return m.talk.phrase("look-theme", m.callName(r), article(themeWord(id))), nil
		}
		return m.talk.phrase("look", m.callName(r)), nil
	}, target, loose)
}

// thingName is what a prop is called, by the word that the person used.
func thingName(word string) string {
	switch word {
	case "coffee":
		return "coffee cart"
	case "chess":
		return "chess board"
	case "candles":
		return "set of candles"
	case "tv":
		return "television"
	}
	return word
}

func article(word string) string {
	word = thingName(word)
	if strings.ContainsRune("aeiou", rune(word[0])) {
		return "an " + word
	}
	return "a " + word
}

func (m *Manager) hearSmallTalk(w phrase, loose bool) (string, bool) {
	if w.is("thanks", "thank you", "thank you very much", "thanks a lot", "thank you so much", "good job", "well done", "nice", "perfect", "great", "lovely", "very good", "good work", "nicely done",
		"cool", "very cool", "that is cool", "that is very cool", "that looks cool", "that looks very cool", "this room is cool", "this room is really cool", "that is nice", "that looks nice", "that is great", "that looks great") {
		return m.talk.phrase("thanks"), true
	}
	if w.is("what are your pronouns", "which pronouns do you use", "what pronouns do you use") {
		p := strings.ReplaceAll(m.cfg.cfg.Manager.Pronouns, "/", ", ")
		if p == "any" {
			return "Any will do for me. Thank you for asking.", true
		}
		return capital(p) + ". Thank you for asking.", true
	}
	if !loose {
		return "", false
	}
	if w.is("hello", "hi", "hey", "good morning", "good evening", "hello there", "good afternoon") {
		return m.talk.phrase("hello"), true
	}
	if w.is("help", "what can you do", "what do you do", "how does this work", "what can i say") {
		return m.talk.phrase("help"), true
	}
	return "", false
}
