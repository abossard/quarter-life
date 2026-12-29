package world

import (
	"encoding/json"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"quarterlife/internal/manager"
)

// The look of a room belongs to its session, also under another name. The name alone brings it back only for a session
// that is made again.
func TestTheLookOfARoomFollowsARename(t *testing.T) {
	s := startSorting(t, "api", "web")
	l := New(s.d.path, roster("fmfm"), nil)
	dir := t.TempDir()
	m, err := manager.Open(t.Context(), manager.Options{
		ConfigDir: filepath.Join(dir, "config"), StateDir: filepath.Join(dir, "state"), RuntimeDir: filepath.Join(dir, "run"),
		Daemon: l, Emit: l.Tell, Renamed: l.Renamed,
	})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = m.Close() })
	l.Employ(m)
	g := runLive(t, l)
	hears(g, "the rooms", func(w World) bool { return len(w.Sessions) == 2 })
	order := func(kind, message string) {
		t.Helper()
		if _, err := l.Order(t.Context(), kind, json.RawMessage(message)); err != nil {
			t.Fatal(err)
		}
	}
	order("look_set", `{"session":"s1","look":{"name":"The Orangery"}}`)
	order("look_set", `{"session":"s2","look":{"name":"The Loom"}}`)
	// rooms waits until the sessions are called and look as they should, in the order of the list.
	rooms := func(what string, want ...string) {
		t.Helper()
		hears(g, what, func(w World) bool {
			if len(w.Sessions) != len(want) {
				return false
			}
			for i, s := range w.Sessions {
				name, look, _ := strings.Cut(want[i], " ")
				if s.Name != name || (look == "") != (len(s.Look) == 0) || !strings.Contains(string(s.Look), look) {
					return false
				}
			}
			return true
		})
	}
	s.rename("s1", "backend")
	rooms("the renamed room", "backend The Orangery", "web The Loom")
	s.mu.Lock()
	s.names["s3"], s.order = "api", append(s.order, "s3")
	s.mu.Unlock()
	s.d.event(rec{"type": "session-created", "session": "api"})
	rooms("a new session with the old name", "backend The Orangery", "web The Loom", "api")
	s.mu.Lock()
	s.names["s1"], s.names["s2"] = "web", "backend"
	s.mu.Unlock()
	s.d.event(rec{"type": "session-created", "session": "web"})
	rooms("two that changed their names", "web The Orangery", "backend The Loom", "api")
	order("look_undo", `{"session":"s1"}`)
	hears(g, "the first room as it was before", func(c manager.LookChange) bool { return c.Session == "s1" && c.Look.Name == "" })
}

// A new session may take the name of another one at once. The people of the other one do not work in both rooms.
func TestANewRoomWithAnOldNameIsEmpty(t *testing.T) {
	s := startSorting(t, "api")
	s.d.put("list-windows", func(p rec) any {
		s.mu.Lock()
		defer s.mu.Unlock()
		if s.names["s1"] == p["session"] {
			return rec{"windows": []rec{{"window_id": "a", "workspace": 1}}}
		}
		return rec{}
	})
	_, g := startLive(t, s.d, newOffice())
	hears(g, "the room", func(w World) bool { return len(w.Sessions) == 1 && len(w.Sessions[0].Windows) == 1 })
	s.mu.Lock()
	s.names["s2"], s.order = "api", append(s.order, "s2")
	s.mu.Unlock()
	s.rename("s1", "backend")
	hears(g, "one room with somebody and an empty one", func(w World) bool {
		return len(w.Sessions) == 2 && len(w.Sessions[0].Windows) == 1 && len(w.Sessions[1].Windows) == 0
	})
}

// What an agent is asked belongs to its window. Its session may get another name before the answer, and a new session the old one.
func TestAnAnswerComesAfterARename(t *testing.T) {
	s := startSorting(t, "api")
	in := func(id string, answer rec) func(rec) any {
		return func(p rec) any {
			s.mu.Lock()
			defer s.mu.Unlock()
			if s.names[id] != p["session"] || p["window"] != "a" && p["window"] != nil {
				return refusal{Code: "window_not_found", Message: "no such window"}
			}
			return answer
		}
	}
	s.d.put("list-windows", in("s1", rec{"windows": []rec{{"window_id": "a", "workspace": 1}}}))
	s.d.put("list-agents", rec{"agents": []rec{{"window_id": "a", "name": "builder", "harness_id": "codex", "state": "working", "blocked_by": "approval"}}})
	s.d.put("queue-prompt", rec{"id": "q1"})
	s.d.put("read-agent", in("s1", rec{"prompt": rec{"id": "q1", "status": "working"}}))
	s.d.put("peek-prompt", in("s1", rec{"found": true, "blocked": true, "answerable": true, "kind": "approval", "prompt_id": "p1", "message": "Run it?", "actions": []string{"approve", "deny"}}))
	s.d.put("respond", in("s1", rec{"settled_by": "answer"}))
	l := New(s.d.path, roster("fmfm"), nil)
	l.Employ(newOffice())
	g := runLive(t, l)
	hears(g, "the room", func(w World) bool { return len(w.Sessions) == 1 && len(w.Sessions[0].Windows) == 1 })
	l.Peek("a")
	open := hears(g, "the prompt", func(p Prompt) bool { return p.Open })
	if _, err := l.Say(t.Context(), "r", "a", "What now?"); err != nil {
		t.Fatal(err)
	}
	ended(g, StatusWorking)
	before := desk{Window: Window{ID: "a"}, session: "api", pane: "a"}
	read, screen, _, err := l.look(t.Context(), before)
	if err != nil {
		t.Fatal(err)
	}

	s.mu.Lock()
	s.names["s1"], s.names["s2"], s.order = "backend", "api", append(s.order, "s2")
	s.mu.Unlock()
	s.d.event(rec{"type": "transcript"}) // It looks at once, but on a busy machine the news of the name comes late.
	time.Sleep(3 * queueTick)
	s.d.event(rec{"type": "session-created", "session": "backend"})
	hears(g, "the other name", func(w World) bool { return len(w.Sessions) == 2 && w.Sessions[0].Name == "backend" })
	if _, err := l.answerScreen(t.Context(), &openPrompt{at: before, screen: screen, seen: &read},
		Response{Window: "a", Action: "approve", PromptID: open.PromptID}); err != nil {
		t.Errorf("a prompt that was read before the rename: %v", err)
	}
	s.d.put("read-agent", in("s1", rec{"prompt": rec{"id": "q1", "status": "answered"}, "turns": []rec{{"question": "What now?", "answer": "It is done."}}}))
	if a := hears(g, "the answer", func(Answer) bool { return true }); a.Text != "It is done." {
		t.Errorf("%+v", a)
	}
	g.mu.Lock()
	defer g.mu.Unlock()
	for _, m := range g.in {
		if p, is := m.(PromptStatus); is && p.Status == StatusFailed {
			t.Errorf("%+v", p)
		}
	}
}
