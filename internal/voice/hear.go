package voice

import (
	"context"
	"fmt"
	"math"
	"strings"
)

const (
	hearRate   = 16000
	vadWindow  = 512
	maxPhrase  = 18.0   // seconds: the recognizer gets worse on longer pieces
	maxListen  = 5 * 60 // seconds
	shortest   = 0.25   // seconds: less is a key that was only tapped
	padding    = hearRate * 3 / 10
	micSilence = 0.0015 // full scale: a muted microphone gives less
)

// Hear returns the text of a recording of 16-bit mono samples. It returns ErrNoSpeech if nobody speaks in it.
func (e *Engine) Hear(ctx context.Context, pcm []int16, rate int) (string, error) {
	return e.HearWith(ctx, pcm, rate, nil)
}

// HearWith is Hear for a place where certain names and terms are likely: the people who are present, the rooms, the
// words of the project. A name that was heard as another one that sounds nearly the same is written the way it is in
// hints. A hint that starts with a capital counts as a name. The order does not matter, but only the first 200 count,
// and with few of them, those who can really be meant, a wrong name is less likely.
func (e *Engine) HearWith(ctx context.Context, pcm []int16, rate int, hints []string) (string, error) {
	switch {
	case rate < 8000 || rate > 192000:
		return "", fmt.Errorf("cannot listen at %d samples a second", rate)
	case len(pcm) > maxListen*rate:
		return "", fmt.Errorf("the recording is longer than %d minutes", maxListen/60)
	}
	if err := e.stt.wait(ctx, e); err != nil {
		return "", err
	}
	if float64(len(pcm)) < shortest*float64(rate) {
		return "", fmt.Errorf("%w: it is too short", ErrNoSpeech)
	}
	select {
	case e.hearing <- struct{}{}:
		defer func() { <-e.hearing }()
	case <-ctx.Done():
		return "", ctx.Err()
	case <-e.ctx.Done():
		return "", ErrOff
	}
	samples, ok := prepare(pcm, rate)
	if !ok {
		return "", fmt.Errorf("%w: the microphone gives no sound", ErrNoSpeech)
	}

	e.use.RLock()
	defer e.use.RUnlock()
	if e.ears == nil {
		return "", ErrOff
	}
	var parts []string
	for _, s := range pieces(e.ears.speech(samples), len(samples)) {
		if ctx.Err() != nil {
			return "", ctx.Err()
		}
		if e.ctx.Err() != nil {
			return "", ErrOff
		}
		// The recognizer writes <unk> for a letter that it does not have.
		if t := strings.TrimSpace(strings.ReplaceAll(e.ears.write(samples[s.start:s.end]), "<unk>", "")); hasSpeech(t) {
			parts = append(parts, t)
		}
	}
	if len(parts) == 0 {
		return "", ErrNoSpeech
	}
	return useHints(strings.Join(parts, " "), hints), nil
}

// prepare brings a recording to 16 kHz, removes rumble and lifts a quiet voice.
// It returns false if there is no signal at all.
func prepare(pcm []int16, rate int) ([]float32, bool) {
	x := make([]float32, len(pcm))
	for i, v := range pcm {
		x[i] = float32(v) / 32768
	}
	x = highPass(resample(x, rate, hearRate), hearRate, 70)
	level := loudRMS(x, hearRate)
	if level < micSilence {
		return nil, false
	}
	// The recognizer was trained on speech of about this level. A cap keeps the noise of an empty room low.
	gain := float32(math.Min(0.08/level, 24))
	for i := range x {
		x[i] = clampf(x[i]*gain, -1, 1)
	}
	return x, true
}

// pieces joins stretches of speech into pieces of at most maxPhrase, cut in the pauses,
// with some air around them so that no first or last sound is lost.
func pieces(speech []span, total int) []span {
	var out []span
	for _, s := range speech {
		if n := len(out); n > 0 && float64(s.end-out[n-1].start) <= maxPhrase*hearRate {
			out[n-1].end = s.end
			continue
		}
		out = append(out, s)
	}
	for i := range out {
		lo, hi := 0, total
		if i > 0 {
			lo = out[i-1].end
		}
		if i < len(out)-1 {
			hi = (out[i].end + out[i+1].start) / 2
		}
		out[i].start = max(lo, out[i].start-padding)
		out[i].end = min(hi, out[i].end+padding)
	}
	return out
}
