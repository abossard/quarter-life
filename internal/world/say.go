package world

import (
	"context"
	"crypto/rand"
	"strings"
	"time"

	"quarterlife/internal/tuios"
)

const (
	maxPrompt  = 16 << 10
	followTick = 2 * time.Second // How long to wait for a sign of progress before asking anyway.
	followMax  = 2 * time.Hour
	// restFor is how long an agent has to rest before its screen counts as an answer.
	restFor = 1500 * time.Millisecond
	// renamedLate is how long the news of another name may take on a busy machine.
	renamedLate = 5 * time.Second

	waitsForRest = "It is typed as soon as the agent is at rest."
)

// Say queues text as a prompt from the person, and then follows it until ctx ends: the game hears how it
// gets on, and the answer.
func (l *Live) Say(ctx context.Context, reqID, window, text string) (map[string]any, error) {
	at, err := l.place(window)
	if err != nil {
		return nil, err
	}
	if at.Agent == nil {
		return nil, &Fault{Code: "no_agent", Message: "Nobody works at that station."}
	}
	if text = block(text, maxPrompt); text == "" {
		return nil, &Fault{Code: "empty", Message: "There was nothing to say."}
	}
	if len(text) > maxPrompt {
		return nil, &Fault{Code: "too_long", Message: "That is too long for one message."}
	}
	sent := time.Now()
	out, err := l.queuePrompt(ctx, at.session, at.pane, text)
	if err != nil {
		return nil, err
	}
	f := &follow{l: l, reqID: reqID, at: at, id: out.ID, text: text, after: sent}
	detail := waitsForRest
	if out.Delivering {
		detail = ""
	}
	f.tell(StatusQueued, detail)
	go f.run(ctx)
	return map[string]any{"id": out.ID, "position": out.Position}, nil
}

type queued struct {
	ID         string `json:"id"`
	Position   int    `json:"position"`
	Delivering bool   `json:"delivering"`
}

// queuePrompt gives text to an agent as a prompt from the person.
func (l *Live) queuePrompt(ctx context.Context, session, pane, text string) (out queued, err error) {
	params := tuios.Params{"session": session, "window": pane, "text": text, "client_id": "quarterlife-" + rand.Text()}
	if nonce := l.link.Nonce(); nonce != "" {
		params["human_nonce"] = nonce
	}
	err = l.call(ctx, "queue-prompt", params, &out)
	if err != nil && tuios.Code(err) == "" && ctx.Err() == nil {
		// The id keeps a second try from being typed twice.
		err = l.call(ctx, "queue-prompt", params, &out)
	}
	return out, err
}

// follow watches one prompt.
type follow struct {
	l              *Live
	reqID          string
	at             desk
	id, text       string
	status, detail string
	next           time.Duration // when to look again without a sign of progress
	refused        time.Time     // since when TUIOS does not know the window or the prompt

	// For stepQueue. The text was typed after the time in after, and was not in the queue any more at the time in left.
	after, left time.Time
	worked      bool    // the agent was at it
	before      *string // what its screen had as an answer to these words at the first look
	screen      string  // what it has now, and since when
	still       time.Time
}

var statusOrder = map[string]int{StatusQueued: 1, StatusTaken: 2, StatusWorking: 3, StatusAnswered: 4, StatusStalled: 4, StatusFailed: 4}

// tell reports a status once, and never one that lies behind the last.
func (f *follow) tell(status, detail string) {
	if status == f.status && detail == f.detail || statusOrder[status] < statusOrder[f.status] {
		return
	}
	if (status == StatusWorking || status == StatusAnswered) && statusOrder[f.status] < statusOrder[StatusTaken] {
		f.tell(StatusTaken, "")
	}
	f.status, f.detail = status, detail
	f.l.emit(PromptStatus{Type: "prompt_status", ReqID: f.reqID, Window: f.at.ID, Status: status, Detail: detail})
}

func (f *follow) run(ctx context.Context) {
	ctx, cancel := context.WithTimeout(ctx, followMax)
	defer cancel()
	for {
		beat := f.l.pulse.next()
		f.next = followTick
		if f.step(ctx) {
			return
		}
		select {
		case <-ctx.Done():
			return
		case <-beat:
			// The transcript is written a moment after the state changes.
			if !sleep(ctx, 150*time.Millisecond) {
				return
			}
		case <-time.After(f.next):
		}
	}
}

// step looks once, and reports whether the prompt is over.
func (f *follow) step(ctx context.Context) (over bool) {
	f.findSession()
	var out tuios.ReadAgent
	err := f.l.call(ctx, "read-agent", tuios.Params{"session": f.at.session, "window": f.at.pane, "answer_to": f.id}, &out)
	switch tuios.Code(err) {
	case "":
	case "no_transcript", "unsupported_harness", "unknown_verb":
		return f.stepQueue(ctx)
	default:
		return f.gone("read-agent", err)
	}
	if err != nil || out.Prompt == nil {
		return false // The daemon is away. It keeps the prompt.
	}
	f.refused = time.Time{}
	switch p := out.Prompt; p.Status {
	case "queued":
		f.tell(StatusQueued, waitsForRest)
	case "not-taken":
		if p.Final {
			f.tell(StatusStalled, "The text was typed, but the agent did not take it. Look at its screen.")
			return true
		}
	case "working":
		f.tell(StatusWorking, "")
	case "asks":
		if p.Taken {
			f.tell(StatusWorking, "The agent asks you something first.")
		} else {
			f.tell(StatusQueued, "The agent waits for an answer to its own question first.")
		}
	case "answered":
		if len(out.Turns) == 0 {
			return f.readScreen(ctx, true, true)
		}
		f.answer(out.Turns[len(out.Turns)-1].Answer)
		return true
	case "stopped":
		f.tell(StatusFailed, "The agent stopped before it answered.")
		return true
	case "gone":
		f.tell(StatusFailed, "The agent left before it answered.")
		return true
	default:
		return f.stepQueue(ctx)
	}
	return false
}

// findSession looks up the name of the session again. It may have another one by now, and another session the old one.
func (f *follow) findSession() {
	if at, err := f.l.place(f.at.ID); err == nil && at.pane == f.at.pane {
		f.at = at
	}
}

// gone gives up when TUIOS refuses. As long as the window is in our world, that may only mean that its session has
// another name and we did not hear of it yet.
func (f *follow) gone(verb string, err error) (over bool) {
	if f.refused.IsZero() {
		f.refused = time.Now()
	}
	if _, left := f.l.place(f.at.ID); left == nil && time.Since(f.refused) < renamedLate {
		f.next = queueTick
		return false
	}
	switch tuios.Code(err) {
	case "window_not_found", "session_not_found":
		f.tell(StatusFailed, "The agent is gone.")
	default:
		f.l.refused(verb, err)
		f.lost()
	}
	return true
}

// lost gives up. The prompt may have been dropped, or answered where nobody could see it.
func (f *follow) lost() {
	f.tell(StatusFailed, "TUIOS lost track of what you said. Look at the agent's screen.")
}

func (f *follow) answer(text string) {
	f.tell(StatusAnswered, "")
	f.l.emit(newAnswer(f.reqID, f.at.ID, f.text, block(text, maxMail), time.Now().UnixMilli()))
}

// ReadAnswer sends the last finished answer of an agent.
func (l *Live) ReadAnswer(ctx context.Context, reqID, window string) error {
	at, err := l.place(window)
	if err != nil {
		return err
	}
	if at.Agent == nil {
		return &Fault{Code: "no_agent", Message: "Nobody works at that station."}
	}
	question, text, err := l.lastTurn(ctx, at.session, at.pane)
	if err != nil && tuios.Code(err) == "" {
		return err
	}
	question, text = block(question, maxMail), block(text, maxMail)
	if text == "" && at.Agent.State != "working" {
		if text, err = l.screenAnswer(ctx, at, ""); err != nil {
			return err
		}
	}
	if text == "" {
		return &Fault{Code: "no_answer", Message: at.Agent.Name + " has not finished an answer yet."}
	}
	l.emit(newAnswer(reqID, window, question, text, time.Now().UnixMilli()))
	return nil
}

func (l *Live) screenAnswer(ctx context.Context, at desk, question string) (string, error) {
	var out tuios.Content
	if err := l.call(ctx, "capture-pane", tuios.Params{"session": at.session, "window": at.pane}, &out); err != nil {
		return "", err
	}
	return block(answerOnScreen(out.Content, question), maxMail), nil
}

const (
	rules      = "─━═-_╌┄▔▁"
	boxes      = "│┃║╭╮╰╯┌┐└┘├┤"
	promptMark = "❯›>┃"
	replyMark  = "●•⏺✦◆"
	resultMark = "└⎿"
	doneMark   = "✻ "        // Claude Code: "✻ Baked for 2s", at the start of a line
	effortMark = "◐◓◑◒○◔◕●◉" // Claude Code: "◐ medium · /effort", at the right just above its box
	farRight   = 20
)

// answerOnScreen returns the last thing that an agent said after a prompt, without the frames around it.
// With a question that is the line that repeats it, and what follows up to the next prompt. Without one it is
// the last line that looks like a prompt.
func answerOnScreen(screen, question string) string {
	lines := strings.Split(screen, "\n")
	for i, l := range lines {
		lines[i] = strings.TrimRight(row(l, len(l)+1), " ")
	}
	lines = lines[:inputBox(lines)]
	from, asked := -1, false
	needle := strings.TrimSpace(line(question, 40))
	needle = strings.TrimSuffix(needle, "…")
	for i, l := range lines {
		// An answer may repeat the words of a short question, so a line with a mark in front counts more.
		if p := isPrompt(l); strings.Contains(l, needle) && (p || needle != "" && !asked) {
			from, asked = i, p
		}
	}
	if from < 0 {
		return ""
	}
	if lead, _, ok := strings.Cut(lines[from], needle); ok && needle != "" && strings.ContainsAny(lead, promptMark) {
		for i, l := range lines[from+1:] {
			if rest, same := strings.CutPrefix(l, lead); same && rest != "" && rest[0] != ' ' {
				lines = lines[:from+1+i]
				break
			}
		}
	}
	from += moreOf(question, lines[from:])
	var out []string
	for _, l := range lines[from+1:] {
		l = strings.Trim(l, boxes)
		if t := strings.TrimSpace(l); t != "" && strings.Trim(t, rules) == "" {
			continue
		}
		out = append(out, strings.TrimRight(l, " "))
	}
	out = withoutFooter(out)
	// What it did comes first and what it says last, each with a mark in front.
	// Further in, such a mark is a point of a list.
	last, edge := 0, -1
	for i, l := range out {
		t := strings.TrimSpace(l)
		if in := len(l) - len(t); t != "" && strings.ContainsRune(replyMark, []rune(t)[0]) && (edge < 0 || in <= edge) {
			last, edge = i, in
		}
	}
	out = out[last:]
	for _, l := range out[min(1, len(out)):] {
		t := strings.TrimSpace(l)
		if t == "" {
			break
		}
		if mark, _, _ := strings.Cut(t, " "); mark != "" && strings.Trim(mark, resultMark) == "" {
			return "" // This is something it did, with what came of it. It said nothing after it.
		}
	}
	// The lines after the first one are indented to stand under it.
	for i := range out {
		out[i] = strings.TrimPrefix(out[i], "  ")
	}
	return strings.TrimSpace(strings.TrimLeft(strings.TrimSpace(strings.Join(out, "\n")), replyMark))
}

// moreOf counts the lines after the first one that still belong to the question, because it did not fit in one.
func moreOf(question string, lines []string) (more int) {
	bare := func(s string) string {
		return strings.Join(strings.Fields(strings.Trim(strings.TrimSpace(s), boxes)), "")
	}
	start := strings.TrimSuffix(line(question, 40), "…")
	at := strings.Index(lines[0], start)
	if question == "" || at < 0 {
		return 0
	}
	rest, ok := strings.CutPrefix(bare(question), bare(lines[0][at:]))
	for i := 1; ok && rest != "" && i < len(lines); i++ {
		if rest, ok = strings.CutPrefix(rest, bare(lines[i])); ok {
			more = i
		}
	}
	return more
}

// withoutFooter drops what Claude Code writes under a finished answer: how long it took, and how hard it thinks.
func withoutFooter(lines []string) []string {
	for n := 1; n <= len(lines) && n <= 4; n++ { // The first of them may be broken in a narrow pane.
		l := lines[len(lines)-n]
		t := strings.TrimSpace(l)
		switch {
		case n == 1 && t == "",
			n == 1 && len(l)-len(t) >= farRight && strings.ContainsRune(effortMark, []rune(t)[0]),
			strings.HasPrefix(l, doneMark):
			return withoutFooter(lines[:len(lines)-n])
		case t == "" || l[0] != ' ':
			return lines
		}
	}
	return lines
}

// isPrompt reports a line that shows what someone typed to the agent.
func isPrompt(l string) bool {
	t := []rune(strings.TrimSpace(strings.Trim(l, boxes)))
	return len(t) > 2 && isInput(l)
}

// inputBox returns the line where the box for the next prompt starts, or the number of lines.
func inputBox(lines []string) int {
	if i := barBox(lines); i >= 0 {
		return i
	}
	for i := len(lines) - 1; i > 0; i-- {
		above := strings.TrimSpace(lines[i-1])
		framed := above == "" || strings.Trim(above, rules+boxes+" ") == ""
		if framed && isInput(lines[i]) {
			return i - 1
		}
	}
	return len(lines)
}

// barBox finds an input box of the kind that opencode draws: lines behind a thick bar that end with a foot, and
// a line above them that names the model. It returns -1 when there is none.
func barBox(lines []string) int {
	foot := len(lines) - 1
	for foot >= 0 && !strings.HasPrefix(strings.TrimSpace(lines[foot]), "╹▀") {
		foot--
	}
	top := foot
	for top > 0 && strings.HasPrefix(strings.TrimSpace(lines[top-1]), "┃") {
		top--
	}
	if top > 0 && strings.HasPrefix(strings.TrimSpace(lines[top-1]), "▣") {
		top--
	}
	return top
}

// isInput reports a line that starts with a prompt mark, whether or not it shows a hint after it.
func isInput(l string) bool {
	t := []rune(strings.TrimSpace(strings.Trim(l, boxes)))
	return len(t) > 0 && strings.ContainsRune(promptMark, t[0]) && (len(t) == 1 || t[1] == ' ')
}

// Interrupt presses Escape in a window. While the agent asks something that would be an answer, so it refuses then.
func (l *Live) Interrupt(ctx context.Context, window string) error {
	at, err := l.place(window)
	if err != nil {
		return err
	}
	asks := &Fault{Code: "prompt_open", Message: "It is waiting for an answer, and stopping it now would be one."}
	var peek tuios.Peek // The prompt may be younger than the last look.
	err = l.call(ctx, "peek-prompt", tuios.Params{"session": at.session, "window": at.pane}, &peek)
	if l.asking(window) || err == nil && peek.Blocked {
		l.Peek(window)
		return asks
	}
	// It has just been asked, so an older TUIOS may do without the condition.
	err = l.call(ctx, "send-keys", tuios.Params{"session": at.session, "window": at.pane, "keys": "Escape",
		"expect": tuios.Optional(map[string]bool{"no_question": true})}, nil)
	if tuios.Code(err) == "condition_failed" {
		return asks
	}
	return err
}

type keystrokes struct{ window, data string }

const maxKeystrokes = 4 << 10

// Term types raw text into a window. Keys arrive in the order in which they were sent.
func (l *Live) Term(window, data string) error {
	if _, err := l.place(window); err != nil {
		return err
	}
	if data == "" || len(data) > maxKeystrokes {
		return &Fault{Code: "invalid_value", Message: "That is not something to type."}
	}
	select {
	case l.typing <- keystrokes{window, data}:
		return nil
	default:
		return &Fault{Code: "busy", Message: "The terminal does not keep up with the keys."}
	}
}

func (l *Live) typeKeys(ctx context.Context) {
	for {
		var k keystrokes
		select {
		case <-ctx.Done():
			return
		case k = <-l.typing:
		}
		at, err := l.place(k.window)
		if err != nil {
			continue
		}
		if err := l.call(ctx, "send-text", tuios.Params{"session": at.session, "window": at.pane, "text": k.data}, nil); err != nil && ctx.Err() == nil {
			l.emit(NewNotice("warn", "The keys did not reach the terminal. "+AsFault(err).Message))
		}
	}
}
