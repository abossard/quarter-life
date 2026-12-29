package voice

import (
	"errors"
	"math"
	"math/rand/v2"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"testing"
	"time"
)

// realDir is the folder with the real models. Tests that need them are skipped where they are not installed;
// voicebench -download gets them.
func realDir(t testing.TB, need ...model) string {
	t.Helper()
	if !neural {
		t.Skip("this build has no speech engine")
	}
	root := os.Getenv("QUARTERLIFE_VOICE_DIR")
	if root == "" {
		cache, err := os.UserCacheDir()
		if err != nil {
			t.Skip(err)
		}
		root = filepath.Join(cache, "quarterlife", "voice")
	}
	f := fetcher{}
	for _, m := range need {
		if _, err := f.ensure(t.Context(), root, m, false); err != nil {
			t.Skip(err)
		}
	}
	return root
}

func realEngine(t testing.TB, o Options) *Engine {
	t.Helper()
	need := []model{voiceModel, accentModel}
	if !o.NoSTT {
		need = append(need, vadModel, earsModel)
	}
	o.Dir = realDir(t, need...)
	e, err := Open(t.Context(), o)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { e.Close() })
	<-e.Ready()
	if st := e.Status(); st.Problem != "" {
		t.Fatal(st.Problem)
	}
	return e
}

func TestRealVoices(t *testing.T) {
	e := realEngine(t, Options{NoSTT: true})
	for _, id := range append([]int{Announcer}, append(Voices("f")[:4], Voices("m")[:4]...)...) {
		s, err := e.Say(t.Context(), story, id)
		if err != nil {
			t.Fatal(err)
		}
		checkSpeech(t, s)
		if d := s.Duration().Seconds(); d < 5 || d > 12 {
			t.Errorf("voice %d takes %.1f s", id, d)
		}
		checkMouth(t, s)
	}
}

// checkMouth holds the shapes against the sound: shut while it is silent, open while it is loud.
func checkMouth(t *testing.T, s *Speech) {
	t.Helper()
	x := make([]float32, len(s.PCM))
	for i, v := range s.PCM {
		x[i] = float32(v) / 32768
	}
	hop := s.Rate / 100
	loud := loudRMS(x, s.Rate)
	quiet, open, voiced, moving := 0, 0, 0, 0
	for i := 5; (i+5)*hop < len(x); i++ {
		shape := shapeAt(s.Visemes, i*10)
		if rms(x[(i-5)*hop:(i+5)*hop]) < loud*0.01 { // the middle of a pause
			quiet++
			if shape != shapeSil {
				open++
			}
		}
		if rms(x[i*hop:(i+1)*hop]) > loud*0.7 {
			voiced++
			if shape != shapeSil {
				moving++
			}
		}
	}
	if open*20 > quiet {
		t.Errorf("the mouth is open in %d of %d silent frames", open, quiet)
	}
	if moving*100 < voiced*97 {
		t.Errorf("the mouth moves in only %d of %d loud frames", moving, voiced)
	}
}

func TestRealRoundTrip(t *testing.T) {
	e := realEngine(t, Options{})
	for i, line := range []string{
		"Please refactor the session router and run the tests again.",
		"Push the branch and open a pull request.",
		"Attention, please. The build is green again.",
	} {
		voice := []int{Voices("f")[0], Voices("m")[10], Announcer}[i]
		s, err := e.Say(t.Context(), line, voice)
		if err != nil {
			t.Fatal(err)
		}
		got, err := e.Hear(t.Context(), s.PCM, s.Rate)
		if err != nil {
			t.Fatal(err)
		}
		if plain(got) != plain(line) {
			t.Errorf("voice %d said %q, heard %q", voice, line, got)
		}
	}
}

// wrongWords counts the words of a line that were not heard.
func wrongWords(line, heard string) int {
	code := map[string]byte{}
	words := func(s string) []byte {
		var out []byte
		for w := range strings.FieldsSeq(plain(s)) {
			if code[w] == 0 {
				code[w] = byte(len(code) + 1)
			}
			out = append(out, code[w])
		}
		return out
	}
	a, b := words(line), words(heard)
	d := distance(a, b, func(x, y byte) float64 {
		if x == y {
			return 0
		}
		return 1
	})
	return int(math.Round(d * float64(max(len(a), len(b)))))
}

// Every accent must be understood, and the second model has to give the first sound of a line. The models never speak a
// line twice in the same way, so a word may go wrong here and there.
func TestRealAccents(t *testing.T) {
	e := realEngine(t, Options{})
	line := "Careful, both tests failed. The branch is not ready."
	wrong, lost := 0, 0
	for name, ids := range accentGroups {
		s, err := e.Say(t.Context(), line, ids[0])
		if err != nil {
			t.Fatal(err)
		}
		checkSpeech(t, s)
		checkMouth(t, s)
		got, err := e.Hear(t.Context(), s.PCM, s.Rate)
		if err != nil {
			t.Fatal(err)
		}
		n := wrongWords(line, got)
		if wrong += n; n > 2 {
			t.Errorf("%s, voice %d: heard %q", name, ids[0], got)
		}
		if !strings.HasPrefix(plain(got), "careful") {
			t.Logf("%s, voice %d: heard %q", name, ids[0], got)
			lost++
		}
	}
	if wrong > len(accentGroups)/2 || lost > 2 {
		t.Errorf("%d words were not understood, and %d lines lost their start", wrong, lost)
	}
}

// Somebody who is old speaks a little slower and lower. Everybody must still understand them, and the mouth must fit.
func TestRealAges(t *testing.T) {
	e := realEngine(t, Options{})
	line := "Please refactor the session router and run the tests again."
	var wrong [2]int
	for _, id := range []int{Voices("f")[0], Voices("m")[0], Voices("f")[4], Voices("m")[6]} {
		var length, hz [2]float64
		for i, age := range []float64{25, 84} {
			s, err := e.SayAs(t.Context(), line, id, Manner{Age: age})
			if err != nil {
				t.Fatal(err)
			}
			checkSpeech(t, s)
			checkMouth(t, s)
			got, err := e.Hear(t.Context(), s.PCM, s.Rate)
			if err != nil {
				t.Fatal(err)
			}
			if n := wrongWords(line, got); n > 0 {
				wrong[i] += n
				t.Logf("voice %d at %g: heard %q", id, age, got)
			}
			x := make([]float32, len(s.PCM))
			for j, v := range s.PCM {
				x[j] = float32(v) / 32768
			}
			lo, hi := pitches(x, s.Rate)
			length[i], hz[i] = s.Duration().Seconds(), math.Sqrt(lo*hi)
		}
		if r := length[1] / length[0]; r < 1.03 || r > 1.3 {
			t.Errorf("voice %d takes %.2f times as long when old", id, r)
		}
		if st := 12 * math.Log2(hz[1]/hz[0]); st > 1 || st < -3.5 {
			t.Errorf("voice %d moves by %.1f semitones when old", id, st)
		}
	}
	if wrong[1] > 5 {
		t.Errorf("%d of 40 words were not understood from the young and %d from the old", wrong[0], wrong[1])
	}
}

func TestRealHints(t *testing.T) {
	e := realEngine(t, Options{})
	s, err := e.Say(t.Context(), "What is Goolnahra working on right now?", Voices("f")[0])
	if err != nil {
		t.Fatal(err)
	}
	got, err := e.HearWith(t.Context(), s.PCM, s.Rate, []string{"Gulnara", "Rizal", "goroutine"})
	if err != nil || !strings.Contains(got, "Gulnara") {
		t.Errorf("heard %q, %v", got, err)
	}
}

func plain(s string) string {
	return strings.Join(strings.FieldsFunc(strings.ToLower(s), func(r rune) bool { return r < 'a' || r > 'z' }), " ")
}

// Hiss, hum and clicks are not speech, however loud they are.
func TestRealNoSpeech(t *testing.T) {
	e := realEngine(t, Options{NoTTS: true})
	rng := rand.New(rand.NewPCG(1, 2))
	const rate = 48000
	for name, f := range map[string]func(i int) float64{
		"hiss":        func(int) float64 { return 1500 * rng.NormFloat64() },
		"faint hiss":  func(int) float64 { return 20 * rng.NormFloat64() },
		"mains hum":   func(i int) float64 { return 4000 * math.Sin(2*math.Pi*50*float64(i)/rate) },
		"key strokes": func(i int) float64 { return 20000 * rng.NormFloat64() * math.Exp(-float64(i%9000)/150) },
	} {
		pcm := make([]int16, 4*rate)
		for i := range pcm {
			pcm[i] = int16(max(-32768, min(32767, f(i))))
		}
		if got, err := e.Hear(t.Context(), pcm, rate); !errors.Is(err, ErrNoSpeech) {
			t.Errorf("%s: %q, %v", name, got, err)
		}
	}
}

// Many lines at once, with voices of both genders, must neither mix up nor pile up memory.
func TestRealLoad(t *testing.T) {
	if testing.Short() {
		t.Skip("takes a while")
	}
	e := realEngine(t, Options{NoSTT: true})
	round := 0
	say := func(rounds int) {
		round++
		var wg sync.WaitGroup
		for g := range 4 {
			wg.Go(func() {
				for i := range rounds {
					line := "Line " + strconv.Itoa(round*1000+g*100+i) + " is done."
					s, err := e.Say(t.Context(), line, PickVoice("m", uint64(i)))
					if err != nil {
						t.Error(err)
						return
					}
					if d := s.Duration(); d < 600*time.Millisecond || d > 8*time.Second {
						t.Errorf("%q takes %v", line, d)
					}
				}
			})
		}
		wg.Wait()
	}
	// The memory pool of the runtime grows in jumps, most of them in the first hundred lines, a few later. A buffer that is
	// lost with every line makes every round grow. So one quiet round is enough, and a leak never has one.
	say(25)
	var grown []int
	for range 5 {
		before := resident()
		say(20)
		grown = append(grown, resident()-before)
		if before == 0 || grown[len(grown)-1] <= 5 {
			return
		}
	}
	t.Errorf("every round of 80 lines makes the process grow, in MB: %v", grown)
}

// resident is the memory of this process in MB, or 0 where the system does not say.
func resident() int {
	b, _ := os.ReadFile("/proc/self/status")
	_, rest, _ := strings.Cut(string(b), "VmRSS:")
	if f := strings.Fields(rest); len(f) > 0 {
		kb, _ := strconv.Atoi(f[0])
		return kb / 1024
	}
	return 0
}

func BenchmarkRealLoad(b *testing.B) {
	dir := realDir(b, voiceModel)
	for b.Loop() {
		e, err := Open(b.Context(), Options{Dir: dir, NoSTT: true})
		if err != nil {
			b.Fatal(err)
		}
		<-e.Ready()
		e.Close()
	}
}

func BenchmarkRealSay(b *testing.B) {
	e := realEngine(b, Options{NoSTT: true})
	for _, c := range []struct{ name, text string }{{"short", "All tests pass."}, {"sentence", "I fixed the race in the session router."}, {"long", story}} {
		b.Run(c.name, func(b *testing.B) {
			i := 0
			for b.Loop() {
				if _, err := e.Say(b.Context(), c.text, i); err != nil { // another voice each time, so nothing is cached
					b.Fatal(err)
				}
				i++
			}
		})
	}
}

func BenchmarkRealHear(b *testing.B) {
	e := realEngine(b, Options{})
	s, err := e.Say(b.Context(), story, PickVoice("f", 0))
	if err != nil {
		b.Fatal(err)
	}
	b.ReportMetric(s.Duration().Seconds(), "audio-s")
	for b.Loop() {
		if _, err := e.Hear(b.Context(), s.PCM, s.Rate); err != nil {
			b.Fatal(err)
		}
	}
}
