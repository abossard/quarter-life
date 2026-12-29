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
	out, err := l.queuePrompt(ctx, at.session, at.pane, text)
	if err != nil {
		return nil, err
	}
	f := &follow{l: l, reqID: reqID, at: at, id: out.ID, text: text}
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
	var out tuios.ReadAgent
	err := f.l.call(ctx, "read-agent", tuios.Params{"session": f.at.session, "window": f.at.pane, "answer_to": f.id}, &out)
	switch tuios.Code(err) {
	case "":
	case "window_not_found", "session_not_found":
		f.tell(StatusFailed, "The agent is gone.")
		return true
	case "no_transcript", "unsupported_harness":
		return f.stepScreen(ctx)
	default:
		f.tell(StatusFailed, "TUIOS lost track of what you said. Look at the agent's screen.")
		return true
	}
	if err != nil || out.Prompt == nil {
		return false // The daemon is away. It keeps the prompt.
	}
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
			return f.stepScreen(ctx)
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
		return f.stepScreen(ctx)
	}
	return false
}

// stepScreen is for an agent whose conversation tuios cannot read: once it rests, its screen has the answer.
func (f *follow) stepScreen(ctx context.Context) (over bool) {
	at, err := f.l.place(f.at.ID)
	if err != nil || at.Agent == nil {
		f.tell(StatusFailed, "The agent is gone.")
		return true
	}
	switch at.Agent.State {
	case "needs_input":
		f.tell(StatusWorking, "The agent asks you something first.")
		return false
	case "idle", "done":
		// It may start on something else soon, so look as soon as it has rested.
		if left := restFor - time.Since(time.UnixMilli(at.Agent.StateSince)); left > 0 {
			f.next = left
			return false
		}
	case "errored", "limit_reached":
		f.tell(StatusFailed, "The agent stopped before it answered.")
		return true
	default:
		f.tell(StatusWorking, "")
		return false
	}
	text, err := f.l.screenAnswer(ctx, f.at, f.text)
	if err != nil {
		return false
	}
	if text == "" {
		f.tell(StatusAnswered, "The answer is on its screen.")
		return true
	}
	f.answer(text)
	return true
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
	var out tuios.ReadAgent
	err = l.call(ctx, "read-agent", tuios.Params{"session": at.session, "window": at.pane}, &out)
	if err != nil && tuios.Code(err) == "" {
		return err
	}
	var question, text string
	if n := len(out.Turns); err == nil && n > 0 {
		question, text = block(out.Turns[n-1].Question, maxMail), block(out.Turns[n-1].Answer, maxMail)
	}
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
	from := -1
	needle := strings.TrimSpace(line(question, 40))
	needle = strings.TrimSuffix(needle, "…")
	for i, l := range lines {
		if needle != "" && strings.Contains(l, needle) || needle == "" && isPrompt(l) {
			from = i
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
	var out []string
	for _, l := range lines[from+1:] {
		l = strings.Trim(l, boxes)
		if t := strings.TrimSpace(l); t != "" && strings.Trim(t, rules) == "" {
			continue
		}
		out = append(out, strings.TrimRight(l, " "))
	}
	// What it did comes first and what it says last, each with a mark in front.
	for i := len(out) - 1; i > 0; i-- {
		if t := strings.TrimSpace(out[i]); t != "" && strings.ContainsRune(replyMark, []rune(t)[0]) {
			out = out[i:]
			break
		}
	}
	// The lines after the first one are indented to stand under it.
	for i := range out {
		out[i] = strings.TrimPrefix(out[i], "  ")
	}
	return strings.TrimSpace(strings.TrimLeft(strings.TrimSpace(strings.Join(out, "\n")), replyMark))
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

// Interrupt presses Escape in a window.
func (l *Live) Interrupt(ctx context.Context, window string) error {
	at, err := l.place(window)
	if err != nil {
		return err
	}
	return l.call(ctx, "send-keys", tuios.Params{"session": at.session, "window": at.pane, "keys": "Escape"}, nil)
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
