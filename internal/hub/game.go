package hub

import (
	"context"
	"encoding/json"
	"math"
	"strconv"
	"sync"
	"time"

	"github.com/coder/websocket"

	"quarterlife/internal/manager"
	"quarterlife/internal/voice"
	"quarterlife/internal/world"
)

const (
	readLimit   = 1 << 20
	maxCalls    = 16 // Requests to the daemon that run at once.
	speakers    = 2
	speechQueue = 32
	hearing     = 30 * time.Second
	speaking    = 30 * time.Second
	maxTalk     = 60 // seconds
	minRate     = 8000
	maxRate     = 48000
	// checkVoice is how often to look whether the voices have loaded.
	checkVoice = 500 * time.Millisecond
	// lastWrite is how long the frame that is on its way may take once the bridge closes.
	lastWrite = time.Second
)

// The voices that are not a speaker number.
const (
	voiceOwn       = -1
	voiceAnnouncer = -2
)

// spokenLimit is the longest text that is read out, in characters, by purpose.
var spokenLimit = map[string]int{"mail": 260, "reply": 420, "status": 120, "announce": 180}

const (
	defaultSpoken = 260
	managerSpoken = 320 // The manager keeps it short on their own, so nothing of it is cut.
)

// loose is a string that the game may also send as a number. Godot turns every number of a JSON text into a float.
type loose string

func (l *loose) UnmarshalJSON(b []byte) error {
	var v any
	if err := json.Unmarshal(b, &v); err != nil {
		return err
	}
	switch v := v.(type) {
	case string:
		*l = loose(v)
	case float64:
		*l = loose(strconv.FormatFloat(v, 'f', -1, 64))
	}
	return nil
}

// request is any text frame from the game.
type request struct {
	Type      string   `json:"type"`
	ReqID     loose    `json:"req_id"`
	Window    string   `json:"window"`
	Windows   []string `json:"windows"`
	Text      string   `json:"text"`
	Action    string   `json:"action"`
	Value     loose    `json:"value"`
	PromptID  string   `json:"prompt_id"`
	RequestID string   `json:"request_id"`
	RiskAck   []string `json:"risk_ack"`
	Voice     float64  `json:"voice"`
	Purpose   string   `json:"purpose"`
	Rate      float64  `json:"rate"`
	Data      string   `json:"data"`
	// Here is where the person is and at whom they look. Only the manager wants to know.
	Here json.RawMessage `json:"here"`

	frame json.RawMessage // all of it, for the manager
}

type hello struct {
	Type   string      `json:"type"`
	V      int         `json:"v"`
	Bridge string      `json:"bridge"`
	Tuios  world.Tuios `json:"tuios"`
	Voice  world.Voice `json:"voice"`
	Demo   bool        `json:"demo"`
	Now    int64       `json:"now"`
	Token  string      `json:"token"` // for the next connection
}

func (hello) MessageType() string { return "hello" }

type transcript struct {
	Type  string `json:"type"`
	ReqID string `json:"req_id"`
	Text  string `json:"text"`
	Error string `json:"error"`
}

func (transcript) MessageType() string { return "transcript" }

// recording is what the person says while they hold the talk key.
type recording struct {
	request
	rate int
	pcm  []int16
}

// game is one connection.
type game struct {
	hub   *Hub
	conn  *websocket.Conn
	queue *queue
	calls chan struct{} // a semaphore
	say   chan request
	wg    sync.WaitGroup
	leave context.CancelCauseFunc // sends the game of a page away; nil for the others

	mic *recording // only the reader uses it
}

func newGame(h *Hub, conn *websocket.Conn) *game {
	conn.SetReadLimit(readLimit)
	return &game{hub: h, conn: conn, queue: newQueue(), calls: make(chan struct{}, maxCalls), say: make(chan request, speechQueue)}
}

func (g *game) run(ctx context.Context, next string) {
	ctx, cancel := context.WithCancel(ctx)
	spoken := g.hub.speaker.Status()
	g.hub.backend.Join(func(t world.Tuios, first []world.Message) {
		g.queue.put(hello{Type: "hello", V: Protocol, Bridge: Version, Tuios: t, Voice: voiceOf(spoken), Demo: g.hub.Demo, Now: time.Now().UnixMilli(), Token: next})
		for _, m := range first {
			g.queue.put(m)
		}
	}, g.queue.put)
	g.wg.Go(func() {
		defer func() { _ = g.conn.CloseNow() }() // This ends the reader too.
		g.write(ctx)
	})
	g.wg.Go(func() { g.followVoice(ctx, spoken) })
	for range speakers {
		g.wg.Go(func() { g.speak(ctx) })
	}
	g.read(ctx)
	cancel()
	g.hub.backend.Leave()
	g.wg.Wait()
}

// goodbye is how long the end of the bridge waits for the game to say it too.
const goodbye = time.Second

// write sends the queue. It has no deadline: a game that builds its level does not read for a while.
func (g *game) write(ctx context.Context) {
	for {
		select {
		case <-ctx.Done():
			_ = g.conn.Close(farewell(ctx))
			return
		case <-g.queue.full:
			_ = g.conn.Close(websocket.StatusPolicyViolation, "the game does not keep up")
			return
		case <-g.queue.ready:
		}
		for ctx.Err() == nil {
			f, ok := g.queue.take()
			if !ok {
				break
			}
			if g.send(ctx, f) != nil {
				return
			}
		}
	}
}

func (g *game) send(ctx context.Context, f frame) error {
	// Cutting a write off breaks the connection, and then the game never hears why it ended. So a write
	// ends early only when the queue overflows behind it, or when it still hangs a while after the bridge closes.
	closing := ctx.Done()
	ctx, cancel := context.WithCancel(context.WithoutCancel(ctx))
	defer cancel()
	done := make(chan struct{})
	defer close(done)
	go func() {
		select {
		case <-g.queue.full:
		case <-done:
			return
		case <-closing:
			select {
			case <-time.After(lastWrite):
			case <-done:
				return
			}
		}
		cancel()
	}()
	if f.audio != nil {
		return g.conn.Write(ctx, websocket.MessageBinary, f.audio)
	}
	b, err := json.Marshal(f.msg)
	if err != nil {
		return err
	}
	return g.conn.Write(ctx, websocket.MessageText, b)
}

func (g *game) read(ctx context.Context) {
	// A read that is cancelled closes the connection, and the game would not get the reason from write. So the reader
	// stays a moment longer, but not for a game that hangs: what closes after this must not wait for it.
	reading, leave := context.WithCancel(context.WithoutCancel(ctx))
	defer leave()
	defer context.AfterFunc(ctx, func() { time.AfterFunc(goodbye, leave) })()
	greeted := false
	for {
		kind, b, err := g.conn.Read(reading)
		if err != nil {
			return
		}
		if ctx.Err() != nil {
			continue // They were sent away, or the bridge ends. What they still ask for does not happen.
		}
		if kind == websocket.MessageBinary {
			if greeted {
				g.hear(b)
			}
			continue
		}
		var r request
		if err := json.Unmarshal(b, &r); err != nil {
			_ = g.conn.Close(websocket.StatusInvalidFramePayloadData, "not a frame of this protocol")
			return
		}
		r.frame = b
		if r.Type == "hello" {
			g.hub.spend()
			greeted = true
		} else if greeted { // Whoever acts uses up their token. Else nobody would notice that two have the same one.
			g.handle(ctx, r)
		}
	}
}

func (g *game) handle(ctx context.Context, r request) {
	b := g.hub.backend
	switch r.Type {
	case "watch":
		b.Watch(r.Windows)
	case "peek":
		b.Peek(r.Window)
	case "term":
		if err := b.Term(r.Window, r.Data); err != nil {
			g.queue.put(world.NewNotice("warn", world.AsFault(err).Message))
		}
	case "say":
		g.call(ctx, r, g.said(r))
	case "look_set", "look_undo", "name_set", "manager_set":
		g.call(ctx, r, func(ctx context.Context) (any, error) { return b.Order(ctx, r.Type, r.frame) })
	case "respond":
		g.call(ctx, r, func(ctx context.Context) (any, error) {
			return b.Respond(ctx, world.Response{Window: r.Window, Action: r.Action, Value: string(r.Value),
				PromptID: r.PromptID, RequestID: r.RequestID, RiskAck: r.RiskAck})
		})
	case "read_answer":
		g.call(ctx, r, func(ctx context.Context) (any, error) {
			return nil, b.ReadAnswer(ctx, string(r.ReqID), r.Window)
		})
	case "interrupt":
		g.call(ctx, r, func(ctx context.Context) (any, error) { return nil, b.Interrupt(ctx, r.Window) })
	case "tts":
		g.queueSpeech(r)
	case "voice_begin":
		g.beginVoice(r)
	case "voice_end":
		g.endVoice(ctx, r)
	}
}

// said gives what the person said to whom it was for.
func (g *game) said(r request) func(context.Context) (any, error) {
	return func(ctx context.Context) (any, error) {
		if r.Window == manager.Window {
			return g.hub.backend.Order(ctx, "say", r.frame)
		}
		// What was said is followed for longer than the call, so it gets the context of the connection.
		return g.hub.backend.Say(ctx, string(r.ReqID), r.Window, r.Text)
	}
}

func (g *game) call(ctx context.Context, r request, f func(context.Context) (any, error)) {
	select {
	case g.calls <- struct{}{}:
	default:
		g.fail(r, "busy", "Too many things at once. Try again in a moment.")
		return
	}
	g.wg.Go(func() {
		defer func() { <-g.calls }()
		data, err := f(ctx)
		if err != nil {
			fault := world.AsFault(err)
			g.fail(r, fault.Code, fault.Message)
			return
		}
		g.succeed(r, data)
	})
}

func (g *game) succeed(r request, data any) {
	if r.ReqID == "" {
		return
	}
	if m, ok := data.(map[string]any); data == nil || ok && m == nil {
		data = map[string]any{}
	}
	g.queue.put(world.Result{Type: "result", ReqID: string(r.ReqID), OK: true, Data: data})
}

func (g *game) fail(r request, code, message string) {
	if r.ReqID == "" {
		g.queue.put(world.NewNotice("warn", message))
		return
	}
	g.queue.put(world.Result{Type: "result", ReqID: string(r.ReqID), Error: &world.Fault{Code: code, Message: message}, Data: map[string]any{}})
}

const noVoice = "Speech is off."

func (g *game) queueSpeech(r request) {
	if !g.hub.speaker.Status().TTS {
		g.fail(r, "no_voice", noVoice)
		return
	}
	select {
	case g.say <- r:
	default:
		g.fail(r, "busy", "Too many voices at once.")
	}
}

func (g *game) speak(ctx context.Context) {
	for {
		select {
		case <-ctx.Done():
			return
		case r := <-g.say:
			g.speakOne(ctx, r)
		}
	}
}

func (g *game) speakOne(ctx context.Context, r request) {
	limit, ok := spokenLimit[r.Purpose]
	if !ok {
		limit = defaultSpoken
	}
	if r.Window == manager.Window {
		limit = managerSpoken
	}
	text := voice.Speakable(r.Text, limit)
	if text == "" {
		g.fail(r, "empty", "There is nothing in it to read out.")
		return
	}
	ctx, cancel := context.WithTimeout(ctx, speaking)
	defer cancel()
	// The names in it are spelled as they sound, but what the game shows is spelled as people write it.
	sp, err := g.hub.speaker.Say(ctx, manager.Voiced(text), g.voiceFor(r))
	switch {
	case err == nil:
	case ctx.Err() != nil:
		g.fail(r, "timeout", "The voice took too long.")
		return
	case g.hub.speaker.Status().TTS:
		g.fail(r, "cannot_say", "That could not be read out.")
		return
	default:
		g.fail(r, "no_voice", noVoice)
		return
	}
	b, err := encodeSpeech(r, text, sp)
	if err != nil {
		g.fail(r, "internal", err.Error())
		return
	}
	g.queue.putAudio(b)
	g.succeed(r, map[string]any{"spoken": text})
}

func (g *game) voiceFor(r request) int {
	switch v := int(math.Round(r.Voice)); v {
	case voiceAnnouncer:
		return voice.Announcer
	case voiceOwn:
		if own, ok := g.hub.backend.Voice(r.Window); ok {
			return own
		}
		return voice.PickVoice("f", 0)
	default:
		return max(v, 0)
	}
}

func (g *game) beginVoice(r request) {
	rate := int(math.Round(r.Rate))
	if rate < minRate || rate > maxRate {
		g.fail(r, "invalid_rate", "The microphone's rate has to be from 8000 to 48000.")
		return
	}
	g.mic = &recording{request: r, rate: rate}
}

func (g *game) hear(b []byte) {
	pcm, ok := decodeMic(b)
	if !ok || g.mic == nil {
		return
	}
	if room := maxTalk*g.mic.rate - len(g.mic.pcm); len(pcm) > room {
		pcm = pcm[:max(room, 0)]
	}
	g.mic.pcm = append(g.mic.pcm, pcm...)
}

func (g *game) endVoice(ctx context.Context, r request) {
	mic := g.mic
	if mic == nil || mic.ReqID != r.ReqID {
		g.fail(r, "not_recording", "There is no such recording.")
		return
	}
	g.mic = nil
	if r.Action == "cancel" {
		g.succeed(r, nil)
		return
	}
	g.wg.Go(func() {
		text, why := g.transcribe(ctx, mic)
		g.queue.put(transcript{Type: "transcript", ReqID: string(r.ReqID), Text: text, Error: why})
		switch {
		case why != "":
			g.fail(r, "no_transcript", why)
		case r.Action == "say":
			g.call(ctx, r, g.said(mic.saying(r, text)))
		default:
			g.succeed(r, nil)
		}
	})
}

// transcribe writes down what was said, or says why not.
func (g *game) transcribe(ctx context.Context, mic *recording) (text, why string) {
	ctx, cancel := context.WithTimeout(ctx, hearing)
	defer cancel()
	text, err := g.hub.speaker.Hear(ctx, mic.pcm, mic.rate)
	switch {
	case err != nil && ctx.Err() != nil:
		return "", "It took too long to understand you."
	case err != nil && !g.hub.speaker.Status().STT:
		return "", "Speech recognition is off. Type instead."
	case err != nil || text == "":
		return "", "I did not catch that."
	}
	return text, ""
}

// saying makes the say request that the game would have sent with the words of the recording.
func (rec *recording) saying(end request, text string) request {
	r := request{Type: "say", ReqID: end.ReqID, Window: rec.Window, Text: text, Here: rec.Here}
	if len(end.Here) > 0 {
		r.Here = end.Here // Where they are by now.
	}
	frame := map[string]any{"type": r.Type, "req_id": string(r.ReqID), "window": r.Window, "text": text}
	if len(r.Here) > 0 {
		frame["here"] = r.Here
	}
	r.frame, _ = json.Marshal(frame) // It holds only strings and what was JSON before.
	return r
}

// followVoice tells the game when the voices are ready. They load, and may download, after the game started.
func (g *game) followVoice(ctx context.Context, last voice.Status) {
	tick := time.NewTicker(checkVoice)
	defer tick.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case <-tick.C:
		}
		now := g.hub.speaker.Status()
		if now == last {
			continue
		}
		n := world.NewNotice("info", voiceNews(last, now))
		v := voiceOf(now)
		n.Voice = &v
		g.queue.put(n)
		last = now
	}
}

func voiceNews(was, now voice.Status) string {
	switch {
	case now.TTS && !was.TTS:
		return "The voices are ready."
	case now.STT && !was.STT:
		return "The microphone is ready."
	}
	return "The voices changed."
}
