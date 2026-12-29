package world

import (
	"context"
	"slices"
	"strings"
	"time"

	"quarterlife/internal/tuios"
)

// A TUIOS from before read-agent does not say what became of a prompt, and what an agent answered. There the queue tells
// when a prompt was typed, and the agent's transcript, which only the person may read, what came after it.

const (
	queueTick = 500 * time.Millisecond // How long to wait before looking at the queue again, and at an agent that should start.
	// A transcript is written a moment after the state changes. An answer at the end of it is soon believed, and that
	// there is none only later.
	soonOver = 400 * time.Millisecond
	overLate = 3 * time.Second
	// lostAfter is how long nothing may happen before the prompt counts as lost, or the turn of an agent that does not
	// show whether it works as over.
	lostAfter       = 10 * time.Second
	maxTranscript   = 1000    // entries in one page
	transcriptsBack = 10      // pages
	keptText        = 7 << 10 // TUIOS cuts a text at 8 KiB.
	secretMask      = "[redacted]"
)

// turn is a prompt in a transcript, and what came of it so far.
type turn struct {
	question, answer string
	at               int64 // when it was given, in milliseconds, or 0
	over, stopped    bool
}

// mood is the state of an agent.
type mood struct {
	State string `json:"state"`
	At    int64  `json:"agent_state_at"`
}

func (m mood) since() time.Time { return time.Unix(0, m.At) }
func (m mood) busy() bool       { return m.State == "working" || m.State == "needs_input" }
func (m mood) rests() bool      { return m.State != "" && m.State != "unknown" && !m.busy() }

func (l *Live) moodOf(ctx context.Context, session, pane string) (m mood, err error) {
	err = l.call(ctx, "get-agent-state", tuios.Params{"session": session, "window": pane}, &m)
	return m, err
}

// transcript reads the turns of an agent, the newest last, back to where enough says that it has what it needs, and
// never more than so many pages. m has to be from before the call: an agent that rests then has written everything.
func (l *Live) transcript(ctx context.Context, session, pane string, m mood, pages int, enough func([]turn) bool) ([]turn, error) {
	var entries []tuios.Entry
	var turns []turn
	p := tuios.Params{"session": session, "window": pane, "human_nonce": l.link.Nonce(), "limit": maxTranscript}
	for range pages {
		var out struct {
			Older   string        `json:"older"`
			Entries []tuios.Entry `json:"entries"`
		}
		if err := l.callSlow(ctx, askTranscript, p, &out); err != nil {
			return nil, err
		}
		entries = append(out.Entries, entries...)
		if turns = turnsOf(entries, m, time.Now()); enough(turns) || out.Older == "" {
			break
		}
		p["before"] = out.Older
	}
	return turns, nil
}

// turnsOf splits a transcript at the prompts. What comes before the first one is left out. A turn is over when another
// prompt follows, or when the agent rests since then.
func turnsOf(entries []tuios.Entry, m mood, now time.Time) []turn {
	var turns []turn
	last := tuios.Entry{}
	for _, e := range entries {
		n := len(turns)
		switch {
		case e.Role == "user" && e.Kind == "text" && e.Image == nil:
			if n > 0 {
				turns[n-1].over = true
			}
			turns = append(turns, turn{question: e.Text, at: e.At})
		case n == 0:
			continue
		case e.Kind == "interrupt":
			turns[n-1].stopped = true
		case e.Kind == "error":
			turns[n-1].stopped = true // Unless it goes on.
		case e.Role == "assistant" && e.Kind == "text":
			turns[n-1].answer, turns[n-1].stopped = e.Text, false
		}
		if e.Kind != "tool_result" {
			last = e
		}
	}
	if len(turns) == 0 {
		return nil
	}
	t := &turns[len(turns)-1]
	answered := last.Role == "assistant" && last.Kind == "text" || t.stopped
	quiet := last.At > 0 && now.Sub(time.UnixMilli(last.At)) >= lostAfter
	switch {
	case m.busy():
	case m.rests() && !m.since().Before(time.UnixMilli(t.at)):
		rested := now.Sub(m.since())
		t.over = answered && rested >= soonOver || rested >= overLate
	default:
		// This rest is from before the prompt. Either the agent has not started yet, or it does not show that it works.
		t.over = answered && quiet
	}
	return turns
}

// sameText compares a prompt with what a transcript has of it. That one is cut when it is long, and secrets in it are
// masked.
func sameText(sent, kept string) bool {
	a, b := strings.Fields(sent), strings.Fields(kept)
	cut, masked := len(kept) >= keptText, strings.Contains(kept, secretMask)
	if cut && len(b) > 0 {
		b = b[:len(b)-1] // Half a word.
	}
	i := 0
	for _, word := range b {
		if strings.Contains(word, secretMask) {
			continue
		}
		j := slices.Index(a[i:], word)
		if j < 0 || j > 0 && !masked {
			return false
		}
		i += j + 1
	}
	return i > 0 && (i == len(a) || cut || masked)
}

// notBefore compares a time in a transcript with one of ours. Some agents write whole seconds.
func notBefore(at int64, t time.Time) bool {
	if at%1000 == 0 {
		t = t.Truncate(time.Second)
	}
	return at >= t.UnixMilli()
}

// stepQueue looks once without read-agent, and reports whether the prompt is over. What the agent did before the prompt
// was typed says nothing about it: it may have rested for a day, or have been busy with something else.
func (f *follow) stepQueue(ctx context.Context) (over bool) {
	if f.before == nil {
		text, err := f.l.screenAnswer(ctx, f.at, f.text)
		if err != nil && tuios.Code(err) == "" {
			return false // The daemon is away.
		}
		f.before = &text
	}
	var out struct {
		Entries []tuios.Queued `json:"entries"`
	}
	asked := time.Now()
	err := f.l.call(ctx, "list-queued", tuios.Params{"session": f.at.session, "window": f.at.pane}, &out)
	var m mood
	if err == nil {
		m, err = f.l.moodOf(ctx, f.at.session, f.at.pane)
	}
	if tuios.Code(err) != "" {
		return f.gone("list-queued", err)
	}
	if err != nil {
		return false // The daemon is away.
	}
	f.refused = time.Time{}
	if i := slices.IndexFunc(out.Entries, func(q tuios.Queued) bool { return q.ID == f.id }); i >= 0 {
		return f.waits(out.Entries[i].State, m, asked)
	}
	if f.left.IsZero() {
		f.left = time.Now()
	}
	f.next = queueTick
	switch m.State {
	case "none", "":
		f.tell(StatusFailed, "The agent left before it answered.")
		return true
	case "unknown":
		f.next = followTick
		f.tell(StatusWorking, "")
	case "needs_input":
		f.worked = true
		f.tell(StatusWorking, "The agent asks you something first.")
		return false
	case "working":
		f.worked = true
		f.next = followTick
		f.tell(StatusWorking, "")
		return false
	}
	// It is typed after a rest of a second, so an earlier rest began before the last look at the queue.
	since := m.since()
	fresh := m.rests() && (f.worked || since.After(f.after))
	gone := time.Since(f.left)
	switch {
	case !fresh && gone < lostAfter:
		return false // It has not started yet, or that is not known yet.
	case !fresh:
		f.next = followTick
	case fresh && (m.State == "errored" || m.State == "limit_reached"):
		f.tell(StatusFailed, "The agent stopped before it answered.")
		return true
	}
	mine := func(t turn) bool { return notBefore(t.at, f.after) && sameText(f.text, t.question) }
	turns, err := f.l.transcript(ctx, f.at.session, f.at.pane, m, transcriptsBack, func(all []turn) bool { return slices.ContainsFunc(all, mine) })
	switch code := tuios.Code(err); {
	case err == nil:
	case code == "":
		return false
	default:
		if code != "not_human" {
			f.l.refused(askTranscript, err)
		}
		if left := restFor - time.Since(since); fresh && left > 0 {
			// It may start on something else soon, so look as soon as it has rested.
			f.next = left
			return false
		}
		return f.readScreen(ctx, fresh, fresh)
	}
	i := slices.IndexFunc(turns, mine)
	if last := len(turns) - 1; i < 0 && fresh && last >= 0 && turns[last].at == 0 && sameText(f.text, turns[last].question) {
		i = last // It has no times, but the agent did nothing since then.
	}
	for i >= 0 && i+1 < len(turns) && turns[i].answer == "" && !turns[i].stopped {
		i++ // Somebody added something before the agent said a word, and it answered both.
	}
	switch {
	case i < 0 && gone < lostAfter:
		return false
	case i < 0:
		return f.readScreen(ctx, fresh, false)
	case !turns[i].over:
		return false
	case turns[i].stopped:
		f.tell(StatusFailed, "The agent stopped before it answered.")
	case turns[i].answer == "":
		f.tell(StatusAnswered, "The answer is on its screen.")
	default:
		f.answer(turns[i].answer)
	}
	return true
}

// waits is for a prompt that is still in the queue.
func (f *follow) waits(state string, m mood, asked time.Time) (over bool) {
	f.next, f.left = queueTick, time.Time{}
	if m.busy() {
		f.next = followTick // The end of its work wakes us.
	}
	switch {
	case state == "stalled":
		f.tell(StatusStalled, "The text was typed, but the agent did not take it. Look at its screen.")
		return true
	case state == "delivering":
		return false // It is being typed.
	}
	f.after = asked
	if m.State == "needs_input" {
		f.tell(StatusQueued, "The agent waits for an answer to its own question first.")
	} else {
		f.tell(StatusQueued, waitsForRest)
	}
	return false
}

// readScreen takes the answer from the screen. rests is false when the agent does not show whether it is ready. Then
// the screen has to stand still for a while. taken says that the agent certainly got the prompt. Otherwise what stood
// there before answers somebody who said the same earlier.
func (f *follow) readScreen(ctx context.Context, rests, taken bool) (over bool) {
	text, err := f.l.screenAnswer(ctx, f.at, f.text)
	if err != nil && tuios.Code(err) == "" {
		return false
	}
	if !rests && (f.still.IsZero() || text != f.screen) {
		f.screen, f.still = text, time.Now()
	}
	switch {
	case !rests && time.Since(f.still) < lostAfter:
		return false
	case text != "" && (taken || text != *f.before):
		f.answer(text)
	case taken:
		f.tell(StatusAnswered, "The answer is on its screen.")
	default:
		f.lost()
	}
	return true
}

// lastTurn is the last finished turn of an agent. Without one its answer is empty.
func (l *Live) lastTurn(ctx context.Context, session, pane string) (question, answer string, err error) {
	return l.findTurn(ctx, session, pane, transcriptsBack, func(string) bool { return true })
}

// findTurn is the last finished turn whose question fits. pages is how far back to look.
func (l *Live) findTurn(ctx context.Context, session, pane string, pages int, fits func(question string) bool) (question, answer string, err error) {
	var out tuios.ReadAgent
	err = l.call(ctx, "read-agent", tuios.Params{"session": session, "window": pane}, &out)
	if err == nil {
		for _, t := range slices.Backward(out.Turns) {
			if fits(t.Question) {
				return t.Question, t.Answer, nil
			}
		}
		return "", "", nil
	}
	if tuios.Code(err) != "unknown_verb" {
		return "", "", err
	}
	m, err := l.moodOf(ctx, session, pane)
	if err != nil {
		return "", "", err
	}
	done := func(t turn) bool { return t.over && t.answer != "" && fits(t.question) }
	turns, err := l.transcript(ctx, session, pane, m, pages, func(all []turn) bool { return slices.ContainsFunc(all, done) })
	for _, t := range slices.Backward(turns) {
		if done(t) {
			return t.question, t.answer, nil
		}
	}
	return "", "", err
}

// Answer is what an agent answered to the prompt that has mark in it. ok is false until that turn is over.
func (l *Live) Answer(ctx context.Context, session, pane, mark string) (answer string, ok bool) {
	question, answer, err := l.findTurn(ctx, session, pane, 1, func(question string) bool { return strings.Contains(question, mark) })
	return answer, err == nil && question != ""
}

// OnScreen is what the screen of an agent at rest shows as its answer to prompt. That is found by the prompt itself, so it
// has to have something in it that no other prompt has.
func (l *Live) OnScreen(ctx context.Context, session, pane, prompt string) string {
	text, err := l.screenAnswer(ctx, desk{session: session, pane: pane}, prompt)
	if err != nil {
		return ""
	}
	return text
}

// TakeBack drops the prompts with mark in them that were not typed yet. They are the person's, so only the person may.
func (l *Live) TakeBack(ctx context.Context, session, pane, mark string) {
	var out struct {
		Entries []tuios.Queued `json:"entries"`
	}
	at := tuios.Params{"session": session, "window": pane}
	if l.call(ctx, "list-queued", at, &out) != nil {
		return
	}
	for _, e := range out.Entries {
		if strings.Contains(e.Preview, mark) {
			_ = l.call(ctx, "cancel-queued", tuios.Params{"session": session, "window": pane, "id": e.ID, "human_nonce": l.link.Nonce()}, nil)
		}
	}
}
