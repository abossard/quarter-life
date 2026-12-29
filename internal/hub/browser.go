package hub

import (
	"context"
	"errors"
	"net/http"
	"time"

	"github.com/coder/websocket"
)

// Refusal is why the game of a page is sent away, with the code that closes its line. After that it does not call again.
type Refusal struct {
	Code websocket.StatusCode
	Why  string // for the person, at most 123 bytes
}

func (r *Refusal) Error() string { return r.Why }

// ErrMoved is for a page whose person went on in another tab.
var ErrMoved = &Refusal{4001, "The game goes on in another tab."}

// StatusOver is for a page whose token does not count any more.
const StatusOver websocket.StatusCode = 4003

// standUp is how often a newcomer looks whether the seat is free.
const standUp = 20 * time.Millisecond

// farewell is what a game hears when its context ended.
func farewell(ctx context.Context) (websocket.StatusCode, string) {
	var r *Refusal
	if errors.As(context.Cause(ctx), &r) {
		return r.Code, r.Why
	}
	return websocket.StatusGoingAway, "the bridge is closing"
}

// Dismiss sends away the game of a page that is connected, if there is one. It does not wait for that.
func (h *Hub) Dismiss(why *Refusal) {
	h.mu.Lock()
	g := h.game
	h.mu.Unlock()
	if g != nil && g.leave != nil {
		g.leave(why)
	}
}

// Play lets the game of a page in and returns when it has left. The caller has checked who asks, and does not use
// ServeHTTP. A game that sits there has to stand up. token goes into the hello, for the next line of the same game.
// still gives a Refusal as soon as the newcomer is not welcome any more: a newer one may come while this one waits.
// After an error the request has no answer yet.
func (h *Hub) Play(w http.ResponseWriter, r *http.Request, token string, still func() error) error {
	if err := h.sit(r.Context(), still); err != nil {
		return err
	}
	defer h.seat.Unlock()
	conn, err := websocket.Accept(w, r, &websocket.AcceptOptions{CompressionMode: websocket.CompressionDisabled})
	if err != nil {
		return nil // Accept has answered.
	}
	ctx, leave := context.WithCancelCause(r.Context())
	defer leave(nil)
	g := newGame(h, conn)
	g.leave = leave
	h.seated(g)
	if err := still(); err != nil { // Until now nobody could dismiss them.
		leave(err)
	}
	g.run(ctx, token)
	h.seated(nil)
	return nil
}

func (h *Hub) sit(ctx context.Context, still func() error) error {
	tick := time.NewTicker(standUp)
	defer tick.Stop()
	for {
		if err := errors.Join(ctx.Err(), still()); err != nil {
			return err
		}
		if h.seat.TryLock() {
			return nil
		}
		h.Dismiss(ErrMoved)
		select {
		case <-tick.C:
		case <-ctx.Done():
		}
	}
}

// Shut waits until the game has left, and lets nobody in any more. It is for a server that calls Play, after its end.
func (h *Hub) Shut() { h.seat.Lock() }

// TurnAway tells the game of a page why it does not get in. A page cannot see with which status a WebSocket was refused.
func TurnAway(w http.ResponseWriter, r *http.Request, why *Refusal) {
	conn, err := websocket.Accept(w, r, &websocket.AcceptOptions{CompressionMode: websocket.CompressionDisabled})
	if err == nil {
		_ = conn.Close(why.Code, why.Why)
	}
}
