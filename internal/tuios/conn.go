package tuios

import (
	"bufio"
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"sync"
	"time"
)

// Protocol is the version of the verb protocol that this client speaks.
const Protocol = 1

const dialTimeout = 3 * time.Second

// Error is a refusal from the daemon.
type Error struct {
	Code    string `json:"code"`
	Message string `json:"message"`
	Hint    *Hint  `json:"hint,omitempty"`
}

// Hint names what resolves an Error. Every field is optional.
type Hint struct {
	Command   string   `json:"command,omitempty"`
	Param     string   `json:"param,omitempty"`
	Detail    string   `json:"detail,omitempty"`
	Accepted  []string `json:"accepted,omitempty"`
	Available []string `json:"available,omitempty"`
}

func (e *Error) Error() string { return "tuios: " + e.Message + " (" + e.Code + ")" }

// Code returns the daemon's error code, or "" when err did not come from the daemon.
func Code(err error) string {
	var e *Error
	if errors.As(err, &e) {
		return e.Code
	}
	return ""
}

// Params are the parameters of a verb.
type Params map[string]any

type request struct {
	ID     int64  `json:"id"`
	Verb   string `json:"verb"`
	Params Params `json:"params,omitempty"`
}

type response struct {
	ID     json.RawMessage `json:"id"`
	Result json.RawMessage `json:"result"`
	Error  *Error          `json:"error"`
}

// Conn is one connection to the daemon. Calls on it run one after the other.
type Conn struct {
	nc net.Conn
	r  *bufio.Reader

	mu     sync.Mutex
	nextID int64
	broken bool
	// wrote is true once the last request left, after which it may have had an effect.
	wrote bool
}

func dialSocket(path string) (net.Conn, error) { return net.DialTimeout("unix", path, dialTimeout) }

// Dial opens a connection.
func Dial(ctx context.Context, path string) (*Conn, error) {
	d := net.Dialer{Timeout: dialTimeout}
	nc, err := d.DialContext(ctx, "unix", path)
	if err != nil {
		return nil, fmt.Errorf("%w at %s: %w", ErrNoDaemon, path, err)
	}
	return &Conn{nc: nc, r: bufio.NewReaderSize(nc, 64<<10)}, nil
}

// Close ends the connection, and a call that waits on it.
func (c *Conn) Close() error { return c.nc.Close() }

// Call sends one verb and decodes its result into out, which may be nil.
// When ctx ends first the connection is closed, because the reply would come out of step.
func (c *Conn) Call(ctx context.Context, verb string, params Params, out any) error {
	c.mu.Lock()
	defer c.mu.Unlock()
	if c.broken {
		return net.ErrClosed
	}
	c.nextID++
	id := c.nextID
	line, err := json.Marshal(request{ID: id, Verb: verb, Params: params})
	if err != nil {
		return err
	}
	stop := context.AfterFunc(ctx, func() { _ = c.nc.Close() })
	defer stop()

	fail := func(err error) error {
		c.broken = true
		_ = c.nc.Close()
		if ctx.Err() != nil {
			return ctx.Err()
		}
		return fmt.Errorf("%s: %w", verb, err)
	}
	c.wrote = false
	if _, err := c.nc.Write(append(line, '\n')); err != nil {
		return fail(err)
	}
	c.wrote = true
	reply, err := c.readLine()
	if err != nil {
		return fail(err)
	}
	var resp response
	if err := json.Unmarshal(reply, &resp); err != nil {
		return fail(err)
	}
	if resp.Error != nil {
		return resp.Error
	}
	if want := fmt.Sprint(id); string(resp.ID) != want {
		return fail(fmt.Errorf("the reply is for request %s, not %s", resp.ID, want))
	}
	if out == nil {
		return nil
	}
	return json.Unmarshal(resp.Result, out)
}

// readLine returns the next line that is not empty.
func (c *Conn) readLine() ([]byte, error) {
	for {
		line, err := c.r.ReadBytes('\n')
		if line = bytes.TrimSpace(line); len(line) > 0 && (err == nil || errors.Is(err, io.EOF)) {
			return line, nil
		}
		if err != nil {
			return nil, err
		}
	}
}
