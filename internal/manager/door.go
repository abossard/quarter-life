package manager

import (
	"bufio"
	"bytes"
	"context"
	"crypto/subtle"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"os"
	"path/filepath"
	"slices"
	"strconv"
	"strings"
	"sync"
	"syscall"
	"time"
)

// The door is a unix socket on which `ctl` and `mcp`, which run in the manager's pane, reach the bridge.
// One request and one reply are one line of JSON each.
//
// The token alone does not open it: every program of the same user can read it in /proc. The caller must also run in the
// manager's pane, which TUIOS tells by the caller's process.
const (
	maxRequest = 64 << 10
	maxReply   = 1 << 20
	// maxGuests are callers that showed who they are, and maxStrangers those that did not yet. They are counted apart,
	// so that a program without the token cannot keep the manager out.
	maxGuests    = 16
	maxStrangers = 16
	strangerWait = 2 * time.Second
	doorWait     = 10 * time.Second
	askWait      = 3 * time.Second // for TUIOS to say whose process it is
	maxPath      = 100             // The system allows a little more than this for a socket.
)

type doorRequest struct {
	Token string          `json:"token"`
	Verb  string          `json:"verb"`
	Args  json.RawMessage `json:"args,omitempty"`
}

type doorReply struct {
	Data  json.RawMessage `json:"data,omitempty"`
	Error *Refusal        `json:"error,omitempty"`
}

type door struct {
	m        *Manager
	listener *net.UnixListener
	unlock   func()
	wg       sync.WaitGroup
	limits   limits

	mu      sync.Mutex
	callers []*caller // the oldest first
}

// caller is one connection.
type caller struct {
	conn  *net.UnixConn
	pid   int    // 0 when the system does not tell
	token string // what they showed when they were let in, or ""
}

// errTaken says that another bridge looks after this daemon.
var errTaken = errors.New("another Quarter-Life looks after this TUIOS already")

// openDoor listens. Only one bridge may do so for a daemon: the hired manager must have one keep.
func openDoor(m *Manager, dir, daemon string) (*door, error) {
	if err := ownDir(dir); err != nil {
		return nil, err
	}
	name := "manager-" + strconv.FormatUint(seedOf(daemon), 36)
	path := filepath.Join(dir, name+".sock")
	if len(path) > maxPath {
		return nil, fmt.Errorf("the path %s is too long for a socket", path)
	}
	unlock, busy, err := lockFile(filepath.Join(dir, name+".lock"))
	if busy {
		return nil, errTaken
	}
	if err != nil {
		return nil, err
	}
	if err := os.Remove(path); err != nil && !os.IsNotExist(err) {
		unlock()
		return nil, err
	}
	l, err := net.ListenUnix("unix", &net.UnixAddr{Name: path, Net: "unix"})
	if err != nil {
		unlock()
		return nil, err
	}
	if err := os.Chmod(path, 0o600); err != nil {
		_ = l.Close()
		unlock()
		return nil, err
	}
	d := &door{m: m, listener: l, unlock: unlock, limits: newLimits()}
	d.wg.Go(d.serve)
	return d, nil
}

func (d *door) address() string {
	if d == nil {
		return ""
	}
	return d.listener.Addr().String()
}

func (d *door) close() {
	_ = d.listener.Close()
	d.mu.Lock()
	for _, c := range d.callers {
		_ = c.conn.Close()
	}
	d.mu.Unlock()
	d.wg.Wait()
	d.unlock()
}

func (d *door) serve() {
	for {
		conn, err := d.listener.AcceptUnix()
		if errors.Is(err, net.ErrClosed) {
			return
		}
		if err != nil {
			time.Sleep(50 * time.Millisecond) // Out of files, most likely.
			continue
		}
		c := &caller{conn: conn}
		d.mu.Lock()
		strangers := 0
		for _, o := range d.callers {
			strangers += boolInt(o.token == "")
		}
		if strangers >= maxStrangers {
			// Whoever has something to say says it at once, so the one who waited longest goes.
			i := slices.IndexFunc(d.callers, func(o *caller) bool { return o.token == "" })
			_ = d.callers[i].conn.Close()
			d.callers = slices.Delete(d.callers, i, i+1)
		}
		d.callers = append(d.callers, c)
		d.mu.Unlock()
		d.wg.Go(func() {
			defer func() {
				d.mu.Lock()
				d.callers = slices.DeleteFunc(d.callers, func(o *caller) bool { return o == c })
				d.mu.Unlock()
				_ = conn.Close()
			}()
			d.welcome(c)
		})
	}
}

func (d *door) welcome(c *caller) {
	var err error
	if c.pid, err = checkPeer(c.conn); err != nil {
		return
	}
	r := bufio.NewReaderSize(c.conn, 4096)
	_ = c.conn.SetDeadline(time.Now().Add(strangerWait))
	for {
		line, err := readLine(r, maxRequest)
		if err != nil && !errors.Is(err, errTooLong) {
			return
		}
		var reply doorReply
		if err != nil {
			reply.Error = &Refusal{Code: "too_long", Message: "That is too long."}
		} else {
			reply = d.answer(c, line)
		}
		out, e := json.Marshal(reply)
		if e != nil {
			return
		}
		_ = c.conn.SetDeadline(time.Now().Add(doorWait))
		// Somebody who was not let in gets one answer.
		if _, e := c.conn.Write(append(out, '\n')); e != nil || err != nil || c.token == "" {
			return
		}
	}
}

func (d *door) answer(c *caller, line []byte) doorReply {
	var req doorRequest
	if err := json.Unmarshal(line, &req); err != nil {
		return doorReply{Error: &Refusal{Code: "bad_request", Message: "This is not a request."}}
	}
	if err := d.letIn(c, req.Token); err != nil {
		return replyOf(nil, err)
	}
	weight := 1
	if v := findVerb(req.Verb); v != nil {
		weight = v.weight(req.Args)
	}
	if wait := d.limits.take(req.Verb, weight); wait > 0 {
		return doorReply{Error: &Refusal{Code: "too_fast", Message: fmt.Sprintf("Too many of these in a short time. Try again in %d seconds.", int(wait.Seconds())+1)}}
	}
	data, err := d.m.run(d.m.ctx, req.Verb, req.Args)
	return replyOf(data, err)
}

var errOutside = refuse("forbidden", "Only the manager on duty may do this, from their own pane.")

// letIn checks that a caller is the manager on duty: they know the token, and run in the manager's pane.
func (d *door) letIn(c *caller, token string) error {
	d.m.mu.Lock()
	var on post
	if d.m.st.Post != nil {
		on = *d.m.st.Post
	}
	d.m.mu.Unlock()
	if on.Token != "" && subtle.ConstantTimeCompare([]byte(on.Token), []byte(token)) == 1 {
		if c.token == token {
			return nil // They were asked before.
		}
		if on.Window == "" {
			return refuse("not_ready", "You are still being started. Try again in a moment.")
		}
		if err := d.m.sitsIn(c.pid, on); err != nil {
			return err
		}
		d.mu.Lock()
		defer d.mu.Unlock()
		inside := 0
		for _, o := range d.callers {
			inside += boolInt(o.token != "" && o != c)
		}
		if inside >= maxGuests {
			return refuse("too_fast", "Too many calls at once. Try again in a moment.")
		}
		c.token = token
		return nil
	}
	d.mu.Lock()
	defer d.mu.Unlock()
	c.token = ""
	return errOutside
}

// sitsIn checks that a process runs in the pane of the hired agent. Where nobody can say so, the token has to do.
func (m *Manager) sitsIn(pid int, on post) error {
	if pid <= 0 || m.o.Daemon == nil {
		return nil
	}
	ctx, cancel := context.WithTimeout(m.ctx, askWait)
	defer cancel()
	var out struct {
		Pane    bool   `json:"pane"`
		Window  string `json:"window"`
		PeerPID int    `json:"peer_pid"`
	}
	err := m.o.Daemon.Call(ctx, "pane-grants", map[string]any{"peer_pid": pid}, &out)
	switch code := codeOf(err); {
	case err != nil && code == "":
		return refuse("no_answer", "TUIOS does not answer, so nobody can tell who is calling. Try again in a moment.")
	case err != nil && code != "unknown_verb" && code != "invalid_params", err == nil && out.PeerPID == pid && !out.Pane:
		return errOutside
	case err == nil && out.PeerPID == pid && out.Window != "" && out.Window != "unknown":
		if out.Window != on.Window {
			return errOutside
		}
		return nil
	}
	// A TUIOS that does not know the question. The processes above the caller tell it too, where the system shows them.
	for range 64 {
		if on.PID == 0 || pid == on.PID {
			return nil
		}
		up, ok := parentOf(pid)
		if !ok {
			return nil
		}
		if up <= 1 {
			break
		}
		pid = up
	}
	return errOutside
}

// parentOf reads the parent of a process from /proc. ok is false where there is none.
func parentOf(pid int) (parent int, ok bool) {
	stat, err := os.ReadFile(fmt.Sprintf("/proc/%d/stat", pid))
	if err != nil {
		return 0, false
	}
	// The name of the program stands in brackets and may hold anything.
	fields := strings.Fields(string(stat[bytes.LastIndexByte(stat, ')')+1:]))
	if len(fields) < 2 {
		return 0, false
	}
	parent, err = strconv.Atoi(fields[1])
	return parent, err == nil
}

func replyOf(data any, err error) doorReply {
	if err != nil {
		r := (*Refusal)(nil)
		if !errors.As(err, &r) {
			r = &Refusal{Code: "failed", Message: err.Error()}
			if errors.Is(err, ErrOff) {
				r.Code = "off"
			}
		}
		return doorReply{Error: r}
	}
	raw, err := json.Marshal(data)
	if err != nil {
		return doorReply{Error: &Refusal{Code: "failed", Message: err.Error()}}
	}
	return doorReply{Data: raw}
}

var errTooLong = errors.New("the line is too long")

// readLine reads one line of at most limit bytes. After errTooLong the rest of that line is gone, up to a point.
func readLine(r *bufio.Reader, limit int) ([]byte, error) {
	var line []byte
	long := false
	for skipped := 0; ; {
		part, err := r.ReadSlice('\n')
		if long {
			skipped += len(part)
		} else if len(line)+len(part) > limit+1 {
			long, line = true, nil
		} else {
			line = append(line, part...)
		}
		switch {
		case errors.Is(err, bufio.ErrBufferFull):
			if skipped > 16*limit {
				return nil, io.ErrShortBuffer
			}
			continue
		case err != nil && !(errors.Is(err, io.EOF) && len(bytes.TrimSpace(line)) > 0):
			return nil, err
		case long:
			return nil, errTooLong
		}
		return bytes.TrimSpace(line), nil
	}
}

// limits keep a manager who runs in circles from flooding the keep.
type limits struct {
	mu      sync.Mutex
	buckets map[string]*bucket
	now     func() time.Time
}

type bucket struct {
	size, perMinute, left float64
	at                    time.Time
}

func newLimits() limits {
	b := func(size, perMinute float64) *bucket { return &bucket{size: size, perMinute: perMinute, left: size} }
	return limits{now: time.Now, buckets: map[string]*bucket{"read": b(30, 60), "change": b(40, 40), "name": b(maxBatch, 30), "speak": b(5, 10), "show_way": b(4, 10)}}
}

// take gives how long to wait, or 0 when the verb may run now. weight is how many changes it is.
func (l *limits) take(name string, weight int) time.Duration {
	class := "change"
	if v := findVerb(name); v != nil && v.reads {
		class = "read"
	} else if v != nil && l.buckets[v.name] != nil {
		class = v.name
	}
	l.mu.Lock()
	defer l.mu.Unlock()
	b, now := l.buckets[class], l.now()
	if !b.at.IsZero() {
		b.left = min(b.size, b.left+now.Sub(b.at).Minutes()*b.perMinute)
	}
	b.at = now
	if need := float64(weight); b.left < need {
		return max(time.Duration((need-b.left)/b.perMinute*float64(time.Minute)), 1)
	}
	b.left -= float64(weight)
	return 0
}

// errTurnedAway says that the door closed before there was an answer.
var errTurnedAway = errors.New("turned away")

// ask sends one line and reads one.
func ask(ctx context.Context, socket string, line []byte) ([]byte, error) {
	d := net.Dialer{Timeout: 3 * time.Second}
	c, err := d.DialContext(ctx, "unix", socket)
	if err != nil {
		return nil, errNoKeep
	}
	defer c.Close()
	_ = c.SetDeadline(time.Now().Add(2 * doorWait))
	if _, err := c.Write(line); err != nil {
		return nil, errTurnedAway
	}
	answer, err := readLine(bufio.NewReaderSize(c, 64<<10), maxReply)
	if errors.Is(err, io.EOF) || errors.Is(err, syscall.ECONNRESET) {
		return nil, errTurnedAway
	}
	return answer, err
}

// errNoKeep says that nobody listens.
var errNoKeep = errors.New("the keep does not answer. Is Quarter-Life running?")

// knock sends one request from the agent's pane to the bridge.
func knock(ctx context.Context, name string, args json.RawMessage) (json.RawMessage, error) {
	socket, token := os.Getenv(envSocket), os.Getenv(envToken)
	if socket == "" || token == "" {
		return nil, refuse("forbidden", "This works only in the manager's own pane, which Quarter-Life starts.")
	}
	line, err := json.Marshal(doorRequest{Token: token, Verb: name, Args: args})
	if err != nil {
		return nil, refuse("bad_request", "The parameters are not JSON.")
	}
	if len(line) > maxRequest {
		return nil, refuse("too_long", "That is too long.")
	}
	var answer []byte
	for try := time.Duration(1); ; try++ {
		if answer, err = ask(ctx, socket, append(line, '\n')); err == nil {
			break
		}
		// Closed without a word: many others stood at the door, and this request was not read.
		if !errors.Is(err, errTurnedAway) || try > 5 || ctx.Err() != nil {
			return nil, errNoKeep
		}
		time.Sleep(try * 40 * time.Millisecond)
	}
	var reply doorReply
	if err := json.Unmarshal(answer, &reply); err != nil {
		return nil, fmt.Errorf("the keep gave an answer that is none: %w", err)
	}
	if reply.Error != nil {
		return nil, reply.Error
	}
	return reply.Data, nil
}
