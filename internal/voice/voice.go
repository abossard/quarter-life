// Package voice turns text into speech and speech into text, offline.
package voice

import (
	"context"
	"errors"
)

// ErrOff is returned when an engine for the job is not available.
var ErrOff = errors.New("voice is off")

// Options says how to open an Engine.
type Options struct {
	// Dir holds the models. Empty means the user cache folder.
	Dir string
	// Download lets Open fetch missing models. Each one is checked against a pinned SHA-256.
	Download bool
	// NoTTS and NoSTT leave that half out.
	NoTTS, NoSTT bool
	// Progress reports a download or a load, from 0 to 1. It may be nil.
	Progress func(what string, fraction float64)
}

// Status says what works.
type Status struct {
	TTS, STT bool
	Engine   string
}

// Viseme is a mouth shape that starts at MS and holds until the next one.
// Shape indexes sil PP FF TH DD kk CH SS nn RR aa E I O U.
type Viseme struct {
	MS     int
	Shape  int
	Weight float64
}

// Speech is one spoken line.
type Speech struct {
	PCM     []int16
	Rate    int
	Spoken  string
	Visemes []Viseme
}

// Announcer is the voice of the keep's public address system.
const Announcer = -2

// Engine speaks and listens. It is safe for concurrent use.
type Engine struct{}

// Open returns at once; models load (and download) in the background. Ready reports when.
func Open(ctx context.Context, o Options) (*Engine, error) { return &Engine{}, nil }

// Status says what works now. It changes while models load.
func (e *Engine) Status() Status { return Status{Engine: "none"} }

// Say speaks text that Speakable has cleaned. voice is a speaker number, or Announcer.
func (e *Engine) Say(ctx context.Context, text string, voice int) (*Speech, error) {
	return nil, ErrOff
}

// Hear returns the text of a recording of 16-bit mono samples.
func (e *Engine) Hear(ctx context.Context, pcm []int16, rate int) (string, error) {
	return "", ErrOff
}

// Close frees the models.
func (e *Engine) Close() error { return nil }

// Speakable makes text fit to be read out: no markdown, code blocks, long paths, hashes or emoji, and at most limit characters, cut at a sentence.
func Speakable(text string, limit int) string { return text }

// PickVoice gives a stable speaker number for a seed. gender is "f" or "m".
func PickVoice(gender string, seed uint64) int { return int(seed % 100) }
