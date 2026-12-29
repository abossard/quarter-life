package manager

import (
	"bytes"
	"cmp"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"time"
)

const (
	maxPeopleKept = 600
	maxRoomsKept  = 200
	maxUndo       = 20
	maxNameUndo   = 5
)

// Who gave a name or a look.
const (
	byBuiltin = "builtin"
	byManager = "manager"
	byPerson  = "person"
	// byVoice is a look that the manager made because the person said so. It is the person's own.
	byVoice = "voice"
)

// person is what is saved about somebody.
type person struct {
	Name
	By   string `json:"by"`
	Job  string `json:"job,omitempty"`
	Seen int64  `json:"seen"`
	// Asked says that the hired manager had the chance to give a better name.
	Asked bool       `json:"asked,omitempty"`
	Undo  []pastName `json:"undo,omitempty"`
	Face  *Face      `json:"face,omitempty"`
}

// Face is how a person looks and sounds. The bridge deals it, and it is kept with the name.
type Face struct {
	Avatar string `json:"avatar"`
	Voice  int    `json:"voice"`
}

// pastName is a name that undo can bring back.
type pastName struct {
	Name
	By string `json:"by"`
}

// pastLook is a look that undo can bring back.
type pastLook struct {
	Look Look   `json:"look"`
	By   string `json:"by"`
}

// roomState is what is saved about a room. It is found by the name of the session, so that one that is made again gets
// it back, and follows the id to another name.
type roomState struct {
	ID   string     `json:"id,omitempty"`
	Look Look       `json:"look"`
	By   string     `json:"by"`
	Rev  int        `json:"rev"`
	Seen int64      `json:"seen"`
	Undo []pastLook `json:"undo,omitempty"`
}

// post is the hired agent's pane, so that a bridge that starts again finds them.
type post struct {
	// Session is the name of their session, and SessionID finds it again when somebody renamed it.
	Session   string `json:"session"`
	SessionID string `json:"session_id"`
	Window    string `json:"window"`
	PID       int    `json:"pid"`
	Token     string `json:"token"`
	Launch    string `json:"launch"`
}

// home is the session that was made for the hired agent. Only that one goes when it is empty.
type home struct {
	Name string `json:"name"`
	ID   string `json:"id"`
}

// daemonState is everything that belongs to one daemon.
type daemonState struct {
	People  map[string]*person    `json:"people"`
	Rooms   map[string]*roomState `json:"rooms"`
	Post    *post                 `json:"post,omitempty"`
	Home    *home                 `json:"home,omitempty"`
	OwnName string                `json:"own_name,omitempty"`
}

func newDaemonState() *daemonState {
	return &daemonState{People: map[string]*person{}, Rooms: map[string]*roomState{}}
}

// stateFile is keep.json, which holds one daemonState for each daemon. Two bridges may use it at once.
type stateFile struct {
	path, daemon string
}

// errBroken says that a file was read and makes no sense. Every other error passes, and the file is good.
var errBroken = errors.New("broken")

func (f stateFile) read() (root, daemons *object, err error) {
	data, err := readFile(f.path)
	if err != nil {
		return nil, nil, err
	}
	if len(bytes.TrimSpace(data)) == 0 {
		return newObject(), newObject(), nil
	}
	if root, err = parseObject(data); err == nil {
		daemons, err = part(root, "daemons")
	}
	if err != nil {
		return nil, nil, fmt.Errorf("%w: %w", errBroken, err)
	}
	return root, daemons, nil
}

// load reads the part of this daemon. A broken file is put aside, never overwritten, and note says so.
func (f stateFile) load() (st *daemonState, note string, err error) {
	st = newDaemonState()
	_, daemons, err := f.read()
	if err == nil {
		if raw, ok := daemons.vals[f.daemon]; ok {
			if e := json.Unmarshal(raw, st); e != nil {
				err = fmt.Errorf("%w: %w", errBroken, e)
			}
		}
	}
	if errors.Is(err, errBroken) {
		return newDaemonState(), f.putAside(err), nil
	}
	if err != nil {
		return nil, "", err
	}
	if st.People == nil {
		st.People = map[string]*person{}
	}
	if st.Rooms == nil {
		st.Rooms = map[string]*roomState{}
	}
	for id, p := range st.People {
		if p == nil || p.Display == "" {
			delete(st.People, id)
		}
	}
	for name, r := range st.Rooms {
		if r == nil {
			delete(st.Rooms, name)
		}
	}
	return st, "", nil
}

func (f stateFile) putAside(err error) string {
	aside := fmt.Sprintf("%s.broken-%d", f.path, time.Now().Unix())
	for n := 2; ; n++ {
		if _, e := os.Lstat(aside); os.IsNotExist(e) {
			break
		}
		aside = fmt.Sprintf("%s.broken-%d-%d", f.path, time.Now().Unix(), n)
	}
	why := strings.TrimPrefix(err.Error(), errBroken.Error()+": ")
	if e := os.Rename(f.path, aside); e != nil {
		return fmt.Sprintf("%s is broken (%s) and could not be put aside: %s", filepath.Base(f.path), why, e)
	}
	return fmt.Sprintf("%s was broken (%s). It is now %s, and names and rooms start anew.", filepath.Base(f.path), why, filepath.Base(aside))
}

func part(o *object, key string) (*object, error) {
	raw, ok := o.vals[key]
	if !ok {
		return newObject(), nil
	}
	return parseObject(raw)
}

// save puts the part of this daemon into the file and leaves the others alone. note says when a broken file was in the way.
func (f stateFile) save(ctx context.Context, raw json.RawMessage) (note string, err error) {
	if err := os.MkdirAll(filepath.Dir(f.path), 0o700); err != nil {
		return "", err
	}
	unlock, err := lockSoon(ctx, f.path+".lock")
	if err != nil {
		return "", err
	}
	defer unlock()
	root, daemons, err := f.read()
	if errors.Is(err, errBroken) {
		note = f.putAside(err)
		root, daemons = newObject(), newObject()
	} else if err != nil {
		return "", err
	}
	daemons.set(f.daemon, raw)
	all, err := json.Marshal(daemons)
	if err != nil {
		return note, err
	}
	root.set("v", json.RawMessage("1"))
	root.set("daemons", all)
	out, err := json.Marshal(root)
	if err != nil {
		return note, err
	}
	return note, writeFile(f.path, append(out, '\n'))
}

// lockWait is how long saving waits for another program that writes the same file.
const lockWait = 3 * time.Second

// lockSoon takes a lock, or gives up after a while: a program that hangs with it must not hold the bridge up.
func lockSoon(ctx context.Context, path string) (unlock func(), err error) {
	for end := time.Now().Add(lockWait); ; time.Sleep(20 * time.Millisecond) {
		unlock, busy, err := lockFile(path)
		if err == nil {
			return unlock, nil
		}
		if !busy {
			return nil, err
		}
		if ctx.Err() != nil || time.Now().After(end) {
			return nil, fmt.Errorf("another program holds %s", path)
		}
	}
}

// trim forgets who and what was not seen for the longest time. Locked names and rooms with a look go last.
func (st *daemonState) trim() {
	if n := len(st.People) - maxPeopleKept; n > 0 {
		for _, id := range oldest(st.People, n, func(p *person) (bool, int64) { return p.Locked, p.Seen }) {
			delete(st.People, id)
		}
	}
	if n := len(st.Rooms) - maxRoomsKept; n > 0 {
		for _, name := range oldest(st.Rooms, n, func(r *roomState) (bool, int64) { return !r.Look.empty(), r.Seen }) {
			delete(st.Rooms, name)
		}
	}
}

func oldest[T any](all map[string]T, n int, rank func(T) (keep bool, seen int64)) []string {
	keys := make([]string, 0, len(all))
	for k := range all {
		keys = append(keys, k)
	}
	slices.SortFunc(keys, func(a, b string) int {
		ka, sa := rank(all[a])
		kb, sb := rank(all[b])
		if ka != kb {
			if ka {
				return 1
			}
			return -1
		}
		return cmp.Or(cmp.Compare(sa, sb), cmp.Compare(a, b))
	})
	return keys[:n]
}
