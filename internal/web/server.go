package web

import (
	"context"
	"crypto/rand"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/netip"
	"strings"
	"sync/atomic"
	"time"

	"quarterlife/internal/hub"
)

const (
	// readTime is for a request. It comes from the same machine, so it is quick.
	readTime = 6 * time.Second
	// writeTime is for a file of the pack. A page that is busy with unpacking reads slowly.
	writeTime = 5 * time.Minute
	idleTime  = 2 * time.Minute
	// mostTurnedAway is how many are told at the same time why they do not get in. That waits for them to hang up.
	mostTurnedAway = 32
)

// Options says what a Server serves.
type Options struct {
	Pack *Pack
	// Hub is the bridge behind the page. Without one the page plays Fixture, or what the pack was made with.
	Hub     *hub.Hub
	Fixture string
	// Say tells the person in the terminal what they should know.
	Say func(text string)
}

// Server is the web server for the browser of one person.
type Server struct {
	o       Options
	host    string // 127.0.0.1:PORT
	list    []byte // instead of the pack.json of the pack, when it is not nil
	door    *door
	turned  chan struct{}       // a semaphore
	playing atomic.Pointer[int] // the number of the token whose line is open
}

// New returns a server for the port that l listens on.
func New(o Options, l net.Listener) (*Server, error) {
	port := l.Addr().(*net.TCPAddr).Port
	s := &Server{o: o, host: fmt.Sprintf("127.0.0.1:%d", port), door: &door{now: time.Now}, turned: make(chan struct{}, mostTurnedAway)}
	if s.o.Say == nil {
		s.o.Say = func(string) {}
	}
	if o.Fixture != "" {
		var err error
		if s.list, err = o.Pack.withArgs([]string{"--fixture=" + o.Fixture}); err != nil {
			return nil, err
		}
	}
	return s, nil
}

// URL is where the page is. Without a key it only helps a tab that was in before.
func (s *Server) URL() string { return "http://" + s.host + "/" }

// Address is a URL that lets one page in, once and soon. The part before the key is another one each time: a browser loads
// nothing when only the key changes, for example when the person puts a new address into the tab that they have.
func (s *Server) Address() string {
	if s.o.Hub == nil {
		return s.URL()
	}
	return s.URL() + "?" + strings.ToLower(rand.Text()[:4]) + "#" + s.door.newKey()
}

// Serve answers on l until ctx ends and the game has been told so.
func (s *Server) Serve(ctx context.Context, l net.Listener) error {
	srv := &http.Server{
		Handler:      s,
		ReadTimeout:  readTime,
		WriteTimeout: writeTime,
		IdleTimeout:  idleTime,
		ConnState:    new(crowd).follow,
		BaseContext:  func(net.Listener) context.Context { return ctx },
		// Every answer comes from ServeHTTP, also the one to OPTIONS *.
		DisableGeneralOptionsHandler: true,
	}
	defer context.AfterFunc(ctx, func() { _ = srv.Close() })()
	if err := srv.Serve(&guard{Listener: l, say: s.o.Say}); !errors.Is(err, http.ErrServerClosed) {
		return err
	}
	if s.o.Hub != nil {
		s.o.Hub.Shut()
	}
	return nil
}

func (s *Server) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	protect(w.Header(), s.host)
	if name, _, _ := strings.Cut(r.Host, ":"); name == "localhost" {
		refuse(w, http.StatusForbidden, "Open "+s.URL()+" instead. The name localhost can also lead to a program of somebody else.")
		return
	}
	// Any other Host is a name that somebody lets point here.
	if !loopback(r.RemoteAddr) || r.Host != s.host || !fromHere(r, true) || foreign(r) {
		refuse(w, http.StatusForbidden, "Only the page itself may ask here.")
		return
	}
	if r.Header.Get("Service-Worker") != "" {
		refuse(w, http.StatusForbidden, "Nothing here is a service worker.")
		return
	}
	if strings.HasPrefix(r.Header.Get("Sec-Purpose"), "prefetch") {
		refuse(w, http.StatusServiceUnavailable, "Not ahead of time.")
		return
	}
	live := s.o.Hub != nil
	switch {
	case r.URL.Path == "/bridge.json" && live:
		if only(w, r, http.MethodGet, http.MethodHead) {
			answer(w, http.StatusOK, map[string]any{"bridge": hub.Version, "demo": s.o.Hub.Demo})
		}
	case r.URL.Path == "/enter" && live:
		s.enter(w, r)
	case r.URL.Path == "/ws" && live:
		s.line(w, r)
	default:
		s.file(w, r)
	}
}

// protect sets what every answer has, also a refusal.
func protect(h http.Header, host string) {
	h.Set("Content-Security-Policy", "default-src 'none'; script-src 'self' 'wasm-unsafe-eval'; worker-src 'self'; "+
		"connect-src 'self' ws://"+host+"; style-src 'self'; font-src 'self'; "+ // Not every browser takes 'self' for that.
		"img-src 'self' data: blob:; media-src 'self' blob:; base-uri 'none'; form-action 'none'; frame-ancestors 'none'")
	h.Set("Cross-Origin-Opener-Policy", "same-origin")
	h.Set("Cross-Origin-Embedder-Policy", "require-corp")
	h.Set("Cross-Origin-Resource-Policy", "same-origin")
	h.Set("X-Content-Type-Options", "nosniff")
	h.Set("X-Frame-Options", "DENY")
	h.Set("Referrer-Policy", "same-origin")
	h.Set("Permissions-Policy", "microphone=(self), camera=(), geolocation=(), display-capture=(), usb=(), serial=(), hid=(), payment=()")
	h.Set("Cache-Control", "no-store")
}

func loopback(addr string) bool {
	ap, err := netip.ParseAddrPort(addr)
	return err == nil && ap.Addr().Unmap().IsLoopback()
}

// fromHere says whether a request comes from our own page. A browser leaves the origin out when it loads a file; orNone
// lets that pass.
func fromHere(r *http.Request, orNone bool) bool {
	origin := r.Header.Values("Origin")
	return len(origin) == 0 && orNone || len(origin) == 1 && origin[0] == "http://"+r.Host
}

// foreign says whether the browser marked a request as one that another page makes. A link that opens ours is fine.
func foreign(r *http.Request) bool {
	switch r.Header.Get("Sec-Fetch-Site") {
	case "", "none", "same-origin":
		return false
	}
	return r.Method != http.MethodGet || r.Header.Get("Sec-Fetch-Mode") != "navigate" || r.Header.Get("Sec-Fetch-Dest") != "document"
}

func (s *Server) enter(w http.ResponseWriter, r *http.Request) {
	if !only(w, r, http.MethodPost) {
		return
	}
	if !fromHere(r, false) {
		refuse(w, http.StatusForbidden, "Only the page itself may ask here.")
		return
	}
	body, err := io.ReadAll(http.MaxBytesReader(w, r.Body, maxSecret))
	if err != nil {
		refuse(w, http.StatusBadRequest, "That is no key.")
		return
	}
	token, fresh, no := s.door.enter(strings.TrimSpace(string(body)))
	switch {
	case no == used:
		s.o.Hub.Dismiss(over)
		s.o.Say("The address was used twice: you opened it twice, or a program on this machine read it. Everybody is out now.\nPress Enter for a new address.")
	case fresh:
		s.o.Say("A browser came in with the address.")
	}
	if no != nil {
		answer(w, no.status, no)
		return
	}
	answer(w, http.StatusOK, map[string]string{"token": token})
}

func (s *Server) line(w http.ResponseWriter, r *http.Request) {
	if !only(w, r, http.MethodGet) {
		return
	}
	if !fromHere(r, false) {
		refuse(w, http.StatusForbidden, "Only the page itself may ask here.")
		return
	}
	// Whoever sits there only has to stand up for a real one.
	if !strings.EqualFold(r.Header.Get("Upgrade"), "websocket") {
		refuse(w, http.StatusUpgradeRequired, "This is a WebSocket.")
		return
	}
	token := r.URL.Query().Get("token")
	number, err := s.door.open(token)
	if err == nil {
		me := &number
		if before := s.playing.Swap(me); before != nil && *before != number {
			s.o.Say("The game goes on in another tab.")
		}
		err = s.o.Hub.Play(w, r, token, func() error { return s.door.counts(number) })
		s.playing.CompareAndSwap(me, nil)
	}
	var why *hub.Refusal
	if !errors.As(err, &why) {
		return
	}
	select {
	case s.turned <- struct{}{}:
		defer func() { <-s.turned }()
		hub.TurnAway(w, r, why)
	default:
		refuse(w, http.StatusUnauthorized, why.Why)
	}
}

func (s *Server) file(w http.ResponseWriter, r *http.Request) {
	if !only(w, r, http.MethodGet, http.MethodHead) {
		return
	}
	name := strings.TrimPrefix(r.URL.Path, "/")
	if name == "" {
		name = page
	}
	f, st, err := s.o.Pack.open(name)
	if err != nil {
		refuse(w, http.StatusNotFound, "There is nothing here.")
		return
	}
	defer f.Close()
	h := w.Header()
	h.Set("Content-Type", typeOf(name))
	// The browser keeps it, and asks each time whether it is still the same.
	h.Set("Cache-Control", "no-cache")
	if name == packList && s.list != nil {
		_, _ = w.Write(s.list)
		return
	}
	h.Set("Etag", fmt.Sprintf(`"%x-%x"`, st.Size(), st.ModTime().UnixNano()))
	r.Header.Del("Range")
	http.ServeContent(w, r, name, time.Time{}, f)
}

// only refuses every other method.
func only(w http.ResponseWriter, r *http.Request, methods ...string) bool {
	for _, m := range methods {
		if r.Method == m {
			return true
		}
	}
	w.Header().Set("Allow", strings.Join(methods, ", "))
	refuse(w, http.StatusMethodNotAllowed, "Not like this.")
	return false
}

func refuse(w http.ResponseWriter, status int, text string) {
	w.Header().Set("Content-Type", "text/plain; charset=utf-8")
	w.WriteHeader(status)
	_, _ = io.WriteString(w, text+"\n")
}

func answer(w http.ResponseWriter, status int, data any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(data)
}
