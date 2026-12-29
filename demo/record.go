package demo

import (
	"crypto/rand"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"time"
)

// record writes the conversation to a file in the way that the real program does, so that tuios can read
// the answers. Agents of other kinds have none, like in life.
type record struct {
	id, path, harness string
	n                 int
}

func newRecord(harness string) *record {
	b := make([]byte, 16)
	_, _ = rand.Read(b)
	b[6], b[8] = b[6]&0x0f|0x40, b[8]&0x3f|0x80
	id := fmt.Sprintf("%x-%x-%x-%x-%x", b[:4], b[4:6], b[6:8], b[8:10], b[10:])
	cwd, err := os.Getwd()
	if err != nil {
		return nil
	}
	now := time.Now()
	r := &record{id: id, harness: harness}
	switch harness {
	case "claude-code":
		dashes := strings.Map(func(c rune) rune {
			if c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z' || c >= '0' && c <= '9' {
				return c
			}
			return '-'
		}, cwd)
		r.path = filepath.Join(os.Getenv("CLAUDE_CONFIG_DIR"), "projects", dashes, id+".jsonl")
	case "codex":
		r.path = filepath.Join(os.Getenv("CODEX_HOME"), "sessions", now.Format("2006"), now.Format("01"), now.Format("02"),
			"rollout-"+now.Format("2006-01-02T15-04-05")+"-"+id+".jsonl")
	default:
		return nil
	}
	if err := os.MkdirAll(filepath.Dir(r.path), 0o700); err != nil {
		return nil
	}
	if harness == "codex" {
		r.write("session_meta", fields{"id": id, "timestamp": stamp(), "cwd": cwd, "originator": "codex_cli_rs", "source": "cli"})
	} else {
		r.write("", fields{"type": "summary", "summary": "Quarter-Life demo", "cwd": cwd, "version": "2.1.0"})
	}
	return r
}

type fields map[string]any

func stamp() string { return time.Now().UTC().Format(time.RFC3339Nano) }

// write adds a line. A codex line wraps its fields; kind is empty for the other form.
func (r *record) write(kind string, f fields) {
	if kind != "" {
		f = fields{"type": kind, "payload": f}
	}
	f["timestamp"] = stamp()
	if r.harness == "claude-code" {
		f["sessionId"] = r.id
		if f["cwd"] == nil {
			f["cwd"], _ = os.Getwd()
		}
		f["version"] = "2.1.0"
	}
	b, err := json.Marshal(f)
	if err != nil {
		return
	}
	file, err := os.OpenFile(r.path, os.O_APPEND|os.O_CREATE|os.O_WRONLY, 0o600)
	if err != nil {
		return
	}
	defer file.Close()
	_, _ = file.Write(append(b, '\n'))
}

func (r *record) turn() string { return fmt.Sprintf("t%d", r.n) }

func (r *record) ask(text string) {
	if r == nil {
		return
	}
	r.n++
	if r.harness == "codex" {
		r.write("event_msg", fields{"type": "task_started", "turn_id": r.turn()})
		r.write("response_item", fields{"type": "message", "role": "user", "content": []fields{{"type": "input_text", "text": text}}})
		return
	}
	r.write("", fields{"type": "user", "uuid": fmt.Sprintf("%s-u%d", r.id, r.n), "message": fields{"role": "user", "content": text}})
}

func (r *record) answer(text string) {
	if r == nil {
		return
	}
	if r.harness == "codex" {
		r.write("response_item", fields{"type": "message", "role": "assistant", "content": []fields{{"type": "output_text", "text": text}}})
		r.write("event_msg", fields{"type": "task_complete", "turn_id": r.turn(), "last_agent_message": text})
		return
	}
	r.write("", fields{"type": "assistant", "uuid": fmt.Sprintf("%s-a%d", r.id, r.n), "message": fields{
		"id": fmt.Sprintf("msg_%s_%d", r.id[:8], r.n), "role": "assistant", "stop_reason": "end_turn",
		"content": []fields{{"type": "text", "text": text}},
	}})
}

func (r *record) stop() {
	if r == nil {
		return
	}
	if r.harness == "codex" {
		r.write("event_msg", fields{"type": "turn_aborted", "turn_id": r.turn(), "reason": "interrupted"})
		return
	}
	r.write("", fields{"type": "user", "uuid": fmt.Sprintf("%s-s%d", r.id, r.n), "message": fields{
		"role": "user", "content": []fields{{"type": "text", "text": "[Request interrupted by user]"}},
	}})
}
