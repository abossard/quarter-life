package demo

import (
	"context"
	"os"
	"path/filepath"
	"strings"
	"time"

	"quarterlife/internal/tuios"
)

// The outcomes of a dialog that are not the number of an option.
const (
	declined = -1
	typedOwn = -2
)

const nobody = "Nobody answered, so I leave it for now."

// decide shows a dialog until someone answers it: a key in the pane, or held, which tells what the person
// answered through tuios. It returns the number of an option from 0, or what they typed.
func (a *actor) decide(d dialog, held <-chan int) (option int, text string, err error) {
	a.dialog, a.picked, a.draft = &d, 0, ""
	defer func() {
		a.dialog, a.draft = nil, ""
		if err == nil {
			a.report("working", "Going on", "", nil)
		}
		a.show()
	}()
	late := time.NewTimer(a.pace(patience))
	defer late.Stop()
	for {
		a.show()
		select {
		case <-late.C:
			a.print("  " + paint(grey, "⎿ "+nobody))
			return declined, "", nil
		case option, open := <-held:
			if !open {
				held = nil // tuios does not hold it, so the pane asks alone.
				continue
			}
			return option, "", nil
		case k, open := <-a.keys:
			if !open {
				return declined, "", errClosed
			}
			if option, text, done := a.dialogKey(d, k); done {
				return option, text, nil
			}
		}
	}
}

func (a *actor) dialogKey(d dialog, k key) (option int, text string, done bool) {
	switch k.name {
	case "esc":
		return declined, "", true
	case "enter":
		if a.picked < len(d.options) {
			return a.picked, "", true
		}
		text := strings.TrimSpace(a.draft)
		return typedOwn, text, text != ""
	case "up", "down":
		n := len(d.options)
		if d.free {
			n++
		}
		if k.name == "up" {
			a.picked = (a.picked + n - 1) % n
		} else {
			a.picked = (a.picked + 1) % n
		}
		return 0, "", false
	case "backspace":
		if r := []rune(a.draft); len(r) > 0 {
			a.draft = string(r[:len(r)-1])
		}
		return 0, "", false
	}
	if a.picked == len(d.options) { // The line for an answer of their own.
		a.draft += k.text
		return 0, "", false
	}
	if len(k.text) != 1 {
		return 0, "", false
	}
	n := int(k.text[0]) - '1'
	switch {
	case n >= 0 && n < len(d.options):
		return n, "", true
	case n == len(d.options) && d.free:
		a.picked = n
	case !d.free:
		// The shortcuts that some of the programs have for the first two answers.
		if i := strings.IndexByte("ya", k.text[0]|0x20); i >= 0 {
			return i, "", true
		}
	}
	return 0, "", false
}

// allowed turns the outcome of a yes-or-no dialog, whose last option is no, into an answer.
func (a *actor) allowed(d dialog, option int) bool {
	yes := option >= 0 && option < len(d.options)-1
	if yes {
		a.print("  " + paint(green, "⎿ Allowed"))
	} else {
		a.print("  " + paint(red, "⎿ Not allowed"))
	}
	return yes
}

func (a *actor) askCommand(command, why string) (bool, error) {
	first := strings.Join(strings.Fields(command)[:min(2, len(strings.Fields(command)))], " ")
	var d dialog
	switch a.who.harness {
	case "codex":
		d = dialog{ask: "Would you like to run the following command?", body: []string{"$ " + command, "", why},
			options: []string{"Yes, proceed (y)", "Yes, and don't ask again for this command (a)", "No, and tell Codex what to do differently (esc)"}}
	case "gemini-cli":
		d = dialog{title: "?  Shell " + command, body: []string{why}, ask: "Allow execution of: '" + first + "'?",
			options: []string{"Yes, allow once", "Yes, allow always for " + first, "No, suggest changes (esc)"}}
	default:
		d = dialog{title: "Bash command", body: []string{command, why}, ask: "Do you want to proceed?",
			options: []string{"Yes", "Yes, and don't ask again for " + first + " commands in this project", "No, and tell Claude what to do differently (esc)"}}
	}
	a.print("", a.toolLine("Bash", command, amber))
	a.report("needs_input", "approve Bash: "+command, "approval", tuios.Params{"event": "tool", "tool": "Bash", "target": command})
	option, _, err := a.decide(d, nil)
	return err == nil && a.allowed(d, option), err
}

func (a *actor) askEdit(path, old, new string) error {
	d := dialog{title: "Edit file", ask: "Do you want to make this edit to " + filepath.Base(path) + "?",
		options: []string{"Yes", "Yes, allow all edits during this session (shift+tab)", "No, and tell Claude what to do differently (esc)"}}
	d.body = append(d.body, path, "")
	var diff []string
	for _, side := range []struct{ mark, text string }{{"- ", old}, {"+ ", new}} {
		for l := range strings.SplitSeq(strings.TrimSuffix(side.text, "\n"), "\n") {
			if l != "" {
				diff = append(diff, side.mark+l)
			}
		}
	}
	d.body = append(d.body, diff...)
	full := path // tuios holds an edit only when its path is whole.
	if cwd, err := os.Getwd(); err == nil {
		full = filepath.Join(cwd, path)
	}
	a.print("", a.toolLine("Update", path, amber))
	a.report("needs_input", "approve Edit: "+full, "approval", tuios.Params{"event": "tool", "tool": "Edit", "target": full})
	held, release := a.hold(tuios.Params{"summary": "approve Edit: " + full, "tool": "Edit", "target": full, "options": []string{"once", "deny"},
		"edit": tuios.Params{"tool": "Edit", "path": full, "hunks": []tuios.Params{{"old": old, "new": new}}}})
	defer release()
	option, _, err := a.decide(d, held)
	if err != nil {
		return err
	}
	if a.allowed(d, option) {
		return a.showEdit(path, diff)
	}
	a.speak("All right, " + filepath.Base(path) + " stays as it is.")
	return nil
}

func (a *actor) askPlan(text string) (bool, error) {
	d := dialog{title: "Ready to code?", ask: "Would you like to proceed?", body: strings.Split(text, "\n"),
		options: []string{"Yes, and auto-accept edits", "Yes, and manually approve edits", "No, keep planning"}}
	a.report("needs_input", "approve the plan", "approval", tuios.Params{"event": "tool", "tool": "ExitPlanMode"})
	held, release := a.hold(tuios.Params{"kind": "plan", "summary": "Plan: " + strings.TrimLeft(d.body[0], "# "), "plan": text,
		"options": []string{"once", "deny"}})
	defer release()
	option, _, err := a.decide(d, held)
	return err == nil && a.allowed(d, option), err
}

// hold lets the person answer from the Inbox, for the harnesses whose hook can wait for that. The channel
// gives the answer, or is closed when tuios does not hold the prompt.
func (a *actor) hold(request tuios.Params) (held <-chan int, release func()) {
	if a.who.harness != "claude-code" {
		return nil, func() {}
	}
	ctx, cancel := context.WithCancel(context.Background())
	request["harness"] = a.who.harness
	request["window"] = a.window
	out := make(chan int, 1)
	go func() {
		defer close(out)
		var got struct {
			Decision string `json:"decision"`
		}
		if a.tuios.Call(ctx, "request-approval", request, &got) != nil {
			return
		}
		switch got.Decision {
		case "once", "always":
			out <- 0
		case "deny":
			out <- declined
		}
	}()
	return out, cancel
}

func (a *actor) askChoice(title, question string, options []string) error {
	d := dialog{title: "Ask · " + title, ask: question, options: options, free: true}
	a.report("needs_input", question, "question", nil)
	option, text, err := a.decide(d, nil)
	if err != nil {
		return err
	}
	switch {
	case option >= 0:
		text = options[option]
	case option == declined:
		a.speak("Then I take the first one: " + options[0] + ".")
		return nil
	}
	a.print("", paint(green, a.skin.bullet)+" "+paint(bold, question), "  "+paint(grey, "⎿ ")+text)
	a.speak("Thank you. I write it down: " + strings.TrimSuffix(text, ".") + ".")
	return a.wait(quick)
}
