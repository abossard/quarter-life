package hub

import (
	"context"
	"encoding/binary"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"net/url"
	"reflect"
	"slices"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/coder/websocket"

	"quarterlife/internal/manager"
	"quarterlife/internal/voice"
	"quarterlife/internal/world"
)

// fakeBackend notes what it is asked.
type fakeBackend struct {
	mu      sync.Mutex
	sink    func(world.Message)
	watched []string
	answers []world.Response
	typed   string
	orders  []string
	left    int
	block   chan struct{} // Say waits for it when it is set.
}

func (b *fakeBackend) Join(first func(world.Tuios, []world.Message), sink func(world.Message)) {
	b.mu.Lock()
	defer b.mu.Unlock()
	first(world.Tuios{Connected: true, Version: "v9", Human: true}, []world.Message{world.World{Type: "world", Rev: 1, Sessions: []world.Session{}}})
	b.sink = sink
}

func (b *fakeBackend) Leave() {
	b.mu.Lock()
	defer b.mu.Unlock()
	b.sink = nil
	b.left++
}

func (b *fakeBackend) emit(m world.Message) {
	b.mu.Lock()
	defer b.mu.Unlock()
	if b.sink != nil {
		b.sink(m)
	}
}

func (b *fakeBackend) Watch(w []string) { b.mu.Lock(); b.watched = w; b.mu.Unlock() }

func (b *fakeBackend) Say(ctx context.Context, reqID, window, text string) (map[string]any, error) {
	if b.block != nil {
		select {
		case <-b.block:
		case <-ctx.Done():
			return nil, ctx.Err()
		}
	}
	b.emit(world.PromptStatus{Type: "prompt_status", ReqID: reqID, Window: window, Status: "queued"})
	return map[string]any{"id": "q1"}, nil
}

func (b *fakeBackend) Peek(window string) {
	b.emit(world.Prompt{Type: "prompt", Window: window})
}

func (b *fakeBackend) Respond(_ context.Context, r world.Response) (map[string]any, error) {
	b.mu.Lock()
	b.answers = append(b.answers, r)
	b.mu.Unlock()
	return nil, nil
}

func (b *fakeBackend) ReadAnswer(context.Context, string, string) error {
	return &world.Fault{Code: "no_answer", Message: "nothing yet"}
}
func (b *fakeBackend) Term(_, data string) error {
	b.mu.Lock()
	b.typed += data
	b.mu.Unlock()
	return nil
}

func (b *fakeBackend) Interrupt(context.Context, string) error {
	return errors.New("the wire broke")
}
func (b *fakeBackend) Voice(string) (int, bool) { return 42, true }

func (b *fakeBackend) Order(_ context.Context, kind string, message json.RawMessage) (any, error) {
	b.mu.Lock()
	defer b.mu.Unlock()
	b.orders = append(b.orders, kind+" "+string(message))
	if kind == "manager_set" {
		return nil, manager.ErrOff
	}
	return map[string]string{"by": "builtin"}, nil
}

type fakeSpeaker struct {
	mu     sync.Mutex
	status voice.Status
	voices []int
	said   string
	heard  []int16
	rate   int
}

func (s *fakeSpeaker) Status() voice.Status { s.mu.Lock(); defer s.mu.Unlock(); return s.status }

func (s *fakeSpeaker) Say(_ context.Context, text string, v int) (*voice.Speech, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.voices, s.said = append(s.voices, v), text
	return &voice.Speech{PCM: []int16{1, -2, 32767}, Rate: 1000, Spoken: text, Visemes: []voice.Viseme{{MS: 1, Shape: 10, Weight: 0.5}}}, nil
}

func (s *fakeSpeaker) Hear(_ context.Context, pcm []int16, rate int) (string, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.heard, s.rate = pcm, rate
	return "open the gate", nil
}

type rig struct {
	hub     *Hub
	backend *fakeBackend
	speaker *fakeSpeaker
	url     string
	stop    func()
}

func newRig(t *testing.T) *rig {
	t.Helper()
	b, s := &fakeBackend{}, &fakeSpeaker{status: voice.Status{TTS: true, STT: true, Engine: "fake"}}
	h := New(b, s)
	l, err := Listen(0)
	if err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithCancel(context.Background())
	done := make(chan error, 1)
	go func() { done <- h.Serve(ctx, l) }()
	r := &rig{hub: h, backend: b, speaker: s, url: URL(l)}
	r.stop = sync.OnceFunc(func() {
		cancel()
		select {
		case err := <-done:
			if err != nil {
				t.Errorf("serve: %v", err)
			}
		case <-time.After(15 * time.Second):
			t.Error("the hub does not end")
		}
	})
	t.Cleanup(r.stop)
	return r
}

func (r *rig) dial(token string, head http.Header) (*websocket.Conn, int, error) {
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	c, resp, err := websocket.Dial(ctx, r.url+"?token="+url.QueryEscape(token), &websocket.DialOptions{HTTPHeader: head})
	status := 0
	if resp != nil {
		status = resp.StatusCode
	}
	if c != nil {
		c.SetReadLimit(1 << 26)
	}
	return c, status, err
}

// player is the game's end of a connection.
type player struct {
	t *testing.T
	c *websocket.Conn
}

// play lets a game in and waits until the hub has heard its hello. Until then the token that it used still counts.
func (r *rig) play(t *testing.T) player {
	t.Helper()
	used := r.hub.Token()
	c, _, err := r.dial(used, nil)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = c.CloseNow() })
	p := player{t, c}
	p.send(greeting)
	for deadline := time.Now().Add(10 * time.Second); r.hub.Token() == used; time.Sleep(time.Millisecond) {
		if time.Now().After(deadline) {
			t.Fatal("the hub does not hear the hello")
		}
	}
	return p
}

const greeting = `{"type":"hello","v":1,"client":"test"}`

func (p player) send(frame string) {
	p.t.Helper()
	if err := p.c.Write(context.Background(), websocket.MessageText, []byte(frame)); err != nil {
		p.t.Fatal(err)
	}
}

func (p player) next() (websocket.MessageType, []byte) {
	p.t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	kind, b, err := p.c.Read(ctx)
	if err != nil {
		p.t.Fatal(err)
	}
	return kind, b
}

// until reads on to the next text frame of a type.
func (p player) until(kind string) map[string]any {
	p.t.Helper()
	for {
		k, b := p.next()
		if k != websocket.MessageText {
			continue
		}
		var m map[string]any
		if err := json.Unmarshal(b, &m); err != nil {
			p.t.Fatal(err)
		}
		if m["type"] == kind {
			return m
		}
	}
}

func TestOnlyTheGameGetsIn(t *testing.T) {
	r := newRig(t)
	for name, c := range map[string]struct {
		token string
		head  http.Header
		want  int
	}{
		"no token":    {"", nil, http.StatusUnauthorized},
		"wrong token": {r.hub.Token() + "x", nil, http.StatusUnauthorized},
		"a browser":   {r.hub.Token(), http.Header{"Origin": {"http://127.0.0.1"}}, http.StatusForbidden},
	} {
		if _, status, err := r.dial(c.token, c.head); err == nil || status != c.want {
			t.Errorf("%s: %d, %v", name, status, err)
		}
	}
	for addr, want := range map[string]int{"192.168.1.9:4000": http.StatusForbidden, "[::ffff:10.0.0.1]:1": http.StatusForbidden, "nonsense": http.StatusForbidden, "[::1]:1": http.StatusUnauthorized} {
		req := httptest.NewRequest("GET", "/ws?token=no", nil)
		req.RemoteAddr = addr
		w := httptest.NewRecorder()
		if r.hub.ServeHTTP(w, req); w.Code != want {
			t.Errorf("from %s: %d", addr, w.Code)
		}
	}

	first := r.play(t)
	if _, status, err := r.dial(r.hub.Token(), nil); err == nil || status != http.StatusConflict {
		t.Errorf("a second game: %d, %v", status, err)
	}
	first.leave(r)
	r.play(t)
}

// leave ends the connection and waits until the seat is free again.
func (p player) leave(r *rig) {
	p.t.Helper()
	_ = p.c.CloseNow()
	for deadline := time.Now().Add(10 * time.Second); !r.hub.seat.TryLock(); time.Sleep(10 * time.Millisecond) {
		if time.Now().After(deadline) {
			p.t.Fatal("the seat stays taken")
		}
	}
	r.hub.seat.Unlock()
}

// Whoever reads the token of a game that is there already, in its environment or in a file, gets nowhere with it.
func TestATokenOpensOneConnection(t *testing.T) {
	r := newRig(t)
	stolen := r.hub.Token()
	refused := func(when, token string) {
		t.Helper()
		if _, status, err := r.dial(token, nil); err == nil || status != http.StatusUnauthorized {
			t.Errorf("%s: %d, %v", when, status, err)
		}
	}
	with := func(token string) player {
		t.Helper()
		c, _, err := r.dial(token, nil)
		if err != nil {
			t.Fatal(err)
		}
		return player{t, c}
	}

	// A line that breaks before the game answered the hello: it may not know the next token, so the first one still counts.
	p := with(stolen)
	unheard, _ := p.until("hello")["token"].(string)
	p.send(`{"type":"term","window":"a","data":"early"}`)
	p.send(`{"type":"tts","req_id":"v","window":"a","text":"Early","purpose":"mail"}`)
	p.send("no frame") // The hub hangs up when it gets there.
	for ctx := t.Context(); ; {
		if _, _, err := p.c.Read(ctx); err != nil {
			break
		}
	}
	p.leave(r)
	if r.backend.typed != "" || r.speaker.said != "" {
		t.Error("somebody who did not say hello can act")
	}
	select {
	case <-r.hub.Met():
		t.Error("the token counts as used, but nobody said hello")
	default:
	}

	p = with(stolen)
	next, _ := p.until("hello")["token"].(string)
	if next == "" || next == stolen || next == unheard {
		t.Fatalf("the next token is %q after %q and %q", next, stolen, unheard)
	}
	p.send(greeting)
	select {
	case <-r.hub.Met():
	case <-time.After(10 * time.Second):
		t.Fatal("nobody hears that the token was used")
	}
	refused("the first token while the game is there", stolen)
	p.leave(r)
	refused("the first token after the game left", stolen)
	refused("a token that nobody got to use", unheard)

	p = with(next)
	if again := p.until("hello")["token"]; again == next || again == "" {
		t.Errorf("the token after that is %q", again)
	}
	p.leave(r)
	p = with(next) // It said nothing either.
	p.leave(r)
}

func TestConversation(t *testing.T) {
	r := newRig(t)
	p := r.play(t)
	h := p.until("hello")
	if h["v"] != 1.0 || !reflect.DeepEqual(h["tuios"], map[string]any{"connected": true, "version": "v9", "human": true}) ||
		!reflect.DeepEqual(h["voice"], map[string]any{"tts": true, "stt": true, "engine": "fake"}) || time.Since(time.UnixMilli(int64(h["now"].(float64)))) > time.Minute {
		t.Errorf("hello %v", h)
	}
	p.until("world")

	p.send(`{"type":"watch","windows":["a","b"]}`)
	p.send(`{"type":"term","window":"a","data":"ls\r"}`)
	p.send(`{"type":"say","req_id":"s1","window":"a","text":"hi"}`)
	if m := p.until("prompt_status"); m["req_id"] != "s1" {
		t.Errorf("status %v", m)
	}
	if m := p.until("result"); m["ok"] != true || m["data"].(map[string]any)["id"] != "q1" {
		t.Errorf("result %v", m)
	}
	// Godot writes 2 as 2.0.
	p.send(`{"type":"respond","req_id":7.0,"window":"a","action":"choose","value":2.0,"prompt_id":"p","request_id":"","risk_ack":["sudo"]}`)
	if m := p.until("result"); m["req_id"] != "7" || m["ok"] != true || m["data"] == nil {
		t.Errorf("result %v", m)
	}
	p.send(`{"type":"peek","window":"a"}`)
	p.until("prompt")
	p.send(`{"type":"read_answer","req_id":"r","window":"a"}`)
	if m := p.until("result"); m["ok"] != false || m["error"].(map[string]any)["code"] != "no_answer" {
		t.Errorf("result %v", m)
	}
	p.send(`{"type":"interrupt","req_id":"i","window":"a"}`)
	if m := p.until("result"); m["error"].(map[string]any)["code"] != "internal" {
		t.Errorf("result %v", m)
	}
	r.hub.Tell(world.NewNotice("info", "loading"))
	if m := p.until("notice"); m["text"] != "loading" {
		t.Errorf("notice %v", m)
	}

	r.backend.mu.Lock()
	defer r.backend.mu.Unlock()
	want := world.Response{Window: "a", Action: "choose", Value: "2", PromptID: "p", RiskAck: []string{"sudo"}}
	if !slices.Equal(r.backend.watched, []string{"a", "b"}) || r.backend.typed != "ls\r" || !reflect.DeepEqual(r.backend.answers, []world.Response{want}) {
		t.Errorf("the backend got %v, %q, %+v", r.backend.watched, r.backend.typed, r.backend.answers)
	}
}

func TestSpeech(t *testing.T) {
	r := newRig(t)
	p := r.play(t)
	p.send(`{"type":"tts","req_id":"v","window":"a","voice":-1,"text":"Ask Niamh","purpose":"mail"}`)
	var b []byte
	for kind := websocket.MessageText; kind != websocket.MessageBinary; {
		kind, b = p.next()
	}
	n := int(binary.LittleEndian.Uint32(b[4:]))
	var head struct {
		ReqID      string `json:"req_id"`
		Spoken     string
		Rate       int
		DurationMS int `json:"duration_ms"`
		Visemes    [][]any
	}
	if err := json.Unmarshal(b[8:8+n], &head); err != nil {
		t.Fatal(err)
	}
	if string(b[:4]) != "QLA1" || head.ReqID != "v" || head.Rate != 1000 || head.DurationMS != 3 || !reflect.DeepEqual(head.Visemes, [][]any{{1.0, 10.0, 0.5}}) {
		t.Errorf("head %+v", head)
	}
	r.speaker.mu.Lock()
	if want := manager.Voiced("Ask Niamh."); head.Spoken != "Ask Niamh." || r.speaker.said != want || want == head.Spoken {
		t.Errorf("shown %q, said %q", head.Spoken, r.speaker.said)
	}
	r.speaker.mu.Unlock()
	if pcm := b[8+n:]; !slices.Equal(pcm, []byte{1, 0, 0xfe, 0xff, 0xff, 0x7f}) {
		t.Errorf("samples %v", pcm)
	}
	p.until("result")
	p.send(`{"type":"tts","req_id":"v2","window":"a","voice":-2,"text":"Attention","purpose":"announce"}`)
	p.until("result")
	r.speaker.mu.Lock()
	if !slices.Equal(r.speaker.voices, []int{42, voice.Announcer}) {
		t.Errorf("voices %v", r.speaker.voices)
	}
	r.speaker.mu.Unlock()

	p.send(`{"type":"voice_begin","req_id":"m","window":"a","rate":16000}`)
	for _, frame := range [][]byte{[]byte("QLM1\x01\x00\x02\x00"), []byte("junk"), []byte("QLM1\xff\xff")} {
		if err := p.c.Write(context.Background(), websocket.MessageBinary, frame); err != nil {
			t.Fatal(err)
		}
	}
	p.send(`{"type":"voice_end","req_id":"m","action":"transcribe"}`)
	if m := p.until("transcript"); m["text"] != "open the gate" || m["error"] != "" {
		t.Errorf("transcript %v", m)
	}
	r.speaker.mu.Lock()
	if !slices.Equal(r.speaker.heard, []int16{1, 2, -1}) || r.speaker.rate != 16000 {
		t.Errorf("heard %v at %d", r.speaker.heard, r.speaker.rate)
	}
	r.speaker.mu.Unlock()
	p.send(`{"type":"voice_end","req_id":"m","action":"transcribe"}`)
	if m := p.until("result"); m["ok"] == true {
		m = p.until("result")
		if m["ok"] != false {
			t.Errorf("a recording ends once: %v", m)
		}
	}

	// Voices that load later are told about.
	r.speaker.mu.Lock()
	r.speaker.status.STT = false
	r.speaker.mu.Unlock()
	if m := p.until("notice"); m["voice"].(map[string]any)["stt"] != false {
		t.Errorf("notice %v", m)
	}
}

func TestTheManagerGetsWhatIsForThem(t *testing.T) {
	r := newRig(t)
	p := r.play(t)
	say := `{"type":"say","req_id":"s","window":"manager","text":"warmer","here":{"session":"work","window":"a"}}`
	look := `{"type":"look_set","req_id":"l","session":"work","patch":{"light":0.4}}`
	for _, frame := range []string{say, look} {
		p.send(frame)
		if m := p.until("result"); m["ok"] != true || m["data"].(map[string]any)["by"] != "builtin" {
			t.Errorf("result %v", m)
		}
	}
	p.send(`{"type":"manager_set","req_id":"m","mode":"agent"}`)
	if m := p.until("result"); m["error"].(map[string]any)["code"] != "manager_off" {
		t.Errorf("result %v", m)
	}

	// One key press and one sentence, for the manager and for an agent. The game hears the words before the result.
	for _, who := range []string{"manager", "a"} {
		p.send(`{"type":"voice_begin","req_id":"v","window":"` + who + `","rate":16000,"here":{"session":"work","window":"a"}}`)
		if err := p.c.Write(context.Background(), websocket.MessageBinary, []byte("QLM1\x01\x00")); err != nil {
			t.Fatal(err)
		}
		p.send(`{"type":"voice_end","req_id":"v","action":"say"}`)
		if m := p.until("transcript"); m["text"] != "open the gate" || m["req_id"] != "v" {
			t.Errorf("transcript %v", m)
		}
		if m := p.until("result"); m["ok"] != true || m["req_id"] != "v" {
			t.Errorf("result %v", m)
		}
	}
	r.backend.mu.Lock()
	defer r.backend.mu.Unlock()
	want := []string{"say " + say, "look_set " + look, `manager_set {"type":"manager_set","req_id":"m","mode":"agent"}`,
		`say {"here":{"session":"work","window":"a"},"req_id":"v","text":"open the gate","type":"say","window":"manager"}`}
	if !slices.Equal(r.backend.orders, want) {
		t.Errorf("the manager got\n%s", strings.Join(r.backend.orders, "\n"))
	}
}

// A game that does not read must not hold the daemon side up, and is dropped when it loses frames that count.
func TestSlowGame(t *testing.T) {
	r := newRig(t)
	p := r.play(t)
	big := strings.Repeat("x", 64<<10)
	start := time.Now()
	for i := range 4 * maxQueued {
		r.backend.emit(world.Mail{Type: "mail", ID: int64(i), Text: big})
	}
	if took := time.Since(start); took > 5*time.Second {
		t.Errorf("the daemon side waited %s", took)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()
	for {
		if _, _, err := p.c.Read(ctx); err != nil {
			if ctx.Err() != nil {
				t.Fatal("the slow game is still connected")
			}
			break
		}
	}
}

func TestTooManyCalls(t *testing.T) {
	r := newRig(t)
	r.backend.block = make(chan struct{})
	p := r.play(t)
	for range maxCalls + 1 {
		p.send(`{"type":"say","req_id":"s","window":"a","text":"hi"}`)
	}
	if m := p.until("result"); m["error"].(map[string]any)["code"] != "busy" {
		t.Errorf("result %v", m)
	}
	close(r.backend.block)
	for range maxCalls {
		if m := p.until("result"); m["ok"] != true {
			t.Errorf("result %v", m)
		}
	}
}

func TestTheGameHearsWhyItEnds(t *testing.T) {
	r := newRig(t)
	p := r.play(t)
	p.until("world")
	go r.stop()
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	_, _, err := p.c.Read(ctx)
	if websocket.CloseStatus(err) != websocket.StatusGoingAway {
		t.Errorf("got %v", err)
	}
	r.stop()
	r.backend.mu.Lock()
	defer r.backend.mu.Unlock()
	if r.backend.left != 1 {
		t.Errorf("left %d times", r.backend.left)
	}
}

func TestQueueCoalesces(t *testing.T) {
	q := newQueue()
	screen := func(w string, rev int64) world.Screen { return world.Screen{Window: w, Rev: rev} }
	q.put(screen("a", 1))
	q.put(world.AgentChange{Window: "a"})
	q.put(world.Mail{ID: 1})
	q.put(manager.Status{Name: "old"})
	q.put(manager.LookChange{Session: "x"})
	q.put(screen("b", 1))
	q.put(screen("a", 2))
	q.put(world.World{Rev: 2})
	q.put(world.AgentChange{Window: "b"})
	q.put(manager.Status{Name: "new"})
	q.put(manager.LookChange{Session: "y"})
	q.put(world.Mail{ID: 1})
	var got []string
	for {
		f, ok := q.take()
		if !ok {
			break
		}
		got = append(got, f.key)
	}
	// The world replaces the change before it. Mail is never dropped.
	if want := []string{"", "look x", "screen b", "screen a", "world", "agent b", "manager", "look y", ""}; !slices.Equal(got, want) {
		t.Errorf("got %q", got)
	}
	for range 5 * maxQueued {
		q.put(screen("a", 3))
	}
	if len(q.frames) != 1 || q.isFull {
		t.Errorf("%d frames wait, full %t", len(q.frames), q.isFull)
	}
}
