package demo

import "time"

// step is one thing that an agent does.
type step func(*actor) error

// task is one turn of an agent: what it was told, what it does and what it says at the end.
type task struct {
	prompt string
	steps  []step
	answer string
}

// reaction is what an agent does about a message with a certain subject.
type reaction struct {
	steps []step
	reply string
}

const (
	quick  = 2 * time.Second
	normal = 4 * time.Second
	long   = 7 * time.Second
)

// think shows the spinner for a while.
func think(message string, d time.Duration) step {
	return func(a *actor) error { return a.think(message, d) }
}

// say writes a remark in the middle of a turn.
func say(text string) step {
	return func(a *actor) error {
		a.speak(text)
		return a.wait(quick / 2)
	}
}

// use runs a tool that works out.
func use(tool, target string, d time.Duration, output ...string) step {
	return func(a *actor) error { return a.useTool(tool, target, d, true, output) }
}

// flop runs a tool that fails.
func flop(tool, target string, d time.Duration, output ...string) step {
	return func(a *actor) error { return a.useTool(tool, target, d, false, output) }
}

// edit shows a change to a file. Lines start with +, - or a space.
func edit(path string, diff ...string) step {
	return func(a *actor) error { return a.showEdit(path, diff) }
}

// tell sends mail. to is "session/name", or just a name in the own session; empty leaves a notice for all.
func tell(to, subject, text string) step {
	return func(a *actor) error { return a.sendMail(to, subject, text, 0) }
}

// allow asks whether a command may run. no is what happens when it may not.
func allow(command, why string, yes, no []step) step {
	return func(a *actor) error {
		ok, err := a.askCommand(command, why)
		if err != nil {
			return err
		}
		if ok {
			return a.do(yes)
		}
		return a.do(no)
	}
}

// change asks whether a file may be changed, through tuios where the harness can do that.
func change(path, old, new string) step {
	return func(a *actor) error { return a.askEdit(path, old, new) }
}

// plan asks whether a plan is good.
func plan(text string, yes, no []step) step {
	return func(a *actor) error {
		ok, err := a.askPlan(text)
		if err != nil {
			return err
		}
		if ok {
			return a.do(yes)
		}
		return a.do(no)
	}
}

// choose asks the person to pick one of some answers.
func choose(title, question string, options ...string) step {
	return func(a *actor) error { return a.askChoice(title, question, options) }
}

// helper is a subagent.
type helper struct {
	name string
	job  string
	d    time.Duration
	says string
}

// send starts subagents and waits for all of them.
func send(helpers ...helper) step {
	return func(a *actor) error { return a.sendHelpers(helpers) }
}

// breakDown ends the turn with an error.
func breakDown(message string) step {
	return func(a *actor) error { return a.fail("errored", message) }
}

// runDry ends the turn at a usage limit.
func runDry(message string) step {
	return func(a *actor) error { return a.fail("limit_reached", message) }
}
