package world

import (
	"context"
	"slices"
	"strconv"
	"strings"
	"sync/atomic"
	"testing"
	"time"
)

// asked is a keep in which the builder waits for an answer.
type asked struct {
	t *testing.T
	d *daemon
	l *Live
	g *guest
}

func startAsked(t *testing.T, table map[string]any) asked {
	t.Helper()
	all := keep()
	all["list-agents"] = rec{"agents": []rec{{"window_id": "a", "session": "work", "name": "builder", "harness_id": "claude-code", "state": "needs_input", "agent_state_at": 7e9}}}
	for verb, answer := range table {
		all[verb] = answer
	}
	d := startDaemon(t, all)
	l, g := startLive(t, d, newOffice())
	return asked{t, d, l, g}
}

// prompt waits for a prompt that is another one than old.
func (a asked) prompt(old Prompt) Prompt {
	a.t.Helper()
	return hears(a.g, "the prompt", func(p Prompt) bool { return p.Window == "a" && p.Open && p.PromptID != old.PromptID })
}

// until waits until p is what is asked, again.
func (a asked) until(p Prompt) {
	a.t.Helper()
	for deadline := time.Now().Add(10 * time.Second); time.Now().Before(deadline); time.Sleep(10 * time.Millisecond) {
		a.l.out.Lock()
		now := a.l.prompts["a"]
		a.l.out.Unlock()
		if now != nil && now.msg.PromptID == p.PromptID {
			return
		}
		a.l.Peek("a")
	}
	a.t.Fatal("the prompt does not come back")
}

func (a asked) answer(p Prompt, action, value string) error {
	var ack []string
	for _, r := range p.Risk {
		ack = append(ack, r.Rule)
	}
	_, err := a.l.Respond(context.Background(), Response{Window: "a", Action: action, Value: value, PromptID: p.PromptID, RequestID: p.RequestID, RiskAck: ack})
	return err
}

func (a asked) refuses(what, code string, err error, verb string, calls int) {
	a.t.Helper()
	if err == nil || AsFault(err).Code != code {
		a.t.Errorf("%s: %v, not %s", what, err, code)
	}
	if n := len(a.d.of(verb)); n != calls {
		a.t.Errorf("%s: %d calls of %s, not %d", what, n, verb, calls)
	}
}

// What TUIOS holds under one id can become something else. An answer that is on its way then is not one to the new.
func TestAnswerToAHeldPromptThatChanged(t *testing.T) {
	t.Parallel()
	held := func(target string, rules ...string) rec {
		return rec{"request_id": "r", "summary": "approve Bash", "tool": "Bash", "target": target, "options": []string{"once", "always", "deny"}, "always_scope": rules}
	}
	item := func(seq string) rec {
		return rec{"items": []rec{{"id": "i" + seq, "kind": "approval", "session": "work", "window": "a", "request_id": "r"}}}
	}
	a := startAsked(t, map[string]any{"list-attention": item("1"), "get-approval": held("make", "Bash(make:*)"), "reply-approval": rec{"applied": true}})
	one := a.prompt(Prompt{})
	a.d.put("get-approval", held("make install", "Bash(make:*)"))
	a.l.Peek("a")
	two := a.prompt(one)
	if one.RequestID != "r" || two.RequestID != "r" {
		t.Fatalf("%+v %+v", one, two)
	}
	for _, action := range []string{"approve", "approve_always", "deny"} {
		a.refuses(action+" for the old one", "prompt_changed", a.answer(one, action, ""), "reply-approval", 0)
	}
	bare := two
	bare.PromptID = ""
	a.refuses("an answer that names no prompt", "prompt_changed", a.answer(bare, "approve", ""), "reply-approval", 0)
	// TUIOS has changed it, and the bridge has not heard of it yet.
	a.d.put("get-approval", held("make install", "Bash(*)"))
	a.refuses("always, for another scope", "prompt_changed", a.answer(two, "approve_always", ""), "reply-approval", 0)
	a.d.put("get-approval", refusal{Code: "invalid_params", Message: "no such request"})
	a.refuses("one that was answered", "already_settled", a.answer(two, "approve", ""), "reply-approval", 0)
	a.d.put("get-approval", held("make install", "Bash(make:*)"))
	a.until(two)
	if err := a.answer(two, "approve", ""); err != nil || len(a.d.of("reply-approval")) != 1 {
		t.Errorf("the answer to what is there: %v", err)
	}
}

func TestAnswerToADialogThatChanged(t *testing.T) {
	t.Parallel()
	peek := func(id, command string) rec {
		return rec{"blocked": true, "found": true, "answerable": true, "partial": false, "kind": "approval", "prompt_id": id, "lines": []string{command, "Go on?"},
			"options": []rec{{"n": 1, "label": "Yes"}, {"n": 2, "label": "No"}}, "actions": []string{"approve", "deny", "choose", "text"}}
	}
	risky := rec{"items": []rec{{"id": "i", "kind": "approval", "session": "work", "window": "a", "risk": []string{"sudo"}}}}
	a := startAsked(t, map[string]any{"peek-prompt": peek("s1", "make"), "respond": rec{"settled_by": "answer"}})
	one := a.prompt(Prompt{})
	a.d.put("peek-prompt", peek("s2", "make"))
	a.l.Peek("a")
	two := a.prompt(one)
	a.d.put("list-attention", risky)
	a.l.Peek("a")
	three := hears(a.g, "the risk", func(p Prompt) bool { return len(p.Risk) == 1 })
	for _, old := range []Prompt{one, two} {
		for action, value := range map[string]string{"approve": "", "deny": "", "choose": "1", "text": "yes"} {
			a.refuses(action+" for an old one", "prompt_changed", a.answer(old, action, value), "respond", 0)
		}
	}
	unread := three
	unread.Risk = nil
	for action, value := range map[string]string{"approve": "", "choose": "1", "text": "yes"} {
		a.refuses(action+" with a risk that nobody saw", "risk_unacknowledged", a.answer(unread, action, value), "respond", 0)
	}
	if err := a.answer(three, "choose", "1"); err != nil {
		t.Error(err)
	}
	if calls := a.d.of("respond"); len(calls) != 1 || calls[0]["prompt_id"] != "s2" {
		t.Errorf("TUIOS has to hear of its own id: %v", calls)
	}
	// It cannot tell which one it is, and would press the key in any.
	a.d.put("peek-prompt", peek("", "make"))
	a.l.Peek("a")
	four := hears(a.g, "one without an id", func(p Prompt) bool {
		return p.Open && p.PromptID != one.PromptID && p.PromptID != two.PromptID && p.PromptID != three.PromptID
	})
	a.refuses("a prompt without an id", "cannot_answer", a.answer(four, "approve", ""), "respond", 1)
}

func TestAnswerToAQuestionThatChanged(t *testing.T) {
	t.Parallel()
	ask := func(options ...string) rec {
		return rec{"items": []rec{{"id": "i", "kind": "ask", "session": "work", "window": "a", "request_id": "q", "summary": "Which?", "options": options}}}
	}
	a := startAsked(t, map[string]any{"list-attention": ask("keep it", "delete it"), "answer-ask": rec{"applied": true}})
	one := a.prompt(Prompt{})
	a.d.put("list-attention", ask("delete it", "keep it"))
	a.l.Peek("a")
	two := a.prompt(one)
	a.refuses("the first of the old ones", "prompt_changed", a.answer(one, "choose", "1"), "answer-ask", 0)
	if err := a.answer(two, "choose", "2"); err != nil || a.d.of("answer-ask")[0]["answer"] != "keep it" {
		t.Errorf("%v %v", err, a.d.of("answer-ask"))
	}
}

// What is not whole can be turned down, and nothing else, whatever TUIOS says that it takes.
func TestPromptThatIsNotWholeIsOnlyTurnedDown(t *testing.T) {
	t.Parallel()
	peek := func(partial any) rec {
		out := rec{"blocked": true, "found": true, "answerable": true, "kind": "approval", "prompt_id": "s", "lines": []string{"   echo 9", " Go on?", " ❯ 1. Yes", "   2. No"},
			"options": []rec{{"n": 1, "label": "Yes"}, {"n": 2, "label": "No"}}, "actions": []string{"approve", "deny", "choose"}}
		if partial != nil {
			out["partial"] = partial
		}
		return out
	}
	a := startAsked(t, map[string]any{"peek-prompt": peek(true), "respond": rec{}, "capture-pane": rec{"content": "   echo 8\n   echo 9\n Go on?\n ❯ 1. Yes\n   2. No\n"}})
	one := a.prompt(Prompt{})
	for action, value := range map[string]string{"approve": "", "choose": "1"} {
		a.refuses(action, "cannot_answer", a.answer(one, action, value), "respond", 0)
	}
	if one.CanAnswer || one.WhyNot != unsure || a.answer(one, "deny", "") != nil || len(a.d.of("respond")) != 1 {
		t.Errorf("%+v", one)
	}
	// An older TUIOS does not say it. Then the screen has to show where the dialog begins.
	a = startAsked(t, map[string]any{"peek-prompt": peek(nil), "capture-pane": rec{"content": "   echo 8\n   echo 9\n Go on?\n ❯ 1. Yes\n   2. No\n"}})
	if one = a.prompt(Prompt{}); one.CanAnswer || one.WhyNot != unsure {
		t.Errorf("without its top: %+v", one)
	}
	a.d.put("capture-pane", rec{"content": "────────────────────────\n Bash command\n   echo 8\n   echo 9\n Go on?\n ❯ 1. Yes\n   2. No\n"})
	a.l.Peek("a")
	if two := a.prompt(one); !two.CanAnswer || len(two.Lines) != 6 || two.Lines[1] != "   echo 8" {
		t.Errorf("with its top: %+v", two)
	}
}

// An agent can call its dialog a question. When that has a yes, it is an approval all the same.
func TestAnApprovalIsNotMadeAQuestion(t *testing.T) {
	t.Parallel()
	for label, want := range map[string]string{"Yes, and auto-accept edits": "approval", "Wrap it": "question"} {
		a := startAsked(t, map[string]any{
			"list-agents": rec{"agents": []rec{{"window_id": "a", "session": "work", "name": "builder", "harness_id": "claude-code", "state": "needs_input", "blocked_by": "question"}}},
			"peek-prompt": rec{"blocked": true, "found": true, "answerable": true, "partial": false, "kind": "approval", "prompt_id": "s", "lines": []string{"Go on?", "1. " + label},
				"options": []rec{{"n": 1, "label": label}}, "actions": []string{"choose"}},
		})
		if p := a.prompt(Prompt{}); p.Kind != want {
			t.Errorf("%s: %s", label, p.Kind)
		}
	}
}

// Escape would be an answer to a question.
func TestInterruptIsNoAnswer(t *testing.T) {
	t.Parallel()
	free := rec{"blocked": false}
	table := keep()
	table["peek-prompt"], table["send-keys"] = free, rec{}
	d := startDaemon(t, table)
	l, g := startLive(t, d, newOffice())
	a := asked{t, d, l, g}
	hears(g, "the room", func(w World) bool { return len(w.Sessions) == 1 })
	if err := l.Interrupt(context.Background(), "a"); err != nil || len(d.of("send-keys")) != 1 {
		t.Fatalf("%v", err)
	}
	// The question is so new that the bridge has not heard of it.
	d.put("peek-prompt", rec{"blocked": true})
	a.refuses("a question", "prompt_open", l.Interrupt(context.Background(), "a"), "send-keys", 1)
	// It comes between the look and the key.
	d.put("peek-prompt", free)
	d.put("send-keys", refusal{Code: "condition_failed", Message: "the agent asks a question now"})
	a.refuses("a question that comes now", "prompt_open", l.Interrupt(context.Background(), "a"), "send-keys", 2)
	// An older TUIOS does not know the condition.
	d.put("send-keys", func(p rec) any {
		if _, there := p["expect"]; there {
			return refusal{Code: "invalid_params", Message: "verb send-keys has no parameter expect", Hint: rec{"param": "expect"}}
		}
		return rec{}
	})
	if err := l.Interrupt(context.Background(), "a"); err != nil {
		t.Error(err)
	}
	if calls := d.of("send-keys"); calls[len(calls)-1]["keys"] != "Escape" {
		t.Errorf("%v", calls)
	}
}

// An older TUIOS knows a dialog by its last lines alone. What stands above them can change while the answer is on its way.
func TestAnswerToADialogWithAnotherTop(t *testing.T) {
	t.Parallel()
	menu := []string{"   echo 1", "   echo 2", "   echo 3", "   echo 4", "   echo 5", " Go on?", " ❯ 1. Yes", "   2. No"}
	screen := func(first string) rec {
		return rec{"content": "────────────────────────\n Bash command\n   " + first + "\n" + strings.Join(menu, "\n") + "\n"}
	}
	peek := rec{"blocked": true, "found": true, "answerable": true, "kind": "approval", "prompt_id": "s", "state_at": 7, "lines": menu,
		"options": []rec{{"n": 1, "label": "Yes"}, {"n": 2, "label": "No"}}, "actions": []string{"approve", "deny", "choose"}}
	a := startAsked(t, map[string]any{"peek-prompt": peek, "capture-pane": screen("make"), "respond": rec{}})
	one := a.prompt(Prompt{})
	if !one.CanAnswer || !slices.Contains(one.Lines, "   make") {
		t.Fatalf("%+v", one)
	}
	a.d.put("capture-pane", screen("sudo make install"))
	for action, value := range map[string]string{"approve": "", "choose": "1"} {
		a.refuses(action+" for another command", "prompt_changed", a.answer(one, action, value), "respond", 0)
	}
	a.d.put("capture-pane", screen("make"))
	a.until(one)
	if err := a.answer(one, "approve", ""); err != nil || len(a.d.of("respond")) != 1 {
		t.Errorf("the answer to what is there: %v", err)
	}
}

// Gemini CLI and Qwen Code turn a wheel under their dialogs. That makes no other prompt of it, also where TUIOS takes it for one.
func TestWheelUnderADialog(t *testing.T) {
	t.Parallel()
	box := []string{"╭────────────────────────╮", "│ ?  Shell make", "│ ⠏ echo", "│ ● 1. Yes, allow once", "│   2. No (esc)", "╰────────────────────────╯"}
	for _, older := range []bool{false, true} {
		var turn atomic.Int64
		rows := func() []string {
			return append(slices.Clone(box), string([]rune("⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏")[turn.Add(1)%10])+" Waiting for user confirmation...", "", " ~/work    no sandbox")
		}
		peek := func(since int) func(rec) any {
			return func(rec) any {
				p := rec{"blocked": true, "found": true, "answerable": true, "kind": "approval", "state_at": since, "lines": rows()[2:],
					"options": []rec{{"n": 1, "label": "Yes, allow once"}, {"n": 2, "label": "No (esc)"}}, "actions": []string{"approve", "deny"}}
				if p["prompt_id"] = "s" + strconv.FormatInt(turn.Load(), 10); !older {
					p["partial"] = false
				}
				return p
			}
		}
		tries := 0
		a := startAsked(t, map[string]any{"peek-prompt": peek(7), "capture-pane": func(rec) any { return rec{"content": strings.Join(rows(), "\n")} },
			"respond": func(rec) any {
				if tries++; tries == 1 {
					return refusal{Code: "prompt_changed", Message: "nothing was pressed"} // The wheel was faster.
				}
				return rec{}
			}})
		one := a.prompt(Prompt{})
		if !one.CanAnswer || !strings.Contains(strings.Join(one.Lines, "\n"), "⠏ echo") {
			t.Fatalf("older %v: %+v", older, one)
		}
		for range 3 {
			before := len(a.d.of("peek-prompt"))
			a.l.Peek("a")
			for deadline := time.Now().Add(10 * time.Second); len(a.d.of("peek-prompt")) == before && time.Now().Before(deadline); {
				time.Sleep(5 * time.Millisecond)
			}
		}
		a.until(one)
		if err := a.answer(one, "approve", ""); err != nil {
			t.Errorf("older %v: %v", older, err)
		}
		a.g.mu.Lock()
		for _, m := range a.g.in {
			if p, is := m.(Prompt); is && p.PromptID != one.PromptID {
				t.Errorf("older %v: another prompt: %q", older, p.Lines)
				break
			}
		}
		a.g.mu.Unlock()
		// The agent asks the same once more. That is another prompt.
		a.d.put("peek-prompt", peek(8))
		a.refuses("the one before", "prompt_changed", a.answer(one, "approve", ""), "respond", 2)
	}
}
