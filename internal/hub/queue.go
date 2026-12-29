package hub

import (
	"sync"

	"quarterlife/internal/manager"
	"quarterlife/internal/world"
)

const (
	maxQueued = 1024
	maxAudio  = 64 << 20
)

// frame is one message on its way to the game.
type frame struct {
	// key names what the frame tells about. A newer frame with the same key takes the place of an older one,
	// so a slow game skips states instead of falling behind. Empty means that every frame counts.
	key   string
	msg   world.Message
	audio []byte
}

// queue holds frames for the game. put never blocks.
type queue struct {
	mu     sync.Mutex
	frames []frame
	audio  int
	ready  chan struct{}
	// full is closed when the game is so slow that frames that count would be lost.
	full   chan struct{}
	isFull bool
}

func newQueue() *queue { return &queue{ready: make(chan struct{}, 1), full: make(chan struct{})} }

func (q *queue) put(m world.Message) { q.add(frame{key: keyOf(m), msg: m}) }

func (q *queue) putAudio(b []byte) { q.add(frame{audio: b}) }

func keyOf(m world.Message) string {
	switch m := m.(type) {
	case world.World:
		return "world"
	case world.AgentChange:
		return "agent " + m.Window
	case world.WindowChange:
		return "window " + m.Window.ID
	case world.Screen:
		return "screen " + m.Window
	case world.Prompt:
		return "prompt " + m.Window
	case manager.Status:
		return "manager"
	case manager.LookChange:
		return "look " + m.Session
	case world.Notice:
		if m.Progress != nil {
			return "progress"
		}
	}
	return ""
}

func (q *queue) add(f frame) {
	q.mu.Lock()
	defer q.mu.Unlock()
	if q.isFull {
		return
	}
	if f.key != "" {
		kept := q.frames[:0]
		for _, old := range q.frames {
			// A world says everything that the changes before it said.
			if old.key == f.key || f.key == "world" && isChange(old.msg) {
				continue
			}
			kept = append(kept, old)
		}
		clear(q.frames[len(kept):])
		q.frames = kept
	}
	q.frames = append(q.frames, f)
	q.audio += len(f.audio)
	if len(q.frames) > maxQueued || q.audio > maxAudio {
		q.isFull = true
		close(q.full)
		return
	}
	select {
	case q.ready <- struct{}{}:
	default:
	}
}

func isChange(m world.Message) bool {
	switch m.(type) {
	case world.AgentChange, world.WindowChange:
		return true
	}
	return false
}

func (q *queue) take() (f frame, ok bool) {
	q.mu.Lock()
	defer q.mu.Unlock()
	if len(q.frames) == 0 {
		return frame{}, false
	}
	f = q.frames[0]
	q.frames[0] = frame{}
	q.frames = q.frames[1:]
	q.audio -= len(f.audio)
	return f, true
}
