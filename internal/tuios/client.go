package tuios

import (
	"context"
	"encoding/json"
	"errors"
	"strings"
	"sync"
	"time"
)

const (
	maxIdle     = 4
	busyRetries = 3
)

// Client calls verbs. Each call has a connection of its own while it runs, so a slow one never holds up another.
type Client struct {
	path string

	mu     sync.Mutex
	idle   []*Conn
	closed bool
	// lacks holds what this daemon refused because it does not know it: a verb, or a verb and a parameter.
	lacks map[string]error
}

// optional is a parameter that the daemon may not know.
type optional struct{ value any }

// MarshalJSON writes the value alone.
func (o optional) MarshalJSON() ([]byte, error) { return json.Marshal(o.value) }

// Optional marks the value of a parameter that is left out when the daemon is too old to know it. Never mark one that
// guards something, such as if_session_id, unless the same was checked in another way right before.
func Optional(value any) any { return optional{value} }

// New returns a client of the daemon at path. It connects on the first call.
func New(path string) *Client { return &Client{path: path, lacks: map[string]error{}} }

// Path is the socket of the daemon.
func (c *Client) Path() string { return c.path }

// Forget drops what is known about the daemon. Call it when one comes back, because it may be another version.
func (c *Client) Forget() {
	c.mu.Lock()
	defer c.mu.Unlock()
	clear(c.lacks)
}

func (c *Client) lack(what string) error {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.lacks[what]
}

func (c *Client) learn(what string, err error) {
	c.mu.Lock()
	defer c.mu.Unlock()
	c.lacks[what] = err
}

// known returns params without what this daemon does not know.
func (c *Client) known(verb string, params Params) Params {
	out := make(Params, len(params))
	for name, v := range params {
		if _, may := v.(optional); !may || c.lack(verb+" "+name) == nil {
			out[name] = v
		}
	}
	return out
}

// unknownParam returns the parameter that a daemon refused because its verb has none of that name, or "". A value that
// it does not take is refused with the same code, and only the words say which of the two it is.
func unknownParam(err error) string {
	var e *Error
	if errors.As(err, &e) && e.Code == "invalid_params" && e.Hint != nil && strings.Contains(e.Message, "has no parameter") {
		return e.Hint.Param
	}
	return ""
}

// Call sends one verb. It repeats a request only when the daemon certainly did nothing with it. What the daemon turned
// out not to know, a verb or a parameter that is Optional, it is not asked again until Forget.
func (c *Client) Call(ctx context.Context, verb string, params Params, out any) error {
	if err := c.lack(verb); err != nil {
		return err
	}
	for {
		sent := c.known(verb, params)
		err := c.patient(ctx, verb, sent, out)
		name := unknownParam(err)
		if _, may := sent[name].(optional); may {
			c.learn(verb+" "+name, err) // A refusal names one parameter, so there may be another.
			continue
		}
		if Code(err) == "unknown_verb" {
			c.learn(verb, err)
		}
		return err
	}
}

// patient asks again when the daemon is busy.
func (c *Client) patient(ctx context.Context, verb string, params Params, out any) error {
	pause := 100 * time.Millisecond
	for try := 0; ; try++ {
		err := c.once(ctx, verb, params, out)
		code := Code(err)
		if (code != "busy" && code != "too_many_connections") || try == busyRetries {
			return err
		}
		select {
		case <-ctx.Done():
			return ctx.Err()
		case <-time.After(pause):
		}
		pause *= 2
	}
}

func (c *Client) once(ctx context.Context, verb string, params Params, out any) error {
	for {
		conn, reused, err := c.take(ctx)
		if err != nil {
			return err
		}
		err = conn.Call(ctx, verb, params, out)
		if !conn.broken {
			c.give(conn)
			return err
		}
		if reused && !conn.wrote && ctx.Err() == nil {
			continue // The daemon had closed the idle connection.
		}
		return err
	}
}

func (c *Client) take(ctx context.Context) (conn *Conn, reused bool, err error) {
	c.mu.Lock()
	if n := len(c.idle); n > 0 {
		conn, c.idle = c.idle[n-1], c.idle[:n-1]
		c.mu.Unlock()
		return conn, true, nil
	}
	c.mu.Unlock()
	conn, err = Dial(ctx, c.path)
	return conn, false, err
}

func (c *Client) give(conn *Conn) {
	c.mu.Lock()
	defer c.mu.Unlock()
	if c.closed || len(c.idle) >= maxIdle {
		_ = conn.Close()
		return
	}
	c.idle = append(c.idle, conn)
}

// Close drops the idle connections.
func (c *Client) Close() {
	c.mu.Lock()
	defer c.mu.Unlock()
	c.closed = true
	for _, conn := range c.idle {
		_ = conn.Close()
	}
	c.idle = nil
}
