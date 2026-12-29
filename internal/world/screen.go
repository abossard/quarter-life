package world

import (
	"context"
	"sync"
	"time"

	"quarterlife/internal/tuios"
)

// MaxWatched is how many panes the game can watch at once.
const MaxWatched = 24

// cursorPanes is how many panes, from the front of the list, show their cursor. It costs a second call.
const cursorPanes = 4

// pace is the least time between two reads of a pane, by its place in the list.
func pace(place int) time.Duration {
	switch {
	case place == 0:
		return 80 * time.Millisecond
	case place < cursorPanes:
		return 200 * time.Millisecond
	case place < 10:
		return 500 * time.Millisecond
	}
	return time.Second
}

// screens reads the panes that the game watches, after they drew something.
type screens struct {
	l    *Live
	wake chan struct{}

	mu    sync.Mutex
	order []string
	panes map[string]*pane
}

type pane struct {
	dirty    bool
	measure  bool // read the size again
	due      time.Time
	revision int64
	last     Screen
}

func newScreens(l *Live) *screens {
	return &screens{l: l, wake: make(chan struct{}, 1), panes: map[string]*pane{}}
}

// Watch replaces the set of panes whose screens are sent. The first are read most often.
func (l *Live) Watch(windows []string) { l.screens.watch(windows) }

func (s *screens) watch(windows []string) {
	s.mu.Lock()
	old := s.panes
	s.order, s.panes = nil, map[string]*pane{}
	for _, id := range windows {
		if len(s.order) == MaxWatched {
			break
		}
		if s.panes[id] != nil {
			continue
		}
		p := old[id]
		if p == nil {
			p = &pane{dirty: true, measure: true}
		}
		s.order = append(s.order, id)
		s.panes[id] = p
	}
	s.mu.Unlock()
	s.nudge()
}

func (s *screens) nudge() {
	select {
	case s.wake <- struct{}{}:
	default:
	}
}

// touch notes that a pane drew something.
func (s *screens) touch(window string) {
	s.mu.Lock()
	p := s.panes[window]
	if p != nil {
		p.dirty = true
	}
	s.mu.Unlock()
	if p != nil {
		s.nudge()
	}
}

// redraw reads a pane from scratch, or every one when window is empty.
func (s *screens) redraw(window string) {
	s.mu.Lock()
	for id, p := range s.panes {
		if window == "" || id == window {
			p.dirty, p.measure, p.revision = true, true, 0
		}
	}
	s.mu.Unlock()
	s.nudge()
}

// next returns the pane that has waited longest for its turn. When none is due it returns how long until one is.
func (s *screens) next(now time.Time) (id string, place int, p pane, wait time.Duration) {
	s.mu.Lock()
	defer s.mu.Unlock()
	wait = time.Hour
	var first time.Time
	for i, w := range s.order {
		q := s.panes[w]
		if !q.dirty {
			continue
		}
		if d := q.due.Sub(now); d > 0 {
			wait = min(wait, d)
			continue
		}
		if id == "" || q.due.Before(first) {
			id, place, first = w, i, q.due
		}
	}
	if id == "" {
		return "", 0, pane{}, wait
	}
	q := s.panes[id]
	p = *q
	q.dirty, q.measure = false, false
	q.due = now.Add(pace(place))
	return id, place, p, 0
}

func (s *screens) run(ctx context.Context) {
	timer := time.NewTimer(time.Hour)
	defer timer.Stop()
	for {
		wait := time.Hour
		if s.l.connected() {
			var id string
			var place int
			var p pane
			if id, place, p, wait = s.next(time.Now()); id != "" {
				s.read(ctx, id, place, p)
				if ctx.Err() != nil {
					return
				}
				continue
			}
		}
		timer.Reset(wait)
		select {
		case <-ctx.Done():
			return
		case <-s.wake:
		case <-timer.C:
		}
	}
}

func (s *screens) read(ctx context.Context, id string, place int, p pane) {
	session, _, err := s.l.place(id)
	if err != nil {
		return // The next world message tells the game.
	}
	var got tuios.Content
	err = s.l.call(ctx, "capture-pane", tuios.Params{"session": session, "window": id, "styled": true}, &got)
	if err != nil {
		s.retry(id, p.measure)
		return
	}
	if got.Revision == p.revision && p.last.Rev > 0 {
		return
	}
	now := Screen{Type: "screen", Window: id, Rev: p.last.Rev, Cols: p.last.Cols, Rows: p.last.Rows, Content: reduce(got.Content)}
	if p.measure || p.last.Cols == 0 || place < cursorPanes {
		size, err := s.sizeOf(ctx, session, id)
		if err != nil {
			s.retry(id, true)
			return
		}
		if size.Cols != p.last.Cols || size.Rows != p.last.Rows {
			s.l.mark(func(d *dirty) { d.sizes[id] = [2]int{size.Cols, size.Rows} })
		}
		now.Cols, now.Rows = size.Cols, size.Rows
		if size.CursorShown && place < cursorPanes {
			now.Cursor = &[2]int{size.Col, size.Row}
		}
	}
	s.mu.Lock()
	q := s.panes[id]
	if q == nil {
		s.mu.Unlock()
		return // The game looked away.
	}
	q.revision = got.Revision
	if sameScreen(q.last, now) {
		s.mu.Unlock()
		return
	}
	now.Rev++
	q.last = now
	s.mu.Unlock()
	s.l.emit(now)
}

func (s *screens) sizeOf(ctx context.Context, session, id string) (tuios.Pane, error) {
	ctx, cancel := context.WithTimeout(ctx, callTimeout)
	defer cancel()
	return s.l.client.Pane(ctx, session, id)
}

// retry reads a pane again a little later.
func (s *screens) retry(id string, measure bool) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if p := s.panes[id]; p != nil {
		p.dirty, p.measure = true, p.measure || measure
		p.due = time.Now().Add(time.Second)
	}
}

func sameScreen(a, b Screen) bool {
	if a.Rev == 0 || a.Content != b.Content || a.Cols != b.Cols || a.Rows != b.Rows || (a.Cursor == nil) != (b.Cursor == nil) {
		return false
	}
	return a.Cursor == nil || *a.Cursor == *b.Cursor
}
