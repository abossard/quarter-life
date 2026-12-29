package tuios

import (
	"context"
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
}

// New returns a client of the daemon at path. It connects on the first call.
func New(path string) *Client { return &Client{path: path} }

// Path is the socket of the daemon.
func (c *Client) Path() string { return c.path }

// Call sends one verb. It repeats a request only when the daemon certainly did nothing with it.
func (c *Client) Call(ctx context.Context, verb string, params Params, out any) error {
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
