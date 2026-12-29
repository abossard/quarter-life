package demo

import (
	"cmp"
	"context"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"time"

	"quarterlife/internal/tuios"
)

// What the crew does besides its work in the pane: cards on the task board, commits, holds, recordings, commands in
// the workshop, and somebody new.

// workshop is the shell in which the crew runs things.
const workshop = "workshop"

// maxFile is how big a file may grow that somebody edits again and again.
const maxFile = 32 << 10

// fillBoard puts a card on the board of the room for everything that they are going to do.
func (a *actor) fillBoard() {
	a.cards = make([]string, len(a.who.tasks))
	for i, t := range a.who.tasks {
		var card tuios.Task
		_ = a.call("add-task", tuios.Params{"title": t.prompt}, &card)
		a.cards[i] = card.ID
	}
}

func (a *actor) card(i int, verb string, p tuios.Params) {
	if a.cards[i] != "" { // An older tuios has no board.
		p["id"] = a.cards[i]
		_ = a.call(verb, p, nil)
	}
}

func (a *actor) takeCard(i int) {
	a.card(i, "block-task", tuios.Params{"clear": true})
	a.card(i, "claim-task", tuios.Params{})
}

// handInCard says that somebody else may look at it, or why it goes no further.
func (a *actor) handInCard(i int) {
	if a.stuck {
		a.card(i, "block-task", tuios.Params{"reason": a.why})
		return
	}
	a.move(i, "review")
}

// move leaves a card alone that got stuck.
func (a *actor) move(i int, stage string) {
	if !a.stuck {
		a.card(i, "set-task-stage", tuios.Params{"stage": stage})
	}
}

// clearBoard puts all of their cards back, because the show starts again.
func (a *actor) clearBoard() {
	for i := range a.cards {
		a.card(i, "block-task", tuios.Params{"clear": true})
		a.card(i, "set-task-stage", tuios.Params{"stage": "todo"})
	}
}

// try calls tuios and shows when it refuses.
func (a *actor) try(verb string, p tuios.Params) {
	if err := a.call(verb, p, nil); err != nil && tuios.Code(err) != "unknown_verb" { // An older TUIOS knows less.
		a.print("  " + paint(red, "⎿ "+err.Error()))
	}
}

// commit puts what was changed into a real commit of the room's own repository.
func commit(message string) step {
	return func(a *actor) error {
		if _, err := git(context.Background(), "", nil, "add", "-A"); err != nil {
			return nil // Without git, or while somebody else commits, the show goes on.
		}
		if _, err := git(context.Background(), "", nil, "commit", "-qm", message); err != nil {
			return nil
		}
		out, _ := git(context.Background(), "", nil, "log", "-1", "--format=[%h] %s")
		return a.useTool("Bash", "git commit -am '"+message+"'", quick, true, []string{strings.TrimSpace(out)})
	}
}

// quiet keeps a hold while the steps run, and lets it go whatever happens.
func quiet(name, reason string, steps ...step) step {
	return func(a *actor) error {
		a.print("  " + paint(amber, "⚿ "+name) + paint(grey, "  "+reason))
		a.try("take-hold", tuios.Params{"name": name, "reason": reason})
		defer func() { _ = a.call("release-hold", tuios.Params{"name": name}, nil) }()
		return a.do(steps)
	}
}

// film records the own pane while the steps run.
func film(name string, steps ...step) step {
	return func(a *actor) error {
		home, err := os.UserHomeDir()
		if err != nil {
			return a.do(steps)
		}
		a.print("  " + paint(red, "● ") + paint(grey, "recording to "+name))
		a.try("record-pane", tuios.Params{"window": a.window, "out": filepath.Join(home, name), "overwrite": true})
		defer func() { _ = a.call("stop-recording", tuios.Params{"window": a.window}, nil) }()
		return a.do(steps)
	}
}

// inWorkshop types a command into the shell where everybody can see it. It is a real one, so it can fail.
func inWorkshop(command string) step {
	return func(a *actor) error {
		a.report("working", "Running "+command+" in the workshop", "", tuios.Params{"event": "tool", "tool": "Bash", "target": command})
		a.print("", a.toolLine("Workshop", command, green))
		a.try("send-keys", tuios.Params{"window": workshop, "keys": "ctrl+u"}) // What somebody typed there is not theirs to run.
		a.try("send-text", tuios.Params{"window": workshop, "text": command, "submit": true})
		return a.wait(normal)
	}
}

// hire starts somebody who works for this agent, and goes home when they are done.
func hire(name, job, harness string) step {
	return func(a *actor) error {
		a.report("working", "Asking for a hand", "", nil)
		a.print("", paint(green, a.skin.bullet)+" "+paint(bold, "Hire "+name)+paint(grey, "  "+job))
		a.try("start-agent", tuios.Params{"agent": programs[harness], "args": []string{playFlag, name}, "name": name, "no_wait": true,
			"grants": []string{"admin"}}) // So that they can type in the workshop, and close their own pane.
		return a.wait(quick)
	}
}

// goHome says goodbye and takes the pane along.
func (a *actor) goHome(ctx context.Context) error {
	if err := a.rest(ctx, a.pace(a.who.rest)); err != nil {
		return err
	}
	a.move(0, "done")
	a.try("close-window", tuios.Params{"window": a.window})
	return errGone
}

// writeDown makes the change of an edit in a file, so that there is something to commit and to go back to.
func writeDown(path string, diff []string) {
	var lines strings.Builder
	for _, l := range diff {
		if text, ok := strings.CutPrefix(l, "+"); ok {
			lines.WriteString(text + "\n")
		}
	}
	flags := os.O_APPEND
	if info, err := os.Stat(path); err == nil && info.Size() > maxFile {
		flags = os.O_TRUNC
	}
	if filepath.IsLocal(path) && os.MkdirAll(filepath.Dir(path), 0o700) == nil {
		if f, err := os.OpenFile(path, flags|os.O_CREATE|os.O_WRONLY, 0o600); err == nil {
			_, _ = f.WriteString(cmp.Or(lines.String(), time.Now().Format(time.RFC3339)+"\n"))
			_ = f.Close()
		}
	}
}

// git runs in dir, with nothing but the demo's own config.
func git(ctx context.Context, dir string, env []string, args ...string) (string, error) {
	ctx, cancel := context.WithTimeout(ctx, 20*time.Second)
	defer cancel()
	cmd := exec.CommandContext(ctx, "git", args...)
	cmd.Dir, cmd.Env = dir, env
	out, err := cmd.CombinedOutput()
	return string(out), err
}
