package world

import (
	"cmp"
	"context"
	"fmt"
	"maps"
	"reflect"
	"slices"
	"strconv"
	"strings"
	"time"
	"unicode/utf8"

	"quarterlife/internal/tuios"
)

const (
	reviewLines = 160 // The longest plan or change that the game shows whole.
	reviewWidth = 100
	maxDeny     = 500

	notHuman = "Quarter-Life runs inside a TUIOS pane, so TUIOS does not take its answers as yours. " +
		"Start it from a terminal of its own, or answer in TUIOS."
	unsure = "TUIOS cannot tell whether this is the whole prompt. Look at the screen before you answer."
)

// openPrompt is what an agent waits on, with what an answer to it needs.
type openPrompt struct {
	msg Prompt
	at  desk
	// At most one of the two is set. Without either, the prompt is on the screen of the pane.
	held *tuios.Approval
	ask  *tuios.Attention
}

// riskWhy says what the rules that tuios ships guard against. The Inbox gives only their names.
var riskWhy = map[string]string{
	"recursive delete": "deletes a tree of files without asking", "force push": "can overwrite commits on the remote",
	"hard reset": "throws away uncommitted changes", "clean": "deletes untracked files",
	"discard changes": "throws away changes in the working tree", "pipe to shell": "runs a downloaded script",
	"sudo": "runs as root", "disk": "writes to a disk device or makes a file system",
	"wide permissions": "opens up permissions across a tree", "database": "drops or empties database tables",
	"infrastructure":       "changes deployed infrastructure or publishes a package",
	"outside the worktree": "writes outside the pane's worktree",
	"cut short":            "the line does not show the whole call, so a risky part may be hidden",
}

var promptKinds = []string{"approval", "question", "plan", "auth"}

// promptItems are the kinds of Inbox items that stand for something to answer in a pane.
var promptItems = []string{"approval", "plan", "ask", "question"}

func (l *Live) asking(window string) bool {
	l.out.Lock()
	defer l.out.Unlock()
	return l.prompts[window] != nil
}

func (l *Live) openPrompts() []string {
	l.out.Lock()
	defer l.out.Unlock()
	return slices.Collect(maps.Keys(l.prompts))
}

// refreshPrompts looks again at the prompts that can have changed.
func (l *Live) refreshPrompts(ctx context.Context, d dirty) error {
	due := map[string]bool{}
	for id, force := range d.prompts {
		due[id] = force
	}
	if d.everything || d.inbox {
		var out struct {
			Items []tuios.Attention `json:"items"`
		}
		err := l.call(ctx, "list-attention", tuios.Params{"kinds": promptItems, "host": "local"}, &out)
		if err != nil && tuios.Code(err) == "" {
			return err
		}
		l.refused("list-attention", err)
		items := map[string][]tuios.Attention{}
		for _, it := range out.Items {
			if id := l.gameID(it.Window); it.Host == "" && id != "" && !l.keeper.OwnWindow(id) {
				items[id] = append(items[id], it)
			}
		}
		for id, now := range items {
			if !reflect.DeepEqual(now, l.items[id]) {
				due[id] = due[id]
			}
		}
		for id := range l.items {
			if _, still := items[id]; !still {
				due[id] = due[id]
			}
		}
		l.items = items
	}
	if d.everything {
		for pane, a := range l.facts.agents {
			id := l.gameID(pane)
			if a.State == "needs_input" || l.asking(id) {
				due[id] = due[id]
			}
		}
	}
	for _, id := range l.openPrompts() {
		if l.facts.sessionOf(l.paneID(id)) == "" {
			due[id] = true
		}
	}
	for id, force := range due {
		if l.keeper.OwnWindow(id) {
			continue // A desk that the manager left.
		}
		// A pane that draws all the time must not be read all the time.
		if wait := promptRepeek - time.Since(l.peeked[id]); wait > 0 && !force {
			time.AfterFunc(wait, func() { l.mark(func(d *dirty) { d.prompts[id] = d.prompts[id] }) })
			continue
		}
		if err := l.refreshPrompt(ctx, id, force); err != nil {
			return err
		}
	}
	return nil
}

func (l *Live) refreshPrompt(ctx context.Context, window string, force bool) error {
	p, err := l.readPrompt(ctx, window)
	if err != nil {
		return err
	}
	if p != nil {
		p.msg.Summary = shortPath(p.msg.Summary, l.facts.cwdOf(l.paneID(window)))
	}
	l.out.Lock()
	defer l.out.Unlock()
	l.peeked[window] = time.Now()
	old := l.prompts[window]
	if p == nil {
		delete(l.prompts, window)
		if l.facts.sessionOf(l.paneID(window)) == "" {
			delete(l.peeked, window)
		}
		if old != nil || force {
			l.emitLocked(closedPrompt(window))
		}
		return nil
	}
	l.prompts[window] = p
	if force || old == nil || !reflect.DeepEqual(old.msg, p.msg) {
		l.emitLocked(p.msg)
	}
	return nil
}

// shortPath names files as seen from the folder that the agent works in. The lines of a prompt keep the whole path.
func shortPath(s, cwd string) string {
	if len(cwd) < 2 {
		return s
	}
	return strings.ReplaceAll(s, strings.TrimSuffix(cwd, "/")+"/", "")
}

func closedPrompt(window string) Prompt {
	return Prompt{Type: "prompt", Window: window, Lines: []string{}, Options: []Option{}, Actions: []string{}, Risk: []Risk{}}
}

// readPrompt returns what the agent in a window waits on, or nil. What a hook holds or an agent asked
// through tuios comes before what the screen shows, because that is where the answer has to go.
func (l *Live) readPrompt(ctx context.Context, window string) (*openPrompt, error) {
	at := desk{Window: Window{ID: window}, pane: l.paneID(window)}
	if at.session = l.facts.sessionOf(at.pane); at.session == "" {
		return nil, nil
	}
	human := l.human()
	// The Inbox and the agent say what it is about. The screen often says only "Do you want to proceed?".
	agent := l.facts.agents[at.pane]
	summary := agent.Message
	var risk []Risk
	for _, it := range l.items[window] {
		summary = cmp.Or(it.Summary, summary)
		for _, r := range it.Risk {
			risk = append(risk, Risk{Rule: line(r, maxName), Why: cmp.Or(riskWhy[r], "matches the rule "+line(r, maxName)+" in your config")})
		}
		if it.RequestID == "" {
			continue
		}
		if it.Kind == "ask" {
			return askPrompt(at, it, human), nil
		}
		var held tuios.Approval
		err := l.call(ctx, "get-approval", tuios.Params{"request_id": it.RequestID}, &held)
		if err == nil {
			return heldPrompt(at, held, human), nil
		}
		if tuios.Code(err) == "" {
			return nil, err
		}
		if tuios.Code(err) != "invalid_params" { // That one says that it was answered in between.
			l.refused("get-approval", err)
		}
	}
	var peek tuios.Peek
	err := l.call(ctx, "peek-prompt", tuios.Params{"session": at.session, "window": at.pane}, &peek)
	if tuios.Code(err) != "" {
		l.refused("peek-prompt", err)
		return nil, nil
	}
	if err != nil || !peek.Blocked {
		return nil, err
	}
	p := screenPrompt(at, peek, risk, human)
	p.msg.Summary = cmp.Or(line(summary, maxMessage), p.msg.Summary)
	if slices.Contains(promptKinds, agent.BlockedBy) {
		p.msg.Kind = agent.BlockedBy
	}
	return p, nil
}

func (l *Live) human() bool {
	l.out.Lock()
	defer l.out.Unlock()
	return l.status.Human
}

func newPrompt(at desk, kind, summary string, human bool) *openPrompt {
	p := &openPrompt{at: at, msg: closedPrompt(at.ID)}
	p.msg.Open, p.msg.Kind, p.msg.Summary = true, kind, line(summary, maxMessage)
	p.msg.CanAnswer = human
	if !human {
		p.msg.WhyNot = notHuman
	}
	return p
}

func screenPrompt(at desk, peek tuios.Peek, risk []Risk, human bool) *openPrompt {
	kind := peek.Kind
	if !slices.Contains(promptKinds, kind) {
		kind = "question"
	}
	p := newPrompt(at, kind, peek.Message, human)
	p.msg.PromptID = peek.PromptID
	lines, whole := wrapReview(strings.Join(peek.Lines, "\n"), 2*reviewWidth)
	if len(peek.Lines) > 0 {
		p.msg.Lines = append(p.msg.Lines, lines...)
	}
	for _, o := range peek.Options {
		p.msg.Options = append(p.msg.Options, Option{N: o.N, Label: line(o.Label, maxMessage)})
	}
	p.msg.Actions = append(p.msg.Actions, peek.Actions...)
	if risk != nil {
		p.msg.Risk = risk
	}
	switch {
	case !human:
	case !peek.Answerable:
		p.msg.CanAnswer = false
		p.msg.WhyNot = "TUIOS does not know how to answer this prompt. Type into the terminal."
		if peek.Found { // Otherwise the reason is that it knows no such prompt, in words for who writes the rules.
			p.msg.WhyNot = cmp.Or(line(peek.Reason, maxMessage), p.msg.WhyNot)
		}
	case partial(peek):
		p.msg.WhyNot = unsure
	}
	if !whole {
		p.onlyDeny("question")
	}
	return p
}

// partial says that the prompt may be more than its lines show. An older TUIOS says so only when its message
// does not fit, and by lines of the length at which it cuts them.
func partial(peek tuios.Peek) bool {
	if peek.Partial != nil {
		return *peek.Partial
	}
	return strings.HasSuffix(peek.Message, "(not all shown)") ||
		slices.ContainsFunc(peek.Lines, func(s string) bool { return utf8.RuneCountInString(s) >= 400 })
}

func askPrompt(at desk, it tuios.Attention, human bool) *openPrompt {
	p := newPrompt(at, "question", it.Summary, human)
	p.ask = &it
	p.msg.RequestID = it.RequestID
	p.msg.Lines = append(p.msg.Lines, p.msg.Summary)
	for i, o := range it.Options {
		p.msg.Options = append(p.msg.Options, Option{N: i + 1, Label: line(o, maxMessage)})
	}
	p.msg.Actions = append(p.msg.Actions, "choose")
	return p
}

func heldPrompt(at desk, held tuios.Approval, human bool) *openPrompt {
	kind := "approval"
	if held.Kind == "plan" {
		kind = "plan"
	}
	p := newPrompt(at, kind, held.Summary, human)
	p.held = &held
	p.msg.RequestID = held.RequestID
	for _, r := range held.Risk {
		p.msg.Risk = append(p.msg.Risk, Risk{Rule: line(r.Rule, maxName), Why: line(r.Why, maxMessage)})
	}
	for _, o := range []struct{ decision, action string }{{"once", "approve"}, {"always", "approve_always"}, {"deny", "deny"}} {
		if slices.Contains(held.Options, o.decision) {
			p.msg.Actions = append(p.msg.Actions, o.action)
		}
	}
	body, what := review(held)
	lines, whole := wrapReview(body, reviewWidth)
	p.msg.Lines = append(p.msg.Lines, lines...)
	if len(held.AlwaysScope) > 0 && slices.Contains(p.msg.Actions, "approve_always") {
		p.msg.Lines = append(p.msg.Lines, "", "Always allow covers: "+line(strings.Join(held.AlwaysScope, ", "), maxMessage))
	}
	if !whole {
		p.onlyDeny(what)
	}
	return p
}

// onlyDeny is for a prompt that the game cannot show whole. Nobody can allow what they were not shown, but
// turning it down stays possible.
func (p *openPrompt) onlyDeny(what string) {
	if p.msg.CanAnswer {
		p.msg.WhyNot = "This " + what + " cannot be shown whole here. Review it in TUIOS."
	}
	p.msg.CanAnswer = false
	p.msg.Actions = slices.DeleteFunc(p.msg.Actions, func(a string) bool { return a != "deny" })
}

// review returns the text that has to be read before held can be allowed, and what to call it.
func review(held tuios.Approval) (body, what string) {
	switch {
	case held.Kind == "plan":
		return held.Plan, "plan"
	case held.Edit != nil:
		var b strings.Builder
		fmt.Fprintf(&b, "%s %s", held.Edit.Tool, held.Edit.Path)
		for _, h := range held.Edit.Hunks {
			b.WriteString("\n")
			if h.ReplaceAll {
				b.WriteString("\n(everywhere in the file)")
			}
			for _, side := range []struct{ mark, text string }{{"- ", h.Old}, {"+ ", h.New}} {
				if side.text == "" {
					continue
				}
				for l := range strings.SplitSeq(strings.TrimSuffix(side.text, "\n"), "\n") {
					b.WriteString("\n" + side.mark + l)
				}
			}
		}
		return b.String(), "change"
	case held.Target != "":
		return strings.TrimSpace(held.Tool + " " + held.Target), "command"
	}
	return held.Summary, "request"
}

// wrapReview breaks text into the lines of a page. whole is false when some of it would not be seen.
func wrapReview(text string, width int) (lines []string, whole bool) {
	whole = !hidesText(text)
	for l := range strings.SplitSeq(text, "\n") {
		l = row(l, len(l)+1)
		runes := []rune(l)
		for len(runes) > width {
			lines = append(lines, string(runes[:width]))
			runes = runes[width:]
		}
		lines = append(lines, string(runes))
	}
	if len(lines) > reviewLines {
		return append(lines[:reviewLines], "…"), false
	}
	return lines, whole
}

// Peek sends the prompt of a window again, or says that there is none.
func (l *Live) Peek(window string) {
	l.mark(func(d *dirty) { d.prompts[window], d.inbox = true, true })
}

// Response is the person's answer to a prompt.
type Response struct {
	Window    string
	Action    string
	Value     string
	PromptID  string
	RequestID string
	RiskAck   []string
}

var approving = []string{"approve", "approve_always"}

// Respond answers the prompt that the game showed. It refuses when another one is open by now.
func (l *Live) Respond(ctx context.Context, r Response) (map[string]any, error) {
	defer l.Peek(r.Window)
	l.out.Lock()
	p, human := l.prompts[r.Window], l.status.Human
	l.out.Unlock()
	switch {
	case !human:
		return nil, &Fault{Code: "not_human", Message: notHuman}
	case p == nil:
		return nil, &Fault{Code: "no_prompt", Message: "Nobody waits for an answer there any more."}
	case r.PromptID != p.msg.PromptID, r.RequestID != p.msg.RequestID:
		return nil, &Fault{Code: "prompt_changed", Message: "The question changed. Read the new one first."}
	case !p.msg.CanAnswer && r.Action != "deny":
		return nil, &Fault{Code: "cannot_answer", Message: p.msg.WhyNot}
	case !slices.Contains(p.msg.Actions, r.Action):
		return nil, &Fault{Code: "invalid_action", Message: "This prompt does not take the answer " + strconv.Quote(line(r.Action, 32)) + "."}
	}
	if slices.Contains(approving, r.Action) {
		if missing := unseen(p.msg.Risk, r.RiskAck); len(missing) > 0 {
			return nil, &Fault{Code: "risk_unacknowledged", Message: "Confirm the risk first: " + strings.Join(missing, ", ") + "."}
		}
	}
	switch {
	case p.held != nil:
		return l.answerHeld(ctx, p, r)
	case p.ask != nil:
		return l.answerAsk(ctx, p, r)
	}
	return l.answerScreen(ctx, p, r)
}

func unseen(risk []Risk, ack []string) []string {
	var out []string
	for _, r := range risk {
		if !slices.Contains(ack, r.Rule) {
			out = append(out, r.Rule)
		}
	}
	return out
}

func (l *Live) answerScreen(ctx context.Context, p *openPrompt, r Response) (map[string]any, error) {
	params := tuios.Params{"session": p.at.session, "window": p.at.pane, "action": r.Action, "prompt_id": r.PromptID,
		"human_nonce": l.link.Nonce(), "timeout": 4000}
	if r.Value != "" {
		params["value"] = r.Value
	}
	if len(r.RiskAck) > 0 {
		params["risk_ack"] = r.RiskAck
	}
	var out struct {
		SettledBy string `json:"settled_by"`
		State     string `json:"state"`
	}
	if err := l.call(ctx, "respond", params, &out); err != nil {
		return nil, err
	}
	return map[string]any{"settled_by": out.SettledBy, "state": out.State}, nil
}

func (l *Live) answerAsk(ctx context.Context, p *openPrompt, r Response) (map[string]any, error) {
	n, err := strconv.Atoi(strings.TrimSpace(r.Value))
	if err != nil || n < 1 || n > len(p.ask.Options) {
		return nil, &Fault{Code: "invalid_value", Message: "Pick one of the numbered answers."}
	}
	return l.settleRequest(ctx, "answer-ask", tuios.Params{
		"request_id": p.ask.RequestID, "answer": p.ask.Options[n-1], "question": p.ask.Summary, "human_nonce": l.link.Nonce(),
	})
}

func (l *Live) answerHeld(ctx context.Context, p *openPrompt, r Response) (map[string]any, error) {
	params := tuios.Params{"request_id": p.held.RequestID, "human_nonce": l.link.Nonce(), "summary": p.held.Summary}
	switch r.Action {
	case "deny":
		params["decision"] = "deny"
		if p.held.DenyMessage && r.Value != "" {
			params["message"] = line(r.Value, maxDeny/4)
		}
	case "approve", "approve_always":
		params["decision"] = map[string]string{"approve": "once", "approve_always": "always"}[r.Action]
		if len(r.RiskAck) > 0 {
			params["risk_ack"] = r.RiskAck
		}
		if p.held.EditSHA != "" {
			params["edit_sha"] = p.held.EditSHA
		}
	}
	// The digests name the text that the game was given, not the one that is held now.
	if p.held.PlanSHA != "" {
		params["plan_sha"] = p.held.PlanSHA
	}
	return l.settleRequest(ctx, "reply-approval", params)
}

// settleRequest answers something that tuios holds, and says so when the answer did not count.
func (l *Live) settleRequest(ctx context.Context, verb string, params tuios.Params) (map[string]any, error) {
	var out struct {
		Applied bool   `json:"applied"`
		Reason  string `json:"reason"`
	}
	if err := l.call(ctx, verb, params, &out); err != nil {
		return nil, err
	}
	if out.Applied {
		return map[string]any{"settled_by": "answer"}, nil
	}
	if out.Reason == "changed" {
		return nil, &Fault{Code: "prompt_changed", Message: "The question changed. Read the new one first."}
	}
	return nil, &Fault{Code: "already_settled", Message: "It was already answered somewhere else."}
}
