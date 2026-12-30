package hub

import (
	"context"
	"errors"
	"net/http"
	"net/http/httptest"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/coder/websocket"

	"quarterlife/internal/voice"
	"quarterlife/internal/world"
)

// The page's way in: the newest game that is welcome gets the seat, and each hears why it has to go.
func TestPlay(t *testing.T) {
	b := &fakeBackend{}
	h := New(b, &fakeSpeaker{status: voice.Status{}})
	unwelcome := &Refusal{4003, "Not you."}
	answers := make(chan error, 8)
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		err := h.Play(w, r, r.URL.Query().Get("token"), func() error {
			if r.URL.Query().Get("token") == "bad" {
				return unwelcome
			}
			return nil
		})
		var why *Refusal
		if errors.As(err, &why) {
			TurnAway(w, r, why)
		}
		answers <- err
	}))
	defer srv.Close()
	dial := func(token string) player {
		t.Helper()
		ctx, cancel := context.WithTimeout(t.Context(), 10*time.Second)
		defer cancel()
		// A page has an origin. The one who serves it has checked that.
		c, _, err := websocket.Dial(ctx, "ws"+strings.TrimPrefix(srv.URL, "http")+"/?token="+token, &websocket.DialOptions{HTTPHeader: http.Header{"Origin": {srv.URL}}})
		if err != nil {
			t.Fatal(err)
		}
		t.Cleanup(func() { _ = c.CloseNow() })
		return player{t, c}
	}
	closed := func(p player) websocket.StatusCode {
		t.Helper()
		ctx, cancel := context.WithTimeout(t.Context(), 10*time.Second)
		defer cancel()
		for {
			if _, _, err := p.c.Read(ctx); err != nil {
				return websocket.CloseStatus(err)
			}
		}
	}

	first := dial("one")
	if token := first.until("hello")["token"]; token != "one" {
		t.Errorf("hello has the token %v", token)
	}
	first.send(greeting)
	if code := closed(dial("bad")); code != 4003 {
		t.Errorf("somebody who is not welcome: %d", code)
	}
	first.send(`{"type":"peek","window":"w1"}`)
	first.until("prompt") // They did not disturb the first one.

	second := dial("two")
	if code := closed(first); code != ErrMoved.Code {
		t.Errorf("the first one: %d", code)
	}
	second.until("hello")
	h.Dismiss(unwelcome)
	if code := closed(second); code != 4003 {
		t.Errorf("the second one: %d", code)
	}
	h.Dismiss(unwelcome) // Nobody is there.
	for range 3 {
		select {
		case <-answers:
		case <-time.After(10 * time.Second):
			t.Fatal("somebody still sits there")
		}
	}
	h.Shut()
	b.mu.Lock()
	defer b.mu.Unlock()
	if b.left != 2 {
		t.Errorf("%d games left", b.left)
	}
}

// A game that was sent away has no hands any more, also when it does not read, so that it does not know yet.
func TestSentAwayMeansNow(t *testing.T) {
	b := &fakeBackend{}
	h := New(b, &fakeSpeaker{status: voice.Status{}})
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		_ = h.Play(w, r, "one", func() error { return nil })
	}))
	defer srv.Close()
	c, _, err := websocket.Dial(t.Context(), "ws"+strings.TrimPrefix(srv.URL, "http"), &websocket.DialOptions{HTTPHeader: http.Header{"Origin": {srv.URL}}})
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = c.CloseNow() }()
	p := player{t, c}
	p.until("hello")
	p.send(greeting)
	typed := func() string { b.mu.Lock(); defer b.mu.Unlock(); return b.typed }
	p.send(`{"type":"term","window":"w","data":"before "}`)
	for deadline := time.Now().Add(10 * time.Second); typed() == "" && time.Now().Before(deadline); {
		time.Sleep(time.Millisecond)
	}
	for i := range 20 { // Much more than the line takes, so its end cannot be told.
		b.emit(world.Prompt{Type: "prompt", Window: strconv.Itoa(i), Summary: strings.Repeat("x", 1<<20)})
	}
	time.Sleep(100 * time.Millisecond)
	h.Dismiss(ErrMoved)
	for range 200 {
		if c.Write(t.Context(), websocket.MessageText, []byte(`{"type":"term","window":"w","data":"after "}`)) != nil {
			break
		}
		time.Sleep(time.Millisecond)
	}
	h.Shut()
	if typed() != "before " {
		t.Errorf("they typed %.60q", typed())
	}
}
