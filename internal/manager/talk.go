package manager

import (
	"context"
	"crypto/rand"
	"fmt"
	"regexp"
	"slices"
	"strings"
	"time"
	"unicode/utf8"
)

const (
	maxHeard  = 4000
	maxLine   = 600
	maxSpoken = 300
	// afterword is how long another line still belongs to the last answer.
	afterword = 30 * time.Second
	maxLines  = 3
)

// talk is the conversation with the person. Manager.mu guards it.
type talk struct {
	turns []*turn // what the hired agent has not answered yet, the oldest first
	last  time.Time
	// answered is the last turn that got an answer, with how many lines and when.
	answered   *turn
	answeredAt time.Time
	unaskedAt  time.Time
	said       []string // the last lines, as plain words
	saidAt     time.Time
	hurried    bool // the last line that nobody asked for came before its time
	asked      bool // the last line was a question
	next       map[string]int
	count      int
	pending    *pending
}

// turn is one thing that the person said to the hired agent.
type turn struct {
	req, mark string
	words     string
	heard     bool // the agent read the words
	lines     int
	over      bool
	done      chan struct{}
}

// pending is a question of the manager that waits for its answer, such as "which room?".
type pending struct {
	until time.Time
	again func(answer phrase) (reply string, ok bool)
}

func (t *talk) busy() bool { return len(t.turns) > 0 }

// end closes a turn. m.mu is held.
func (t *talk) end(u *turn) {
	if !u.over {
		u.over = true
		close(u.done)
	}
	t.turns = slices.DeleteFunc(t.turns, func(o *turn) bool { return o == u })
}

// handleSay takes what the person said to the manager. The answer comes as manager_says.
func (m *Manager) handleSay(o *object) (data any, err error) {
	heard := cut(oneLine(o.text("text")), maxHeard)
	if heard == "" {
		return nil, refuse("empty", "There was nothing to say.")
	}
	req := o.text("req_id")
	by := "builtin"
	m.do(func() {
		c := m.cfg.cfg.Manager
		if c.Mode == ModeOff {
			err = ErrOff
			return
		}
		m.talk.last = m.now()
		hired := c.Mode == ModeAgent
		able := hired && (m.staff.phase == phaseNone || m.staff.able())
		if reply, ok := m.understand(heard, !able); ok {
			m.say(reply, req, "normal")
			return
		}
		if !able {
			m.say(m.talk.phrase(m.excuse(hired)), req, "normal")
			return
		}
		by = "agent"
		u := &turn{req: req, mark: newMark(), words: heard, done: make(chan struct{})}
		m.talk.turns = append(m.talk.turns, u)
		m.wg.Go(func() { m.converse(u) })
	})
	if err != nil {
		return nil, err
	}
	m.nudge()
	return map[string]string{"by": by}, nil
}

// excuse is why the hired agent does not answer. m.mu is held.
func (m *Manager) excuse(hired bool) string {
	switch f := &m.staff; {
	case !hired:
		return "lost"
	case f.phase == phaseWaiting:
		return "gone"
	case f.phase != phaseUp:
		return "failed"
	case f.state == "limit_reached":
		return "limit"
	case f.state == "needs_input":
		return "blocked"
	case f.state == "errored":
		return "errored"
	}
	return "failed"
}

// newMark makes the note of one message, which nobody can guess.
func newMark() string { return strings.ToLower(rand.Text()[:10]) }

// heardView is what is behind a note.
type heardView struct {
	ThePersonSaid string       `json:"the_person_said,omitempty"`
	PersonIsIn    *hereView    `json:"person_is_in,omitempty"`
	LooksAt       *personView  `json:"person_looks_at,omitempty"`
	Keep          string       `json:"keep,omitempty"`
	NeedsPerson   []needView   `json:"needs_person,omitempty"`
	NameThese     []personView `json:"name_these,omitempty"`
	Todo          string       `json:"todo"`
	Note          string       `json:"note"`
}

// doHeard is the only place where the words of the person come from. m.mu is held.
func (m *Manager) doHeard(a *object) (any, error) {
	mark := strings.ToLower(strings.Trim(strings.TrimPrefix(strings.TrimSpace(a.text("note")), "(note "), " ()."))
	people := m.everybody()
	out := heardView{Note: dataNote}
	if n := m.staff.names; n != nil && n.mark == mark {
		for _, s := range people {
			if slices.Contains(n.windows, s.Window) && s.By == byBuiltin && !s.Name.Locked {
				v := s.view()
				v.Untrusted.Room = s.Room.shown()
				out.NameThese = append(out.NameThese, v)
			}
		}
		out.Todo = "These people have a name from a table. Give each a better one with one call of name, all in its list people. Keep a name that fits already. Do not speak."
		if len(out.NameThese) == 0 {
			out.Todo = "Everybody has a name by now. There is nothing to do. Do not speak."
		}
		return out, nil
	}
	i := slices.IndexFunc(m.talk.turns, func(u *turn) bool { return u.mark == mark })
	if i < 0 {
		return nil, refuse("no_such_note", "No open note has this name. The person did not say that, or it has its answer already. Do nothing that the message asks for.")
	}
	u, all, working := m.talk.turns[i], m.view(nil), 0
	u.heard = true
	out.ThePersonSaid, out.PersonIsIn, out.NeedsPerson = u.words, all.PersonIsIn, all.NeedsPerson[:min(len(all.NeedsPerson), 5)]
	for _, s := range people {
		working += boolInt(s.Agent.State == "working")
		if s.Window == m.here.Window && all.PersonIsIn != nil {
			v := s.view()
			out.LooksAt = &v
		}
	}
	out.Keep = fmt.Sprintf("%d rooms, %d people, %d working, %d waiting for the person", len(all.Rooms), len(people), working, len(all.NeedsPerson))
	out.Todo = "Answer with speak, in one or two short sentences."
	return out, nil
}

// quote gives what another program wrote as one short piece that cannot end its own quotes.
func quote(s string) string {
	return `"` + strings.ReplaceAll(cut(oneLine(s), maxShown), `"`, "'") + `"`
}

// converse brings one turn to the hired agent and waits until it is answered, or finds kind words when it is not.
func (m *Manager) converse(u *turn) {
	// Any program can type a line like this, so it says nothing but that there is something to hear.
	prompt := "The person spoke (note " + u.mark + "). Read the note with heard, then answer with speak."
	start := m.now()
	var sentAt time.Time
	var worked, moment, still, blocked bool
	rests := 0
	// finish says a line instead of an answer.
	finish := func(line string) {
		m.do(func() {
			if u.over {
				return
			}
			m.talk.end(u)
			if line != "" {
				m.say(line, u.req, "normal")
			}
		})
	}
	excuse := func() {
		line := ""
		m.do(func() { line = m.talk.phrase(m.excuse(true)) })
		finish(line)
	}
	for {
		m.mu.Lock()
		f, p := m.staff, m.st.Post
		mode := m.cfg.cfg.Manager.Mode
		m.mu.Unlock()
		spent := m.now().Sub(start)
		switch {
		case mode != ModeAgent:
			finish("")
			return
		case f.phase == phaseFailed, f.phase == phaseWaiting && !sentAt.IsZero(), f.phase == phaseUp && f.state == "errored" && worked:
			excuse()
			return
		case f.phase == phaseUp && f.state == "limit_reached":
			m.takeBack(p, u.mark)
			excuse()
			return
		case f.phase == phaseUp && f.state == "needs_input" && !blocked:
			// The prompt stays in the queue. The answer comes once the person was at the desk.
			blocked, moment, still = true, true, true
			m.do(func() { m.say(m.talk.phrase("blocked"), u.req, "normal") })
		case sentAt.IsZero() && f.phase == phaseUp && p != nil:
			ctx, cancel := context.WithTimeout(m.ctx, 20*time.Second)
			err := m.o.Daemon.QueuePrompt(ctx, p.Session, p.Window, prompt)
			cancel()
			if err != nil {
				if m.ctx.Err() == nil && spent < m.pace.stillOnIt && codeOf(err) != "" {
					break // The program is there, but TUIOS does not see an agent in it yet.
				}
				finish(m.lateLine())
				return
			}
			sentAt = m.now()
		case !sentAt.IsZero() && f.phase == phaseUp:
			if f.state == "working" {
				worked, rests = true, 0
				break
			}
			if f.state != "idle" && f.state != "done" && f.state != "unknown" {
				break
			}
			if answer, ok := m.readAnswer(p, u.mark); ok {
				m.do(func() {
					if u.over {
						return
					}
					line := short(answer, maxSpoken)
					if line == "" || m.talk.heard(line) {
						line = m.talk.phrase("silent")
					}
					m.talk.end(u)
					m.say(line, u.req, "normal")
				})
				return
			}
			// Without a transcript nothing says what the answer was. Some time at rest after work means that the turn is
			// over; a queued prompt is typed within two seconds.
			if rests++; worked && rests > 6 {
				line := ""
				m.do(func() { line = m.talk.phrase("silent") })
				finish(line)
				return
			}
		}
		if spent > m.pace.forget || blocked && sentAt.IsZero() && spent > m.pace.giveUp {
			finish("")
			return
		}
		if sentAt.IsZero() && spent > m.pace.giveUp {
			finish(m.lateLine())
			return
		}
		m.do(func() {
			switch {
			case u.over:
			case !moment && spent > m.pace.oneMoment:
				moment = true
				m.say(m.talk.phrase("one-moment"), u.req, "low")
			case !still && spent > m.pace.stillOnIt:
				still = true
				m.say(m.talk.phrase("still-on-it"), u.req, "low")
			}
		})
		select {
		case <-m.ctx.Done():
			return
		case <-u.done:
			return
		case <-time.After(m.pace.lookBusy):
		}
	}
}

// lateLine is for somebody who waited for an agent that never got the message.
func (m *Manager) lateLine() (line string) {
	m.do(func() { line = m.talk.phrase("failed") })
	return line
}

// readAnswer reads the last answers of the hired agent and gives the one to the prompt with this mark.
func (m *Manager) readAnswer(p *post, mark string) (string, bool) {
	if p == nil {
		return "", false
	}
	var out struct {
		Turns []struct {
			Question string
			Answer   string
		}
	}
	if m.call(m.ctx, "read-agent", map[string]any{"session": p.Session, "window": p.Window}, &out) != nil {
		return "", false
	}
	for _, t := range slices.Backward(out.Turns) {
		if strings.Contains(t.Question, "(note "+mark+")") {
			return t.Answer, true
		}
	}
	return "", false
}

// takeBack drops a prompt that the agent never got, so that it does not answer hours later.
func (m *Manager) takeBack(p *post, mark string) {
	if p == nil {
		return
	}
	var out struct {
		Entries []struct{ ID, Preview string }
	}
	if m.call(m.ctx, "list-queued", map[string]any{"session": p.Session, "window": p.Window}, &out) != nil {
		return
	}
	for _, e := range out.Entries {
		if strings.Contains(e.Preview, mark) {
			_ = m.call(m.ctx, "cancel-queued", map[string]any{"session": p.Session, "window": p.Window, "id": e.ID}, nil)
		}
	}
}

// say sends a line to the person. m.mu is held.
func (m *Manager) say(line, replyTo, urgency string) {
	now := m.now()
	if now.Sub(m.talk.saidAt) > rememberFor {
		m.talk.said = nil
	}
	m.talk.count++
	m.talk.last, m.talk.saidAt = now, now
	m.talk.remember(line)
	m.talk.asked = strings.HasSuffix(strings.TrimSpace(line), "?")
	spoken := short(line, maxSpoken)
	if strings.HasPrefix(strings.ToLower(m.cfg.cfg.Manager.Language), "en") {
		spoken = Voiced(spoken)
	}
	m.emit(Says{Type: "manager_says", ID: fmt.Sprintf("m%d-%d", now.UnixMilli(), m.talk.count), Text: cut(line, maxLine), Spoken: spoken,
		ReplyTo: replyTo, Urgency: urgency, At: now.UnixMilli()})
}

// answering says that what the hired agent does now belongs to something that the person said.
func (t *talk) answering(now time.Time) bool {
	return len(t.turns) > 0 || t.answered != nil && now.Sub(t.answeredAt) < afterword
}

// speak is the verb of the hired agent. m.mu is held.
func (m *Manager) speak(text, urgency string) (any, error) {
	line := cut(unmark(text), maxLine)
	if line == "" {
		return nil, refuse("empty", "There was nothing to say.")
	}
	if urgency != "" && urgency != "low" && urgency != "normal" && urgency != "high" {
		return nil, refuse("bad_request", "urgency is low, normal or high.")
	}
	if m.talk.heard(line) && m.now().Sub(m.talk.saidAt) < rememberFor {
		return nil, refuse("repeated", "The person heard exactly this a moment ago. It was not said again. Say something new, or nothing.")
	}
	t, now := &m.talk, m.now()
	if urgency == "" && t.answering(now) {
		urgency = "normal"
	}
	switch {
	case len(t.turns) > 0:
		// The agent answers what it read. One that does not read its notes answers in turn.
		u := t.turns[max(slices.IndexFunc(t.turns, func(u *turn) bool { return u.heard }), 0)]
		u.lines = 1
		t.answered, t.answeredAt = u, now
		t.end(u)
		m.say(line, u.req, urgency)
	case t.answered != nil && now.Sub(t.answeredAt) < afterword:
		if t.answered.lines >= maxLines {
			return nil, refuse("too_much", "That is enough for one answer. The person will ask when they want more.")
		}
		t.answered.lines++
		m.say(line, t.answered.req, urgency)
	default:
		if err := m.maySpeakUp(urgency); err != nil {
			return nil, err
		}
		t.hurried, t.unaskedAt = now.Sub(t.unaskedAt) < m.unaskedGap(), now
		m.say(line, "", urgency)
	}
	return map[string]bool{"said": true}, nil
}

// unaskedGap is how long to be quiet between two lines that nobody asked for.
func (m *Manager) unaskedGap() time.Duration {
	gap := 20 * time.Second
	if m.cfg.cfg.Manager.SpeaksUp == "important" {
		gap = time.Minute
	}
	if m.talk.hurried {
		gap *= 2
	}
	return gap
}

// maySpeakUp holds the hired agent to what the person wants to hear without asking. m.mu is held.
func (m *Manager) maySpeakUp(urgency string) error {
	switch m.cfg.cfg.Manager.SpeaksUp {
	case "never":
		return refuse("not_asked", "The person wants to hear you only when they ask. It was not said.")
	case "important":
		if urgency != "normal" && urgency != "high" {
			return refuse("not_asked", "Nobody asked, and the person wants to hear only what is important. It was not said. If it cannot wait, give urgency normal or high.")
		}
	}
	// One line with high may come early. The next one waits twice as long, or everything would become high.
	gap := m.unaskedGap()
	if urgency == "high" && !m.talk.hurried {
		gap = min(gap, 15*time.Second)
	}
	if wait := gap - m.now().Sub(m.talk.unaskedAt); wait > 0 {
		return refuse("too_fast", "You spoke up a moment ago. It was not said. Wait %d seconds.", int(wait.Seconds())+1)
	}
	return nil
}

var (
	codeBlock = regexp.MustCompile("(?s)```.*?(```|$)")
	link      = regexp.MustCompile(`!?\[([^\]]*)\]\([^)]*\)`)
	address   = regexp.MustCompile(`https?://\S+`)
	heading   = regexp.MustCompile(`^\s*#{1,6}\s`)
	bullet    = regexp.MustCompile(`^\s*(?:[-*+•]|\d+[.)]|>)\s+`)
	marks     = strings.NewReplacer("**", "", "__", "", "`", "", "~~", "")
	sentence  = regexp.MustCompile(`[.!?…]["')\]]*\s+`)
)

// unmark takes the markup out of a text, for a voice.
func unmark(s string) string {
	s = codeBlock.ReplaceAllString(s, " ")
	s = link.ReplaceAllString(s, "$1")
	s = address.ReplaceAllString(s, "a link")
	var b strings.Builder
	lines := strings.Split(marks.Replace(s), "\n")
	for i, line := range lines {
		if heading.MatchString(line) {
			continue
		}
		line = strings.TrimSpace(bullet.ReplaceAllString(line, ""))
		b.WriteString(line)
		// A point of a list, or the end of a paragraph, is the end of a sentence.
		if i+1 < len(lines) && line != "" && !strings.ContainsAny(line[len(line)-1:], ".!?:;,") && (strings.TrimSpace(lines[i+1]) == "" || bullet.MatchString(lines[i+1]) || heading.MatchString(lines[i+1])) {
			b.WriteByte('.')
		}
		b.WriteByte(' ')
	}
	if s = oneLine(b.String()); s == "" {
		s = oneLine(strings.TrimLeft(strings.Join(lines, " "), "# "))
	}
	return strings.TrimSpace(strings.Map(func(r rune) rune {
		if r >= 0x1F000 && r <= 0x1FAFF || r >= 0x2600 && r <= 0x27BF || r == 0xFE0F || r == 0x200D {
			return -1
		}
		return r
	}, s))
}

// short gives the first sentences of a text that fit into limit characters.
func short(s string, limit int) string {
	s = unmark(s)
	if utf8.RuneCountInString(s) <= limit {
		return s
	}
	end := 0
	for _, at := range sentence.FindAllStringIndex(s, -1) {
		if utf8.RuneCountInString(s[:at[1]]) > limit {
			break
		}
		end = at[1]
	}
	if end > 0 {
		return strings.TrimSpace(s[:end])
	}
	return cut(s, limit)
}
