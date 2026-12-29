package web

import (
	"fmt"
	"net"
	"net/http"
	"slices"
	"sync"
)

// mostConns is far more than the tabs of one person need. A browser opens six for each address.
const mostConns = 64

// guard hangs up on other users of this machine before they say anything.
type guard struct {
	net.Listener
	say  func(string)
	once sync.Once
}

func (g *guard) Accept() (net.Conn, error) {
	for {
		c, err := g.Listener.Accept()
		if err != nil {
			return nil, err
		}
		uid, strange := stranger(c)
		if !strange {
			return c, nil
		}
		if uid >= 0 {
			g.once.Do(func() {
				g.say(fmt.Sprintf("Another user of this machine (number %d) knocks at the keep. The door stays shut.", uid))
			})
		}
		_ = c.Close()
	}
}

// crowd holds the connections, the one that has been quiet the longest first. When there are too many, that one has to go,
// so nobody can keep the person out by holding all of them. A line that a game has opened does not count.
type crowd struct {
	mu    sync.Mutex
	conns []net.Conn
}

func (c *crowd) follow(conn net.Conn, state http.ConnState) {
	c.mu.Lock()
	defer c.mu.Unlock()
	c.conns = slices.DeleteFunc(c.conns, func(o net.Conn) bool { return o == conn })
	if state == http.StateHijacked || state == http.StateClosed {
		return
	}
	c.conns = append(c.conns, conn)
	if len(c.conns) > mostConns {
		_ = c.conns[0].Close() // The server hears of it and says so with StateClosed.
		c.conns = c.conns[1:]
	}
}
