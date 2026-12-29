// Package hub serves the game over a WebSocket, as docs/PROTOCOL.md describes.
package hub

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/json"
	"errors"
	"net"
	"net/http"
	"net/netip"
	"sync"
	"time"

	"github.com/coder/websocket"

	"quarterlife/internal/voice"
	"quarterlife/internal/world"
)

// Version is the version of the bridge.
const Version = "0.1.0"

// Protocol is the version of docs/PROTOCOL.md.
const Protocol = 1

// Backend is the TUIOS side.
type Backend interface {
	// Join calls first with what a new game has to know, and then sink with every message after that.
	// Neither blocks.
	Join(first func(world.Tuios, []world.Message), sink func(world.Message))
	Leave()
	Watch(windows []string)
	Say(ctx context.Context, reqID, window, text string) (map[string]any, error)
	Peek(window string)
	Respond(ctx context.Context, r world.Response) (map[string]any, error)
	ReadAnswer(ctx context.Context, reqID, window string) error
	Term(window, data string) error
	Interrupt(ctx context.Context, window string) error
	// Voice returns the voice of the manager, or of the agent in a window.
	Voice(window string) (int, bool)
	// Order passes a request to the manager as the game sent it.
	Order(ctx context.Context, kind string, message json.RawMessage) (any, error)
}

// Speaker is the voice engine.
type Speaker interface {
	Status() voice.Status
	Say(ctx context.Context, text string, voice int) (*voice.Speech, error)
	Hear(ctx context.Context, pcm []int16, rate int) (string, error)
}

// Hub serves one game at a time.
type Hub struct {
	// Demo is told to the game. Some times of a demo lie further back than the demo runs.
	Demo bool

	backend Backend
	speaker Speaker

	seat sync.Mutex // held by the one game that is connected

	mu   sync.Mutex
	game *game
	// A token opens one connection. The next one is told to the game in its hello, and the old one counts until the game
	// has said something: a line that breaks before that must not lock the game out.
	token, next string
	met         chan struct{} // closed when the first token is used up
}

// New returns a hub with a new random token.
func New(b Backend, s Speaker) *Hub {
	return &Hub{backend: b, speaker: s, token: rand.Text(), met: make(chan struct{})}
}

// Token is what the next game has to show.
func (h *Hub) Token() string {
	h.mu.Lock()
	defer h.mu.Unlock()
	return h.token
}

// Met is closed as soon as a game used the token that the hub began with.
func (h *Hub) Met() <-chan struct{} { return h.met }

// Listen opens a port on the loopback interface. port 0 picks a free one.
func Listen(port int) (net.Listener, error) {
	return net.ListenTCP("tcp4", &net.TCPAddr{IP: net.IPv4(127, 0, 0, 1), Port: port})
}

// URL is where a game reaches the hub on l.
func URL(l net.Listener) string { return "ws://" + l.Addr().String() + "/ws" }

// Serve answers on l until ctx ends and the game has been told so.
func (h *Hub) Serve(ctx context.Context, l net.Listener) error {
	srv := &http.Server{
		Handler:           h,
		ReadHeaderTimeout: 5 * time.Second,
		BaseContext:       func(net.Listener) context.Context { return ctx },
	}
	done := context.AfterFunc(ctx, func() { _ = srv.Close() })
	defer done()
	if err := srv.Serve(l); !errors.Is(err, http.ErrServerClosed) {
		return err
	}
	h.seat.Lock() // For good, so no game sits down any more.
	return nil
}

func (h *Hub) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	switch {
	case r.URL.Path != "/ws":
		http.NotFound(w, r)
		return
	case !loopback(r.RemoteAddr):
		http.Error(w, "only this machine", http.StatusForbidden)
		return
	case len(r.Header.Values("Origin")) > 0:
		// Every browser sends one. The game does not.
		http.Error(w, "not for browsers", http.StatusForbidden)
		return
	case !h.allowed(r.URL.Query().Get("token")):
		http.Error(w, "wrong token", http.StatusUnauthorized)
		return
	case !h.seat.TryLock():
		http.Error(w, "a game is already connected", http.StatusConflict)
		return
	}
	defer h.seat.Unlock()
	next, ok := h.admit(r.URL.Query().Get("token"))
	if !ok { // Another one used it up on the way to the seat.
		http.Error(w, "wrong token", http.StatusUnauthorized)
		return
	}
	conn, err := websocket.Accept(w, r, &websocket.AcceptOptions{CompressionMode: websocket.CompressionDisabled})
	if err != nil {
		return // Accept has answered.
	}
	g := newGame(h, conn)
	h.seated(g)
	g.run(r.Context(), next)
	h.seated(nil)
}

func (h *Hub) seated(g *game) {
	h.mu.Lock()
	defer h.mu.Unlock()
	h.game = g
}

// admit returns the token for the connection after the one that token opens.
func (h *Hub) admit(token string) (next string, ok bool) {
	if !h.allowed(token) {
		return "", false
	}
	h.mu.Lock()
	defer h.mu.Unlock()
	h.token, h.next = token, rand.Text()
	return h.next, true
}

// spend ends the token that opened the current connection.
func (h *Hub) spend() {
	h.mu.Lock()
	defer h.mu.Unlock()
	if h.next == "" {
		return
	}
	h.token, h.next = h.next, ""
	select {
	case <-h.met:
	default:
		close(h.met)
	}
}

func loopback(addr string) bool {
	ap, err := netip.ParseAddrPort(addr)
	return err == nil && ap.Addr().Unmap().IsLoopback()
}

// allowed compares digests, so the time says nothing about the token, not even its length.
func (h *Hub) allowed(token string) bool {
	h.mu.Lock()
	defer h.mu.Unlock()
	got, now, next := sha256.Sum256([]byte(token)), sha256.Sum256([]byte(h.token)), sha256.Sum256([]byte(h.next))
	return subtle.ConstantTimeCompare(now[:], got[:]) == 1 || h.next != "" && subtle.ConstantTimeCompare(next[:], got[:]) == 1
}

// Tell sends a message to the game, when there is one.
func (h *Hub) Tell(m world.Message) {
	h.mu.Lock()
	g := h.game
	h.mu.Unlock()
	if g != nil {
		g.queue.put(m)
	}
}

func voiceOf(s voice.Status) world.Voice {
	return world.Voice{TTS: s.TTS, STT: s.STT, Engine: s.Engine}
}
