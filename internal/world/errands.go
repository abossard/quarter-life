package world

import (
	"cmp"
	"context"
	"maps"
	"slices"
	"sync"
	"time"

	"quarterlife/internal/tuios"
)

// The questions that no event announces an answer to, or that make TUIOS do more than look into its memory.
const (
	askTasks       = "list-tasks"
	askPorts       = "list-ports"
	askWorktrees   = "list-worktrees" // runs git in every checkout
	askRecordings  = "list-recordings"
	askCheckpoints = "list-checkpoints"
	askTranscript  = "agent-transcript"
)

// asking says how often each of them is asked: never again within gap, and without a reason every so often.
var asking = map[string]struct{ gap, every time.Duration }{
	askTasks:       {100 * time.Millisecond, time.Minute},
	askPorts:       {2 * time.Second, 20 * time.Second},
	askWorktrees:   {5 * time.Second, time.Minute},
	askRecordings:  {2 * time.Second, 10 * time.Second},
	askCheckpoints: {2 * time.Second, 0},
	askTranscript:  {time.Second, 0},
}

// errands asks these questions one after the other, beside the main loop, so that a slow git holds nothing up.
type errands struct {
	l    *Live
	wake chan struct{}

	mu sync.Mutex
	// due holds when to ask, soonest first. A program opens its port some time after it starts, so a question can be due twice.
	due     map[errand][]time.Time
	last    map[errand]time.Time
	lacking map[string]bool // what an older daemon does not know
	found   found
}

// errand is one question. session and pane are empty when it is about the whole keep.
type errand struct{ verb, session, pane string }

// found is what the errands brought home. Its maps are replaced, never changed.
type found struct {
	tasks       []tuios.Task
	ports       []tuios.Port
	trees       map[string]tuios.Worktree // by session name
	checkpoints map[string]int            // by window id
}

func newErrands(l *Live) *errands {
	return &errands{l: l, wake: make(chan struct{}, 1), due: map[errand][]time.Time{}, last: map[errand]time.Time{}, lacking: map[string]bool{}}
}

// anew forgets what is known about a daemon and asks everything.
func (e *errands) anew() {
	e.mu.Lock()
	clear(e.lacking)
	clear(e.last)
	clear(e.due)
	e.mu.Unlock()
	e.round()
}

// round asks everything that is about the whole keep.
func (e *errands) round() {
	for verb, how := range asking {
		if how.every > 0 {
			e.soon(errand{verb: verb}, 0)
		}
	}
}

// sometime asks after a while, unless that question is due at all. It is for what happens all the time.
func (e *errands) sometime(x errand, in time.Duration) {
	e.mu.Lock()
	due := len(e.due[x]) > 0
	e.mu.Unlock()
	if !due {
		e.soon(x, in)
	}
}

// soon asks after a while, unless that question is due just before then.
func (e *errands) soon(x errand, in time.Duration) {
	e.mu.Lock()
	defer e.mu.Unlock()
	gap := asking[x.verb].gap
	at := time.Now().Add(in)
	if early := e.last[x].Add(gap); at.Before(early) {
		at = early
	}
	if e.lacking[x.verb] || slices.ContainsFunc(e.due[x], func(t time.Time) bool { return !t.After(at) && at.Sub(t) < gap }) {
		return
	}
	e.due[x] = append(e.due[x], at)
	slices.SortFunc(e.due[x], time.Time.Compare)
	select {
	case e.wake <- struct{}{}:
	default:
	}
}

// next takes the question that is due, or says how long until one is.
func (e *errands) next(now time.Time) (x errand, ok bool, wait time.Duration) {
	e.mu.Lock()
	defer e.mu.Unlock()
	var first time.Time
	for y, times := range e.due {
		if first.IsZero() || times[0].Before(first) {
			x, first = y, times[0]
		}
	}
	if first.IsZero() {
		return x, false, time.Hour
	}
	if wait = first.Sub(now); wait > 0 {
		return x, false, wait
	}
	if e.due[x] = slices.DeleteFunc(e.due[x], func(t time.Time) bool { return !t.After(now) }); len(e.due[x]) == 0 {
		delete(e.due, x)
	}
	e.last[x] = now
	return x, true, 0
}

func (e *errands) run(ctx context.Context) {
	timer := time.NewTimer(time.Hour)
	defer timer.Stop()
	routine := time.NewTicker(5 * time.Second)
	defer routine.Stop()
	for {
		x, ok, wait := e.next(time.Now())
		if ok {
			if e.l.connected() { // Else all of it is asked again once the daemon is back.
				e.do(ctx, x)
			}
			if ctx.Err() != nil {
				return
			}
			continue
		}
		timer.Reset(wait)
		select {
		case <-ctx.Done():
			return
		case <-e.wake:
		case <-timer.C:
		case <-routine.C:
			if e.l.watched() {
				e.repeat(time.Now())
			}
		}
	}
}

// repeat asks what was not asked for too long.
func (e *errands) repeat(now time.Time) {
	for verb, how := range asking {
		e.mu.Lock()
		old := now.Sub(e.last[errand{verb: verb}]) >= how.every
		e.mu.Unlock()
		if how.every > 0 && old {
			e.soon(errand{verb: verb}, 0)
		}
	}
}

func (e *errands) do(ctx context.Context, x errand) {
	var err error
	switch x.verb {
	case askTasks:
		var out struct {
			Tasks []tuios.Task `json:"tasks"`
		}
		if err = e.l.call(ctx, x.verb, tuios.Params{"all_sessions": true}, &out); err == nil {
			e.learn(func(f *found) { f.tasks = out.Tasks })
		}
	case askPorts:
		var out struct {
			Ports []tuios.Port `json:"ports"`
		}
		if err = e.l.call(ctx, x.verb, nil, &out); err == nil {
			e.learn(func(f *found) { f.ports = out.Ports })
		}
	case askWorktrees:
		var out struct {
			Worktrees []tuios.Worktree `json:"worktrees"`
		}
		if err = e.l.callSlow(ctx, x.verb, tuios.Params{"changes": true}, &out); err == nil {
			trees := map[string]tuios.Worktree{}
			for _, t := range out.Worktrees {
				trees[t.Session] = t
			}
			e.learn(func(f *found) { f.trees = trees })
		}
	case askRecordings:
		var out struct {
			Recordings []struct {
				Window string `json:"window"`
			} `json:"recordings"`
		}
		if err = e.l.call(ctx, x.verb, nil, &out); err == nil {
			on := map[string]bool{}
			for _, r := range out.Recordings {
				on[r.Window] = true
			}
			e.l.mark(func(d *dirty) { d.recording = on })
		}
	case askCheckpoints:
		var out struct {
			Checkpoints []struct {
				Kind string `json:"kind"`
			} `json:"checkpoints"`
		}
		if err = e.l.callSlow(ctx, x.verb, tuios.Params{"session": x.session, "window": x.pane}, &out); err == nil {
			n := 0
			for _, c := range out.Checkpoints {
				if c.Kind == "turn" { // The others are only there to take a restore back.
					n++
				}
			}
			e.learn(func(f *found) {
				f.checkpoints = maps.Clone(f.checkpoints)
				if f.checkpoints == nil {
					f.checkpoints = map[string]int{}
				}
				f.checkpoints[x.pane] = n
			})
		}
	case askTranscript:
		err = e.l.lookUpAge(ctx, x.session, x.pane)
	}
	if tuios.Code(err) == "unknown_verb" {
		e.mu.Lock()
		e.lacking[x.verb] = true
		e.mu.Unlock()
		return
	}
	e.l.refused(x.verb, err)
}

func (e *errands) learn(f func(*found)) {
	e.mu.Lock()
	f(&e.found)
	e.mu.Unlock()
	e.l.mark(func(*dirty) {}) // The world is built again, and the game hears what is different.
}

func (e *errands) known() found {
	e.mu.Lock()
	defer e.mu.Unlock()
	return e.found
}

// forget drops what belongs to windows that are gone.
func (e *errands) forget(lives map[string]bool) {
	e.mu.Lock()
	defer e.mu.Unlock()
	for id := range e.found.checkpoints {
		if !lives[id] {
			e.found.checkpoints = maps.Clone(e.found.checkpoints)
			delete(e.found.checkpoints, id)
		}
	}
	gone := func(x errand) bool { return x.pane != "" && !lives[x.pane] }
	maps.DeleteFunc(e.due, func(x errand, _ []time.Time) bool { return gone(x) })
	maps.DeleteFunc(e.last, func(x errand, _ time.Time) bool { return gone(x) })
}

const (
	maxTasks = 24
	maxPorts = 12
)

// lanes puts the stages of tuios into the four lanes of a task board.
var lanes = map[string]string{"todo": "todo", "plan": "todo", "doing": "doing", "verify": "review", "review": "review", "shipped": "done", "done": "done"}

// buildTasks makes the board of one session. When there are too many cards, finished ones leave first, the oldest before the others.
func buildTasks(all []tuios.Task, session string, nameOf func(window string) string, gameID func(string) string) []Task {
	var out []Task
	for _, t := range all {
		if t.Session != session {
			continue
		}
		card := Task{ID: line(t.ID, maxName), Title: line(t.Title, maxMessage), State: cmp.Or(lanes[t.Stage], "todo"), Stage: line(t.Stage, maxName),
			Since: t.StageAt / int64(time.Millisecond)}
		switch t.By {
		case "human":
			card.By = "you"
		case "shell":
			card.By = "a shell"
		default:
			card.By = cmp.Or(nameOf(t.By), line(t.By, maxName))
		}
		if t.Holder != nil {
			card.Window = gameID(t.Holder.Window)
			if t.Stage == "plan" {
				card.State = "doing" // Somebody is at it, although nothing is built yet.
			}
		}
		if t.Blocked != nil {
			card.Blocked = cmp.Or(line(t.Blocked.Reason, maxMessage), "blocked")
		}
		out = append(out, card)
	}
	for len(out) > maxTasks {
		oldest := -1
		for i, t := range out {
			if t.State == "done" && (oldest < 0 || t.Since < out[oldest].Since) {
				oldest = i
			}
		}
		if oldest < 0 {
			return out[:maxTasks]
		}
		out = slices.Delete(out, oldest, oldest+1)
	}
	return out
}

func buildPorts(all []tuios.Port, session string, hidden func(window string) bool) []Port {
	var out []Port
	for _, p := range all {
		now := Port{Port: p.Port, Window: p.Window, Program: line(p.Comm, maxName)}
		// A server that takes both versions of IP has the same port twice.
		if p.Session == session && !hidden(p.Window) && !slices.ContainsFunc(out, func(q Port) bool { return q.Port == p.Port }) {
			out = append(out, now)
		}
	}
	slices.SortFunc(out, func(a, b Port) int { return cmp.Compare(a.Port, b.Port) })
	return out[:min(len(out), maxPorts)]
}
