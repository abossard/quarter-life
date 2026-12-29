package world

import (
	"slices"
	"sync"
	"testing"
	"time"
)

// office mail of a daemon for tests, which numbers it from 1 as TUIOS 0.13.3 does after every start.
type sorting struct {
	d     *daemon
	mu    sync.Mutex
	names map[string]string // by session id
	order []string
	mail  map[string][]rec // by session id
	last  int
	clock int64 // when the last letter was sent
}

func startSorting(t *testing.T, names ...string) *sorting {
	s := &sorting{names: map[string]string{}, mail: map[string][]rec{}}
	s.d = startDaemon(t, map[string]any{
		"list-sessions": func(rec) any {
			s.mu.Lock()
			defer s.mu.Unlock()
			var out []rec
			for _, id := range s.order {
				out = append(out, rec{"id": id, "name": s.names[id]})
			}
			return rec{"sessions": out}
		},
		"read-agent-messages": func(p rec) any {
			s.mu.Lock()
			defer s.mu.Unlock()
			for id, name := range s.names {
				if name == p["session"] {
					all := s.mail[id]
					return rec{"messages": slices.Clone(all[max(0, len(all)-int(p["limit"].(float64))):])}
				}
			}
			return refusal{Code: "session_not_found"}
		},
	})
	for i, name := range names {
		id := "s" + string(rune('1'+i))
		s.names[id], s.order = name, append(s.order, id)
	}
	return s
}

func (s *sorting) post(id, text string) {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.last++
	s.clock = max(s.clock+1, time.Now().UnixNano())
	s.mail[id] = append(s.mail[id], rec{"id": s.last, "kind": "message", "to": "human", "text": text, "sent_at": s.clock})
}

// send posts a letter and tells of it, under the name that the session has.
func (s *sorting) send(id, text string) {
	s.post(id, text)
	s.d.event(rec{"type": "agent-message", "session": s.names[id]})
}

func (s *sorting) rename(id, name string) {
	s.mu.Lock()
	was := s.names[id]
	s.names[id] = name
	s.mu.Unlock()
	s.d.event(rec{"type": "session-closed", "session": was})
	s.d.event(rec{"type": "session-created", "session": name})
}

// restart hangs up. What is there afterwards is what gap posts to a daemon that counts from 1 again.
func (s *sorting) restart(gap func()) {
	s.mu.Lock()
	s.last = 0
	clear(s.mail)
	s.mu.Unlock()
	gap()
	s.hangUp()
}

func (s *sorting) hangUp() {
	s.d.mu.Lock()
	streams := s.d.streams
	s.d.streams = nil
	s.d.mu.Unlock()
	for _, c := range streams {
		_ = c.Close()
	}
}

func (g *guest) letters() []string {
	g.mu.Lock()
	defer g.mu.Unlock()
	var out []string
	for _, m := range g.in {
		if m, ok := m.(Mail); ok {
			out = append(out, m.Text)
		}
	}
	return out
}

func (g *guest) reads(what string) {
	g.t.Helper()
	hears(g, "the letter "+what, func(m Mail) bool { return m.Text == what })
}

// A daemon that was started again may count its mail from 1. Nothing that it brings is lost, and nothing rings twice.
func TestMailAfterTheDaemonWasStartedAgain(t *testing.T) {
	s := startSorting(t, "api", "web")
	for range 5 {
		s.post("s1", "old")
	}
	_, g := startLive(t, s.d, newOffice())
	hears(g, "the rooms", func(w World) bool { return len(w.Sessions) == 2 })
	time.Sleep(2 * minRefresh)
	s.send("s1", "one")
	s.send("s1", "two")
	g.reads("two")
	s.restart(func() {
		s.post("s1", "in the gap")
		s.mu.Lock()
		s.names["s3"], s.order = "new", append(s.order, "s3")
		s.mu.Unlock()
		s.post("s3", "in a new room")
	})
	g.reads("in a new room")
	s.send("s1", "after")
	g.reads("after")
	s.send("s2", "elsewhere")
	g.reads("elsewhere")
	if got, want := g.letters(), []string{"one", "two", "in the gap", "in a new room", "after", "elsewhere"}; !slices.Equal(got, want) {
		t.Errorf("the game got %q, want %q", got, want)
	}
}

// Sessions that TUIOS saved may come back later than the daemon, when somebody asks for them. What they bring along is old.
func TestMailOfASessionThatComesBackLater(t *testing.T) {
	// The development version keeps the letters and their numbers, and 0.13.3 counts from 1 again.
	for name, forgets := range map[string]bool{"with its letters": false, "without": true} {
		t.Run(name, func(t *testing.T) {
			s := startSorting(t, "api", "web")
			s.post("s2", "old")
			s.post("s2", "older")
			s.order = []string{"s1"} // Nobody asked for the other one yet.
			_, g := startLive(t, s.d, newOffice())
			first := hears(g, "the room", func(w World) bool { return len(w.Sessions) == 1 })
			time.Sleep(2 * minRefresh)
			s.send("s1", "one")
			s.send("s1", "two")
			g.reads("two")
			s.mu.Lock()
			s.order = nil
			if forgets {
				s.last = 0
				clear(s.mail)
			}
			s.mu.Unlock()
			s.hangUp()
			hears(g, "the empty keep", func(w World) bool { return w.Rev > first.Rev && len(w.Sessions) == 0 })
			s.mu.Lock()
			s.order = []string{"s1", "s2"}
			s.mu.Unlock()
			s.d.event(rec{"type": "session-created", "session": "api"})
			hears(g, "the rooms", func(w World) bool { return len(w.Sessions) == 2 })
			s.send("s1", "after")
			g.reads("after")
			s.send("s2", "elsewhere")
			g.reads("elsewhere")
			if got, want := g.letters(), []string{"one", "two", "after", "elsewhere"}; !slices.Equal(got, want) {
				t.Errorf("the game got %q, want %q", got, want)
			}
		})
	}
}

// A session keeps its letters under another name, and a new one with the old name does not get them.
func TestMailAfterARename(t *testing.T) {
	s := startSorting(t, "api")
	s.post("s1", "old")
	_, g := startLive(t, s.d, newOffice())
	hears(g, "the room", func(w World) bool { return len(w.Sessions) == 1 })
	time.Sleep(2 * minRefresh)
	s.send("s1", "one")
	g.reads("one")
	s.post("s1", "just before")
	s.d.event(rec{"type": "agent-message", "session": "api"})
	s.rename("s1", "backend")
	g.reads("just before")
	s.send("s1", "after")
	g.reads("after")
	s.mu.Lock()
	s.names["s2"], s.order = "api", append(s.order, "s2")
	s.mu.Unlock()
	s.d.event(rec{"type": "session-created", "session": "api"})
	s.send("s2", "from the new one")
	g.reads("from the new one")
	if got, want := g.letters(), []string{"one", "just before", "after", "from the new one"}; !slices.Equal(got, want) {
		t.Errorf("the game got %q, want %q", got, want)
	}
}
