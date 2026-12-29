package world

import (
	"context"
	"sync"
	"time"

	"quarterlife/internal/tuios"
)

// Past lets a demo begin in the middle of things: how long somebody has worked here already, and how long they have
// had nothing to do. Only a demo has one. Of a real TUIOS the game hears only times that TUIOS gave.
type Past func(agent string) (worked, rested time.Duration)

// ages knows when the session of each agent began.
type ages struct {
	mu   sync.Mutex
	of   map[string]*age // by window id
	past Past
	// begun says that who comes now is new, and was not there before the bridge.
	begun bool
}

type age struct {
	conversation string // the harness's own id for its session
	since        int64  // in milliseconds
	// Only for a demo: how much further back things lie, and the rest that the agent began with.
	worked, rested time.Duration
	restSince      int64
}

func newAges(past Past) *ages { return &ages{of: map[string]*age{}, past: past} }

// see takes the agents as they are now. It returns those whose conversation may be older or younger than what
// is known. began is asked when somebody is new, and says when each agent turned up in its pane.
func (a *ages) see(agents map[string]tuios.Agent, began func() map[string]int64, now int64) (unsure []tuios.Agent) {
	a.mu.Lock()
	defer a.mu.Unlock()
	var turnedUp map[string]int64
	for id, g := range agents {
		old := a.of[id]
		switch {
		case old == nil:
			if turnedUp == nil {
				turnedUp = began()
			}
			old = &age{conversation: g.Conversation, since: turnedUp[id]}
			if old.since == 0 && a.begun {
				old.since = now
			}
			if a.past != nil {
				old.worked, old.rested = a.past(g.Name)
			}
			a.of[id] = old
		case g.Conversation == "" || g.Conversation == old.conversation:
			a.rest(old, g)
			continue
		case old.conversation == "":
			old.conversation = g.Conversation
		default:
			*old = age{conversation: g.Conversation, since: now} // The person started anew in the same pane.
		}
		a.rest(old, g)
		if g.Conversation != "" {
			unsure = append(unsure, g)
		}
	}
	a.begun = true
	for id := range a.of {
		if _, still := agents[id]; !still {
			delete(a.of, id)
		}
	}
	return unsure
}

// rest notes the first time that somebody has nothing to do.
func (a *ages) rest(x *age, g tuios.Agent) {
	if x.rested > 0 && x.restSince == 0 && g.State == "idle" {
		x.restSince = g.StateAt
	}
}

// learn takes the time of the first entry of a conversation.
func (a *ages) learn(window, conversation string, first int64) {
	a.mu.Lock()
	defer a.mu.Unlock()
	if x := a.of[window]; x != nil && x.conversation == conversation && first > 0 {
		x.since = first
	}
}

// times returns when the session of an agent began and when its state did, both in milliseconds.
func (a *ages) times(g tuios.Agent, fallback int64) (since, state int64) {
	a.mu.Lock()
	defer a.mu.Unlock()
	since, state = fallback, g.StateAt/int64(time.Millisecond)
	x := a.of[g.WindowID]
	if x == nil {
		return since, state
	}
	if x.since > 0 {
		since = x.since
	}
	if x.restSince != 0 && x.restSince == g.StateAt {
		state -= x.rested.Milliseconds()
	}
	return since - x.worked.Milliseconds(), state
}

func (a *ages) conversation(window string) string {
	a.mu.Lock()
	defer a.mu.Unlock()
	if x := a.of[window]; x != nil {
		return x.conversation
	}
	return ""
}

// turnedUp asks when each agent turned up in its pane. An older daemon does not know, and then the session has to do.
func (l *Live) turnedUp(ctx context.Context) map[string]int64 {
	var out struct {
		Agents []struct {
			Window  string `json:"window_id"`
			Started int64  `json:"started_at"`
		} `json:"agents"`
	}
	began := map[string]int64{}
	if l.call(ctx, "crew-map", tuios.Params{"all_sessions": true}, &out) == nil {
		for _, a := range out.Agents {
			began[a.Window] = a.Started / int64(time.Millisecond)
		}
	}
	return began
}

const (
	transcriptPage  = 1000
	transcriptPages = 40
)

// lookUpAge goes back to the first entry of a conversation, which can be older than the agent's process, because
// agents go on with a conversation of last week. Only the person may read it. Of a very long one it finds an entry of long ago.
func (l *Live) lookUpAge(ctx context.Context, session, pane string) (err error) {
	conversation, nonce := l.ages.conversation(pane), l.link.Nonce()
	if conversation == "" || nonce == "" {
		return nil
	}
	var first int64
	before := ""
	for range transcriptPages {
		p := tuios.Params{"session": session, "window": pane, "human_nonce": nonce, "limit": transcriptPage}
		if before != "" {
			p["before"] = before
		}
		var out struct {
			Older   string `json:"older"`
			Entries []struct {
				At int64 `json:"at"`
			} `json:"entries"`
		}
		if err = l.callSlow(ctx, askTranscript, p, &out); err != nil {
			break
		}
		for _, e := range out.Entries {
			if e.At > 0 && (first == 0 || e.At < first) {
				first = e.At
			}
		}
		if before = out.Older; before == "" {
			break
		}
	}
	l.ages.learn(pane, conversation, first)
	l.mark(func(*dirty) {})
	return err
}
