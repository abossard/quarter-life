package tuios

import (
	"bufio"
	"encoding/json"
	"net"
	"os"
	"path/filepath"
	"sync"
	"testing"
)

// fakeDaemon answers verbs with a function and can send events on the streams that are subscribed.
type fakeDaemon struct {
	path   string
	answer func(verb string, p map[string]any) (result any, refusal *Error)

	mu      sync.Mutex
	conns   map[net.Conn]bool
	streams []net.Conn
	calls   []fakeCall
	l       net.Listener
}

type fakeCall struct {
	verb   string
	params map[string]any
}

func startFake(t *testing.T, answer func(string, map[string]any) (any, *Error)) *fakeDaemon {
	t.Helper()
	d := &fakeDaemon{path: filepath.Join(shortDir(t), "t.sock"), answer: answer, conns: map[net.Conn]bool{}}
	d.listen(t)
	t.Cleanup(d.stop)
	return d
}

func (d *fakeDaemon) listen(t *testing.T) {
	t.Helper()
	l, err := net.Listen("unix", d.path)
	if err != nil {
		t.Fatal(err)
	}
	d.l = l
	go func() {
		for {
			c, err := l.Accept()
			if err != nil {
				return
			}
			d.mu.Lock()
			d.conns[c] = true
			d.mu.Unlock()
			go d.serve(c)
		}
	}()
}

// stop closes everything, like a daemon that dies.
func (d *fakeDaemon) stop() {
	_ = d.l.Close()
	d.mu.Lock()
	defer d.mu.Unlock()
	for c := range d.conns {
		_ = c.Close()
	}
	d.conns, d.streams = map[net.Conn]bool{}, nil
}

func (d *fakeDaemon) serve(c net.Conn) {
	for in := bufio.NewScanner(c); in.Scan(); {
		var r struct {
			ID     json.RawMessage `json:"id"`
			Verb   string          `json:"verb"`
			Params map[string]any  `json:"params"`
		}
		if json.Unmarshal(in.Bytes(), &r) != nil {
			return
		}
		d.mu.Lock()
		d.calls = append(d.calls, fakeCall{r.Verb, r.Params})
		d.mu.Unlock()
		result, refusal := d.answer(r.Verb, r.Params)
		reply := map[string]any{"id": r.ID, "result": result}
		if refusal != nil {
			reply = map[string]any{"id": r.ID, "error": refusal}
		}
		if r.Verb == "subscribe" && refusal == nil {
			d.mu.Lock()
			d.streams = append(d.streams, c) // Before the reply, because the next one may come right after it.
			d.mu.Unlock()
		}
		if json.NewEncoder(c).Encode(reply) != nil {
			return
		}
	}
}

// send sends an event on the stream with this number.
func (d *fakeDaemon) send(t *testing.T, stream int, ev map[string]any) {
	t.Helper()
	d.mu.Lock()
	defer d.mu.Unlock()
	if err := json.NewEncoder(d.streams[stream]).Encode(ev); err != nil {
		t.Fatal(err)
	}
}

func (d *fakeDaemon) of(verb string) []map[string]any {
	d.mu.Lock()
	defer d.mu.Unlock()
	var out []map[string]any
	for _, c := range d.calls {
		if c.verb == verb {
			out = append(out, c.params)
		}
	}
	return out
}

// shortDir is for sockets: their path may have 104 bytes on a Mac, and a test's own folder there is longer than that.
func shortDir(t *testing.T) string {
	t.Helper()
	dir, err := os.MkdirTemp("/tmp", "ql")
	if err != nil {
		return t.TempDir()
	}
	t.Cleanup(func() { _ = os.RemoveAll(dir) })
	return dir
}
