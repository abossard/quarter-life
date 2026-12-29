package voice

import (
	"cmp"
	"context"
	"errors"
	"math"
	"math/rand/v2"
	"runtime"
	"slices"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"
)

// fakeVoice hums: a noisy tone for every word, a gap between words.
type fakeVoice struct {
	calls, now, most atomic.Int32
	delay            time.Duration
	closed           atomic.Bool
	fail             error

	mu  sync.Mutex
	ids []int
}

// speakers are the voices that spoke, in the order of their numbers.
func (f *fakeVoice) speakers() []int {
	f.mu.Lock()
	defer f.mu.Unlock()
	slices.Sort(f.ids)
	return slices.Compact(slices.Clone(f.ids))
}

func (f *fakeVoice) speak(text string, speaker int, speed float32) ([]float32, int, error) {
	f.calls.Add(1)
	f.mu.Lock()
	f.ids = append(f.ids, speaker)
	f.mu.Unlock()
	n := f.now.Add(1)
	defer f.now.Add(-1)
	for m := f.most.Load(); n > m && !f.most.CompareAndSwap(m, n); m = f.most.Load() {
	}
	time.Sleep(f.delay)
	if f.closed.Load() {
		panic("a freed model was used")
	}
	return hum(text, uint64(speaker)), 22050, f.fail
}

func (f *fakeVoice) close() { f.closed.Store(true) }

func hum(text string, seed uint64) []float32 {
	const rate = 22050
	rng := rand.New(rand.NewPCG(seed, 1))
	out := make([]float32, rate/5)
	for w := range strings.FieldsSeq(text) {
		n := rate * (60 + 45*len(w)) / 1000
		for i := range n {
			env := math.Sin(math.Pi * float64(i) / float64(n))
			s := math.Sin(2*math.Pi*140*float64(i)/rate) + 0.5*math.Sin(2*math.Pi*700*float64(i)/rate)
			out = append(out, float32(env*(0.3*s+0.1*rng.NormFloat64())))
		}
		out = append(out, make([]float32, rate/40)...)
		if strings.ContainsAny(w, ".,") {
			out = append(out, make([]float32, rate/5)...)
		}
	}
	return append(out, make([]float32, rate/5)...)
}

type fakeEars struct {
	writes atomic.Int32
	text   string // what it writes, or " words "
}

func (f *fakeEars) speech(x []float32) []span {
	var out []span // everything louder than a whisper
	for i := 0; i+800 <= len(x); i += 800 {
		if loudRMS(x[i:i+800], hearRate) < 0.02 {
			continue
		}
		if n := len(out); n > 0 && out[n-1].end == i {
			out[n-1].end = i + 800
			continue
		}
		out = append(out, span{i, i + 800})
	}
	return out
}

func (f *fakeEars) write(x []float32) string {
	f.writes.Add(1)
	return cmp.Or(f.text, " words ")
}

func (f *fakeEars) close() {}

func testEngine(t *testing.T, s synth, r scribe) *Engine {
	t.Helper()
	e := newEngine(context.Background(), Options{})
	if s != nil {
		e.setVoice(s)
		e.tts.set(stateReady, "fake voice", nil)
	}
	if r != nil {
		e.ears = r
		e.stt.set(stateReady, "fake ears", nil)
	}
	close(e.ready)
	t.Cleanup(func() { e.Close() })
	return e
}

const story = "The build is green again. I fixed the race in the session router, and all 42 tests pass! Do you want me to open a pull request?"

func checkSpeech(t *testing.T, s *Speech) {
	t.Helper()
	ms := int(s.Duration().Milliseconds())
	if len(s.PCM) == 0 || s.Rate < 8000 || ms == 0 {
		t.Fatalf("no audio: %d samples at %d", len(s.PCM), s.Rate)
	}
	clipped := 0
	for _, v := range s.PCM {
		if v == math.MaxInt16 || v == math.MinInt16 {
			clipped++
		}
	}
	if clipped > 0 {
		t.Errorf("%d samples are clipped", clipped)
	}
	checkVisemes(t, s.Visemes, ms)
}

func checkVisemes(t *testing.T, vs []Viseme, ms int) {
	t.Helper()
	if len(vs) == 0 {
		t.Fatal("no mouth shapes")
	}
	for i, v := range vs {
		if v.Shape < 0 || v.Shape > 14 {
			t.Errorf("shape %d at %d ms", v.Shape, v.MS)
		}
		if v.Weight < 0 || v.Weight > 1 {
			t.Errorf("weight %v at %d ms", v.Weight, v.MS)
		}
		if v.MS < 0 || v.MS > ms {
			t.Errorf("%d ms is outside of %d ms", v.MS, ms)
		}
		if i > 0 && v.MS <= vs[i-1].MS {
			t.Errorf("%d ms comes after %d ms", v.MS, vs[i-1].MS)
		}
		if i > 0 && v.Shape == vs[i-1].Shape {
			t.Errorf("shape %d is repeated at %d ms", v.Shape, v.MS)
		}
	}
	if last := vs[len(vs)-1]; last.Shape != shapeSil {
		t.Errorf("the mouth stays open: %+v", last)
	}
	if first := vs[0]; first.MS != 0 {
		t.Errorf("the first shape is at %d ms", first.MS)
	}
}

func TestSay(t *testing.T) {
	f := &fakeVoice{}
	e := testEngine(t, f, nil)
	s, err := e.Say(t.Context(), story, 12)
	if err != nil {
		t.Fatal(err)
	}
	checkSpeech(t, s)
	if s.Spoken != story {
		t.Errorf("spoken: %q", s.Spoken)
	}
	calls := f.calls.Load()
	if calls != 3 {
		t.Errorf("%d phrases, want 3", calls)
	}
	again, err := e.Say(t.Context(), "  "+story+"\n", 12)
	if err != nil || &again.PCM[0] != &s.PCM[0] || f.calls.Load() != calls {
		t.Errorf("the line was not kept: %v, %d calls", err, f.calls.Load())
	}
	if _, err := e.Say(t.Context(), story, 13); err != nil || f.calls.Load() == calls {
		t.Errorf("another voice got the same line: %v", err)
	}
	if _, err := e.Say(t.Context(), " ... ", 1); !errors.Is(err, ErrNothingToSay) {
		t.Errorf("silence: %v", err)
	}
	for _, voice := range []int{Announcer, -1, -99, 903, 904, 1 << 40} {
		if _, err := e.Say(t.Context(), "Attention, please.", voice); err != nil {
			t.Errorf("voice %d: %v", voice, err)
		}
	}
	if st := e.Status(); !st.TTS || st.STT || st.Engine != "fake voice" {
		t.Errorf("status %+v", st)
	}
}

func TestSayIsBounded(t *testing.T) {
	f := &fakeVoice{delay: 5 * time.Millisecond}
	e := testEngine(t, f, nil)
	var wg sync.WaitGroup
	for i := range 12 {
		wg.Go(func() {
			if _, err := e.Say(t.Context(), story, i); err != nil {
				t.Error(err)
			}
		})
	}
	wg.Wait()
	if m := f.most.Load(); m > maxSpeaking {
		t.Errorf("%d lines were made at the same time", m)
	}
}

func TestSayCancel(t *testing.T) {
	f := &fakeVoice{delay: 50 * time.Millisecond}
	e := testEngine(t, f, nil)
	var wg sync.WaitGroup
	for i := range maxSpeaking { // take every slot
		wg.Go(func() { e.Say(t.Context(), story, i) })
	}
	time.Sleep(10 * time.Millisecond)
	ctx, cancel := context.WithTimeout(t.Context(), 20*time.Millisecond)
	defer cancel()
	start := time.Now()
	if _, err := e.Say(ctx, story, 9); !errors.Is(err, context.DeadlineExceeded) || time.Since(start) > 45*time.Millisecond {
		t.Errorf("waiting for a slot: %v after %v", err, time.Since(start))
	}
	wg.Wait()

	ctx, cancel = context.WithCancel(t.Context())
	time.AfterFunc(10*time.Millisecond, cancel)
	before := f.calls.Load()
	if _, err := e.Say(ctx, story, 10); !errors.Is(err, context.Canceled) {
		t.Errorf("in the middle: %v", err)
	}
	if n := f.calls.Load() - before; n != 1 {
		t.Errorf("%d phrases were made after the cancel", n)
	}
}

func TestSayWaitsForTheLoadButNotForTheDownload(t *testing.T) {
	e := newEngine(context.Background(), Options{})
	close(e.ready)
	defer e.Close()
	if !e.Status().Loading {
		t.Error("not loading")
	}
	time.AfterFunc(20*time.Millisecond, func() {
		e.setVoice(&fakeVoice{})
		e.tts.set(stateReady, "fake voice", nil)
	})
	if _, err := e.Say(t.Context(), "Hello there.", 1); err != nil {
		t.Errorf("while loading: %v", err)
	}
	e.tts.set(stateDownloading, "", nil)
	if _, err := e.Say(t.Context(), "Hello there.", 1); !errors.Is(err, ErrDownloading) || !errors.Is(err, ErrOff) {
		t.Errorf("while downloading: %v", err)
	}
	e.tts.set(stateOff, "", nil)
	if _, err := e.Say(t.Context(), "Hello there.", 1); !errors.Is(err, ErrOff) {
		t.Errorf("off: %v", err)
	}
	if _, err := e.Say(t.Context(), "Hello there.", 1); err == nil {
		t.Error("off, but it spoke")
	}
}

func TestCloseWhileBusy(t *testing.T) {
	before := runtime.NumGoroutine()
	for range 20 {
		f := &fakeVoice{delay: time.Millisecond}
		e := testEngine(t, f, &fakeEars{})
		var wg sync.WaitGroup
		for i := range 6 {
			wg.Go(func() {
				for j := range 10 {
					if _, err := e.Say(context.Background(), story, i*100+j); err != nil {
						if !errors.Is(err, ErrOff) {
							t.Errorf("after Close: %v", err)
						}
						return
					}
				}
			})
			wg.Go(func() { e.Hear(context.Background(), recording(2), 48000) })
		}
		time.Sleep(3 * time.Millisecond)
		if err := e.Close(); err != nil {
			t.Error(err)
		}
		e.Close()
		wg.Wait()
		if st := e.Status(); st.TTS || st.STT || st.Loading {
			t.Errorf("status after Close: %+v", st)
		}
	}
	for range 50 {
		if runtime.NumGoroutine() <= before+1 {
			return
		}
		time.Sleep(10 * time.Millisecond)
	}
	t.Errorf("%d goroutines before, %d after", before, runtime.NumGoroutine())
}

func TestOpenWithNothing(t *testing.T) {
	t.Setenv("PATH", "")
	e, err := Open(t.Context(), Options{Dir: t.TempDir()})
	if err != nil {
		t.Fatal(err)
	}
	defer e.Close()
	<-e.Ready()
	st := e.Status()
	if st.TTS || st.STT || st.Loading || st.Engine != "none" || st.Problem == "" {
		t.Errorf("status %+v", st)
	}
	if _, err := e.Say(t.Context(), "Hello there.", 1); !errors.Is(err, ErrOff) {
		t.Error(err)
	}
	if _, err := e.Hear(t.Context(), recording(1), 48000); !errors.Is(err, ErrOff) {
		t.Error(err)
	}
	quiet, _ := Open(t.Context(), Options{Dir: t.TempDir(), NoTTS: true, NoSTT: true})
	defer quiet.Close()
	<-quiet.Ready()
	if st := quiet.Status(); st.Problem != "" || st.Loading {
		t.Errorf("both halves were switched off, but: %+v", st)
	}
}

func TestLineCache(t *testing.T) {
	line := func(n int) *Speech { return &Speech{PCM: make([]int16, n), Rate: 22050} }
	c := newLineCache(10_000)
	key := func(i int) lineKey { return lineKey{speaker: i} }
	c.put(key(1), line(1000))
	c.put(key(2), line(1000))
	c.put(key(3), line(1000))
	c.get(key(1)) // now 2 is the oldest
	c.put(key(4), line(1000))
	c.put(key(5), line(1000))
	if c.get(key(2)) != nil || c.get(key(1)) == nil || c.get(key(5)) == nil {
		t.Error("the wrong line was dropped")
	}
	if c.size > c.limit || len(c.byKey) != c.order.Len() {
		t.Errorf("%d bytes of %d, %d keys, %d lines", c.size, c.limit, len(c.byKey), c.order.Len())
	}
	c.put(key(6), line(100_000))
	if c.get(key(6)) != nil {
		t.Error("a huge line was kept")
	}
	c.clear()
	if c.get(key(1)) != nil || c.size != 0 {
		t.Error("not cleared")
	}
}

func TestPhrases(t *testing.T) {
	got := phrases("Done! All tests pass. OK.")
	if len(got) != 1 || got[0].text != "Done! All tests pass. OK." {
		t.Errorf("short sentences: %+v", got)
	}
	long := strings.Repeat("I looked at the store package, and then at the router, ", 12) + "and that was it."
	total := 0
	for _, p := range phrases(long) {
		if len(p.text) > longPhrase || p.text == "" {
			t.Errorf("a phrase of %d bytes", len(p.text))
		}
		total += len(strings.Fields(p.text))
	}
	if total != len(strings.Fields(long)) {
		t.Errorf("%d words of %d", total, len(strings.Fields(long)))
	}
	for _, p := range phrases(strings.Repeat("ä", 500)) {
		if strings.ContainsRune(p.text, '\ufffd') {
			t.Error("a letter was cut in half")
		}
	}
}

// recording is seconds of a voice at 48 kHz with silence around it.
func recording(seconds float64) []int16 {
	const rate = 48000
	n := int(seconds * rate)
	out := make([]int16, n+rate)
	for i := range n {
		out[rate/2+i] = int16(3000 * math.Sin(2*math.Pi*200*float64(i)/rate) * (1 + math.Sin(2*math.Pi*4*float64(i)/rate)))
	}
	return out
}

func TestHearWith(t *testing.T) {
	e := testEngine(t, nil, &fakeEars{text: " Tell M<unk>Kulnar to fix the go routine."})
	pcm := make([]int16, 16000)
	for i := range pcm {
		pcm[i] = int16(8000 * math.Sin(float64(i)/5))
	}
	for _, c := range []struct {
		hints []string
		want  string
	}{
		{nil, "Tell MKulnar to fix the go routine."},
		{[]string{"goroutine", "Xiomara"}, "Tell MKulnar to fix the goroutine."},
	} {
		if got, err := e.HearWith(t.Context(), pcm, 16000, c.hints); err != nil || got != c.want {
			t.Errorf("%v: %q, %v", c.hints, got, err)
		}
	}
	if got, err := e.Hear(t.Context(), pcm, 16000); err != nil || got != "Tell MKulnar to fix the go routine." {
		t.Errorf("%q, %v", got, err)
	}
}

func TestHear(t *testing.T) {
	e := testEngine(t, nil, &fakeEars{})
	if got, err := e.Hear(t.Context(), recording(2), 48000); err != nil || got != "words" {
		t.Errorf("%q %v", got, err)
	}
	for name, c := range map[string]struct {
		pcm  []int16
		rate int
	}{
		"empty":   {nil, 16000},
		"a tap":   {recording(0)[:1000], 48000},
		"silence": {make([]int16, 32000), 16000},
		"muted":   {lastBit(32000), 16000},
	} {
		if _, err := e.Hear(t.Context(), c.pcm, c.rate); !errors.Is(err, ErrNoSpeech) {
			t.Errorf("%s: %v", name, err)
		}
	}
	if _, err := e.Hear(t.Context(), recording(1), 4000); err == nil || errors.Is(err, ErrNoSpeech) {
		t.Errorf("a bad rate: %v", err)
	}
	ctx, cancel := context.WithCancel(t.Context())
	cancel()
	if _, err := e.Hear(ctx, recording(2), 48000); !errors.Is(err, context.Canceled) {
		t.Errorf("cancelled: %v", err)
	}
}

// lastBit is the last bit of a converter with no signal.
func lastBit(n int) []int16 {
	out := make([]int16, n)
	for i := range out {
		out[i] = int16(i % 2)
	}
	return out
}

func TestPieces(t *testing.T) {
	const s = hearRate
	got := pieces([]span{{1 * s, 8 * s}, {9 * s, 16 * s}, {17 * s, 25 * s}, {40 * s, 41 * s}}, 41*s+100)
	want := []span{{1*s - padding, 16*s + padding}, {17*s - padding, 25*s + padding}, {40*s - padding, 41*s + 100}}
	if len(got) != len(want) {
		t.Fatalf("%+v", got)
	}
	for i := range got {
		if got[i] != want[i] {
			t.Errorf("piece %d is %+v, want %+v", i, got[i], want[i])
		}
	}
	for i := 1; i < len(got); i++ {
		if got[i].start < got[i-1].end-padding {
			t.Error("pieces overlap")
		}
	}
	if pieces(nil, 100) != nil {
		t.Error("pieces of nothing")
	}
}

func TestResample(t *testing.T) {
	tone := func(hz float64, rate int) []float32 {
		x := make([]float32, rate)
		for i := range x {
			x[i] = float32(0.5 * math.Sin(2*math.Pi*hz*float64(i)/float64(rate)))
		}
		return x
	}
	for _, from := range []int{8000, 22050, 44100, 48000} {
		got := resample(tone(1000, from), from, hearRate)
		if math.Abs(float64(len(got)-hearRate)) > 2 {
			t.Errorf("%d Hz: %d samples", from, len(got))
		}
		want := tone(1000, hearRate)
		var worst float64
		for i := 500; i < 15000; i++ {
			worst = max(worst, math.Abs(float64(got[i]-want[i])))
		}
		if worst > 0.01 {
			t.Errorf("%d Hz: the tone is off by %.3f", from, worst)
		}
	}
	// 11 kHz does not fit into 16 kHz audio and must vanish, not turn into 5 kHz.
	if l := loudRMS(resample(tone(11000, 48000), 48000, hearRate)[1000:15000], hearRate); l > 0.002 {
		t.Errorf("alias at %.4f", l)
	}
}

func TestShortenPauses(t *testing.T) {
	const rate = 22050
	word := glide(200, 200, rate, 300)
	quiet := func(ms int) []float32 { return make([]float32, rate*ms/1000) }
	x := slices.Concat(quiet(50), word, quiet(900), word, quiet(120), word, quiet(400))
	y := shortenPauses(x, rate, 0.02, 280)
	if ms := len(y) * 1000 / rate; ms < 50+3*300+280+120+280-30 || ms > 50+3*300+280+120+280+30 {
		t.Errorf("%d ms became %d ms", len(x)*1000/rate, ms)
	}
	if a, b := rms(x)*math.Sqrt(float64(len(x))), rms(y)*math.Sqrt(float64(len(y))); math.Abs(a-b) > a/1000 {
		t.Errorf("the words lost something: %g and %g", a, b)
	}
	for _, x := range [][]float32{nil, {0.1}, quiet(20), word} {
		if y := shortenPauses(x, rate, 0.02, 280); !slices.Equal(x, y) {
			t.Errorf("%d samples became %d", len(x), len(y))
		}
	}
}

func TestFinishLevels(t *testing.T) {
	for _, gain := range []float32{0.01, 0.2, 1, 5} {
		x := hum("one two three four five", 1)
		for i := range x {
			x[i] *= gain
		}
		out := finish(x, 22050)
		y := make([]float32, len(out))
		for i, v := range out {
			y[i] = float32(v) / 32768
		}
		if l := loudRMS(y, 22050); gain > 0.05 && (l < speechLevel*0.8 || l > speechLevel*1.2) {
			t.Errorf("gain %v: level %.3f", gain, l)
		}
	}
	if out := finish(nil, 22050); len(out) != 0 {
		t.Error("sound out of nothing")
	}
}
