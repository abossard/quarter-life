// Package voice turns text into speech and speech into text, offline.
//
// Speech comes from a Piper model with 904 speakers, so every agent has a voice of its own, and it carries the
// mouth shapes that fit it. Recordings are written down by a multilingual NVIDIA Parakeet model. Both run on the
// CPU through sherpa-onnx. A build without cgo, or with the tag novoice, falls back to the voice of the system.
package voice

import (
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"sync"
	"time"
)

var (
	// ErrOff is returned when an engine for the job is not available.
	ErrOff = errors.New("voice is off")
	// ErrDownloading is an ErrOff that will pass: the model is on its way.
	ErrDownloading = fmt.Errorf("%w: the model is still being downloaded", ErrOff)
	// ErrNoSpeech is returned by Hear for a recording in which nobody speaks.
	ErrNoSpeech = errors.New("no speech in the recording")
	// ErrNothingToSay is returned by Say for text without a letter or a digit.
	ErrNothingToSay = errors.New("nothing to say")
)

// Options says how to open an Engine.
type Options struct {
	// Dir holds the models. Empty means the user cache folder.
	Dir string
	// Download lets Open fetch missing models. Each one is checked against a pinned SHA-256.
	Download bool
	// NoTTS and NoSTT leave that half out.
	NoTTS, NoSTT bool
	// Light picks the smaller speech recognition model. It needs a fifth of the disk, a third of the memory and half
	// of the time, but it only knows English and makes up to twice as many mistakes.
	Light bool
	// Threads is the number of CPU threads for one job. 0 picks half of the cores, at most 4.
	Threads int
	// Progress reports a download or a load, from 0 to 1. It may be nil. It is called from another goroutine.
	Progress func(what string, fraction float64)
}

// Status says what works.
type Status struct {
	TTS, STT bool
	Engine   string
	// Loading is true while a model is loaded or downloaded, so TTS and STT may still change.
	Loading bool
	// Problem says in one line why a half is off. It is empty if all is well.
	Problem string
}

// Viseme is a mouth shape that starts at MS and holds until the next one.
// Shape indexes sil PP FF TH DD kk CH SS nn RR aa E I O U.
type Viseme struct {
	MS     int
	Shape  int
	Weight float64
}

// Speech is one spoken line. It may be shared with other callers, so do not change its slices.
type Speech struct {
	PCM     []int16
	Rate    int
	Spoken  string
	Visemes []Viseme
}

// Duration is the length of the audio.
func (s *Speech) Duration() time.Duration {
	if s.Rate == 0 {
		return 0
	}
	return time.Duration(len(s.PCM)) * time.Second / time.Duration(s.Rate)
}

// Announcer is the voice of the keep's public address system.
const Announcer = -2

// synth makes sound from respelled text. speaker is a number of the Piper model.
type synth interface {
	speak(text string, speaker int, speed float32) (samples []float32, rate int, err error)
	close()
}

// scribe finds speech in 16 kHz audio and writes it down.
type scribe interface {
	speech(samples []float32) []span
	write(samples []float32) string
	close()
}

// span is a stretch of samples.
type span struct{ start, end int }

// Engine speaks and listens. It is safe for concurrent use.
type Engine struct {
	opt    Options
	ctx    context.Context // ends with Close
	cancel context.CancelFunc
	ready  chan struct{}

	tts, stt half
	// use guards the models: a job holds it for reading, a swap and Close for writing.
	use   sync.RWMutex
	voice synth
	ears  scribe

	speaking, hearing chan struct{} // slots
	lines             *lineCache
}

// half is the state of one direction.
type half struct {
	mu      sync.Mutex
	state   state
	err     error
	name    string
	changed chan struct{} // closed and replaced at every change
}

type state int

const (
	stateLoading     state = iota // for a second or two: worth waiting for
	stateDownloading              // for minutes: not worth waiting for
	stateReady
	stateOff
)

func (h *half) set(s state, name string, err error) {
	h.mu.Lock()
	defer h.mu.Unlock()
	h.state, h.err, h.name = s, err, name
	close(h.changed)
	h.changed = make(chan struct{})
}

func (h *half) get() (state, string, error, <-chan struct{}) {
	h.mu.Lock()
	defer h.mu.Unlock()
	return h.state, h.name, h.err, h.changed
}

// wait returns when the half can be used, or why it cannot.
func (h *half) wait(ctx context.Context, e *Engine) error {
	for {
		s, _, err, changed := h.get()
		switch s {
		case stateReady:
			return nil
		case stateDownloading:
			return ErrDownloading
		case stateOff:
			if err == nil { // it was not wanted
				err = ErrOff
			}
			return err
		}
		select {
		case <-changed:
		case <-ctx.Done():
			return ctx.Err()
		case <-e.ctx.Done():
			return ErrOff
		}
	}
}

// maxSpeaking bounds the lines that are made at the same time. More would only make each one late.
const maxSpeaking = 2

// Open returns at once; models load (and download) in the background. Ready reports when.
// The engine lives until Close or until ctx ends, whichever is first; Close must be called in any case.
func Open(ctx context.Context, o Options) (*Engine, error) {
	if o.Dir == "" {
		cache, err := os.UserCacheDir()
		if err != nil {
			return nil, fmt.Errorf("voice: no cache folder: %w", err)
		}
		o.Dir = filepath.Join(cache, "quarterlife", "voice")
	}
	if o.Threads <= 0 {
		o.Threads = max(1, min(4, runtime.NumCPU()/2))
	}
	e := newEngine(ctx, o)
	go func() {
		defer close(e.ready)
		// The voice first: it is small, and the castle talks before anyone talks to it.
		e.loadVoice()
		e.loadEars()
	}()
	return e, nil
}

func newEngine(ctx context.Context, o Options) *Engine {
	e := &Engine{
		opt: o, ready: make(chan struct{}), speaking: make(chan struct{}, maxSpeaking), hearing: make(chan struct{}, 1),
		lines: newLineCache(cacheBytes),
	}
	e.ctx, e.cancel = context.WithCancel(ctx)
	e.tts.changed, e.stt.changed = make(chan struct{}), make(chan struct{})
	return e
}

// Ready is closed when nothing loads any more. Status then says what works.
func (e *Engine) Ready() <-chan struct{} { return e.ready }

// Status says what works now. It changes while models load.
func (e *Engine) Status() Status {
	ts, tname, terr, _ := e.tts.get()
	ss, sname, serr, _ := e.stt.get()
	st := Status{
		TTS: ts == stateReady, STT: ss == stateReady,
		Loading: ts == stateLoading || ts == stateDownloading || ss == stateLoading || ss == stateDownloading,
	}
	var names, problems []string
	if st.TTS {
		names = append(names, tname)
	}
	if st.STT {
		names = append(names, sname)
	}
	st.Engine = strings.Join(names, " + ")
	if st.Engine == "" {
		st.Engine = "none"
	}
	for _, err := range []error{terr, serr} {
		if err != nil {
			problems = append(problems, err.Error())
		}
	}
	st.Problem = strings.Join(problems, "; ")
	return st
}

// Close stops all work and frees the models. It waits for a sentence that is being spoken right now.
func (e *Engine) Close() error {
	e.cancel()
	<-e.ready
	e.use.Lock()
	defer e.use.Unlock()
	if e.voice != nil {
		e.voice.close()
		e.voice = nil
	}
	if e.ears != nil {
		e.ears.close()
		e.ears = nil
	}
	e.tts.set(stateOff, "", ErrOff)
	e.stt.set(stateOff, "", ErrOff)
	e.lines.clear()
	return nil
}

func (e *Engine) setVoice(s synth) {
	e.use.Lock()
	old := e.voice
	e.voice = s
	e.use.Unlock()
	e.lines.clear()
	if old != nil {
		old.close()
	}
}

func (e *Engine) loadVoice() {
	if e.opt.NoTTS {
		e.tts.set(stateOff, "", nil)
		return
	}
	stopgap, sysName, _ := findSystemVoice()
	var err error
	if neural {
		var dir string
		dir, err = e.fetch(voiceModel, &e.tts, func() {
			if stopgap != nil { // better than silence while the model comes down
				e.setVoice(stopgap)
				e.tts.set(stateReady, sysName, nil)
			}
		})
		if err == nil {
			var s synth
			if s, err = newPiper(dir, e.opt.Threads); err == nil {
				e.setVoice(s)
				e.tts.set(stateReady, "piper libritts_r", nil)
				return
			}
		}
		if e.ctx.Err() != nil {
			e.tts.set(stateOff, "", ErrOff)
			return
		}
	}
	if stopgap != nil {
		e.setVoice(stopgap)
		e.tts.set(stateReady, sysName, err)
		return
	}
	if err == nil {
		err = errors.New("this build has no speech engine and the system has no voice")
	}
	e.tts.set(stateOff, "", fmt.Errorf("%w: %w", ErrOff, err))
}

func (e *Engine) loadEars() {
	if e.opt.NoSTT {
		e.stt.set(stateOff, "", nil)
		return
	}
	if !neural {
		e.stt.set(stateOff, "", fmt.Errorf("%w: this build cannot listen", ErrOff))
		return
	}
	m, name := earsModel, "parakeet ultra"
	if e.opt.Light {
		m, name = lightEarsModel, "parakeet 110m"
	}
	var r scribe
	var dir string
	vadDir, err := e.fetch(vadModel, &e.stt, func() {})
	if err == nil {
		dir, err = e.fetch(m, &e.stt, func() {})
	}
	if err == nil {
		r, err = newRecognizer(dir, vadDir, max(e.opt.Threads, min(4, runtime.NumCPU())))
	}
	if err != nil {
		e.stt.set(stateOff, "", fmt.Errorf("%w: %w", ErrOff, err))
		return
	}
	e.use.Lock()
	e.ears = r
	e.use.Unlock()
	e.stt.set(stateReady, name, nil)
}

// fetch makes sure that a model is on disk. downloading is called once if that takes a download.
func (e *Engine) fetch(m model, h *half, downloading func()) (string, error) {
	if err := e.ctx.Err(); err != nil {
		return "", err
	}
	f := fetcher{}
	dir, err := f.ensure(e.ctx, e.opt.Dir, m, false)
	if err != nil && e.opt.Download {
		h.set(stateDownloading, "", nil)
		downloading()
		last := time.Time{}
		f.report = func(fraction float64) {
			if e.opt.Progress != nil && (fraction >= 1 || time.Since(last) > 100*time.Millisecond) {
				last = time.Now()
				e.opt.Progress(m.label, fraction)
			}
		}
		dir, err = f.ensure(e.ctx, e.opt.Dir, m, true)
		if s, _, _, _ := h.get(); err == nil && s == stateDownloading {
			h.set(stateLoading, "", nil)
		}
	}
	return dir, err
}
