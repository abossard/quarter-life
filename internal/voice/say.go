package voice

import (
	"container/list"
	"context"
	"strings"
	"sync"
	"unicode/utf8"
)

const (
	// maxLine bounds one Say. It is far more than anyone listens to.
	maxLine = 1200
	// A phrase is what the model speaks in one go. Short ones sound clipped, long ones delay a cancel.
	minPhrase, longPhrase = 14, 180

	pauseSentence, pauseClause = 220, 90 // ms
	leadIn, leadOut            = 40, 90  // ms of near silence that is kept around a line
)

// Say speaks text that Speakable has cleaned. voice is a speaker number, or Announcer.
// It returns as soon as the sentence in progress is done if ctx ends.
func (e *Engine) Say(ctx context.Context, text string, voice int) (*Speech, error) {
	return e.SayAs(ctx, text, voice, Manner{})
}

// SayAs is Say in a certain manner. The announcer has their own, whatever it says.
func (e *Engine) SayAs(ctx context.Context, text string, voice int, manner Manner) (*Speech, error) {
	text = clip(strings.Join(strings.Fields(text), " "), maxLine)
	if !hasSpeech(text) {
		return nil, ErrNothingToSay
	}
	if err := e.tts.wait(ctx, e); err != nil {
		return nil, err
	}
	m := memberOf(voice)
	if m.id >= accentBase {
		if s, _, _, _ := e.accents.get(); s != stateReady {
			m = standIn(m)
		}
	}
	if voice == Announcer {
		manner = Manner{}
	}
	how := manner.delivery()
	key := lineKey{m.id, voice == Announcer, how, text}
	if s := e.lines.get(key); s != nil {
		return s, nil
	}
	select {
	case e.speaking <- struct{}{}:
		defer func() { <-e.speaking }()
	case <-ctx.Done():
		return nil, ctx.Err()
	case <-e.ctx.Done():
		return nil, ErrOff
	}

	if m.id >= accentBase && !e.wakeAccents() {
		m = standIn(m)
		key.speaker = m.id
	}
	known := &readers
	if m.id >= accentBase {
		known = &accented
	}
	m.speed *= how.speed
	var pcm []float32
	var mouth []Viseme
	rate, gap := 0, 0
	for _, p := range phrases(text) {
		if err := ctx.Err(); err != nil {
			return nil, err
		}
		said := pronounce(p.text)
		samples, r, err := e.speakOnce(said, m)
		if err != nil {
			return nil, err
		}
		rate = r
		samples = trimSilence(samples, rate, known.quiet)
		if voice == Announcer {
			samples = announce(samples, rate)
		}
		pcm = append(pcm, make([]float32, gap*rate/1000)...)
		mouth = joinVisemes(mouth, known.visemes(said, samples, rate), len(pcm)*1000/rate)
		pcm = append(pcm, how.colour(samples, rate, uint64(m.id))...)
		gap = int(float32(p.pause) / how.speed)
	}
	s := &Speech{PCM: finish(pcm, rate), Rate: rate, Spoken: text, Visemes: mouth}
	e.lines.put(key, s)
	return s, nil
}

func (e *Engine) speakOnce(said string, m member) ([]float32, int, error) {
	e.use.RLock()
	defer e.use.RUnlock()
	if e.voice == nil || e.ctx.Err() != nil {
		return nil, 0, ErrOff
	}
	if v, ok := e.voice.(*systemVoice); ok { // it needs no help
		return v.speak(said, m.id, m.speed)
	}
	if m.id < accentBase {
		return readers.speak(e.voice, said, m.id, m.speed)
	}
	if e.accentVoice == nil {
		return nil, 0, ErrOff
	}
	x, rate, err := accented.speak(e.accentVoice, said, m.id-accentBase, m.speed)
	if err != nil {
		return nil, 0, err
	}
	return shortenPauses(x, rate, accented.quiet, longestPause), rate, nil
}

type phrase struct {
	text  string
	pause int // ms of silence that follows
}

// phrases cuts a line where a speaker would breathe.
func phrases(s string) []phrase {
	var out []phrase
	start := 0
	ends := sentenceEnds(s)
	for i, end := range ends {
		p := strings.TrimSpace(s[start:end])
		if len(p) < minPhrase && i < len(ends)-1 {
			continue // "Done!" goes along with the next sentence
		}
		if len(p) < minPhrase && len(out) > 0 && len(out[len(out)-1].text) < longPhrase {
			out[len(out)-1].text += " " + p
			break
		}
		start = end
		for len(p) > longPhrase {
			cut := breath(p)
			out = append(out, phrase{strings.TrimSpace(p[:cut]), pauseClause})
			p = strings.TrimSpace(p[cut:])
		}
		if hasSpeech(p) {
			out = append(out, phrase{p, pauseSentence})
		}
	}
	return out
}

// breath finds the place to cut a phrase that is too long: a comma, else a small word, else any space.
func breath(p string) int {
	head := p[:longPhrase]
	for _, mark := range []string{"; ", ": ", ", ", " and ", " but ", " because ", " that ", " "} {
		if i := strings.LastIndex(head, mark); i > longPhrase/3 {
			if mark[0] == ' ' {
				return i
			}
			return i + 1
		}
	}
	cut := longPhrase
	for !utf8.RuneStart(p[cut]) {
		cut--
	}
	return cut
}

// joinVisemes appends the shapes of the next phrase, which starts at offset ms.
func joinVisemes(all, more []Viseme, offset int) []Viseme {
	for _, v := range more {
		v.MS += offset
		if n := len(all); n > 0 {
			if all[n-1].Shape == v.Shape && v.Shape == shapeSil {
				continue
			}
			if v.MS <= all[n-1].MS {
				v.MS = all[n-1].MS + 1
			}
		}
		all = append(all, v)
	}
	return all
}

// lineCache keeps the lines that were spoken last, up to a number of bytes.
type lineCache struct {
	mu    sync.Mutex
	limit int
	size  int
	order *list.List // of *cachedLine, most recent first
	byKey map[lineKey]*list.Element
}

type lineKey struct {
	speaker  int
	announce bool
	how      delivery
	text     string
}

type cachedLine struct {
	key    lineKey
	speech *Speech
}

// cacheBytes holds about a minute and a half of speech.
const cacheBytes = 4 << 20

func newLineCache(limit int) *lineCache {
	return &lineCache{limit: limit, order: list.New(), byKey: map[lineKey]*list.Element{}}
}

func (c *lineCache) get(k lineKey) *Speech {
	c.mu.Lock()
	defer c.mu.Unlock()
	el := c.byKey[k]
	if el == nil {
		return nil
	}
	c.order.MoveToFront(el)
	s := *el.Value.(*cachedLine).speech
	return &s
}

func (c *lineCache) put(k lineKey, s *Speech) {
	c.mu.Lock()
	defer c.mu.Unlock()
	cost := func(s *Speech) int { return 2*len(s.PCM) + 24*len(s.Visemes) + len(s.Spoken) + 256 }
	if cost(s) > c.limit/2 {
		return
	}
	if el := c.byKey[k]; el != nil {
		c.order.MoveToFront(el)
		return
	}
	kept := *s
	c.byKey[k] = c.order.PushFront(&cachedLine{k, &kept})
	c.size += cost(s)
	for c.size > c.limit {
		el := c.order.Back()
		old := el.Value.(*cachedLine)
		c.order.Remove(el)
		delete(c.byKey, old.key)
		c.size -= cost(old.speech)
	}
}

func (c *lineCache) clear() {
	c.mu.Lock()
	defer c.mu.Unlock()
	c.size = 0
	c.order.Init()
	clear(c.byKey)
}
