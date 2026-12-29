package voice

import (
	"math"
	"math/rand/v2"
	"strings"
	"testing"
)

func TestVisemesHoldForAnyAudio(t *testing.T) {
	const rate = 22050
	texts := []string{"", ".", "a", "Mmm.", story, "Pepper baby mom, probably. Bob!", "zzz qqq www", "forty two", "Ähm, übermorgen."}
	rng := rand.New(rand.NewPCG(3, 4))
	noise := func(n int) []float32 {
		x := make([]float32, n)
		for i := range x {
			x[i] = float32(rng.NormFloat64() * 0.1)
		}
		return x
	}
	for _, text := range texts {
		for name, x := range map[string][]float32{
			"hum": hum(text, 1), "noise": noise(rate * 2), "silence": make([]float32, rate), "a click": noise(300), "nothing": nil,
			"far too short": noise(rate / 10), "far too long": append(hum(text, 2), noise(rate*25)...), "a long tail": append(hum(text, 2), make([]float32, rate*20)...),
		} {
			vs := readers.visemes(text, x, rate)
			t.Run(name, func(t *testing.T) { checkVisemes(t, vs, len(x)*1000/rate) })
		}
	}
	for _, rate := range []int{8000, 16000, 44100, 48000} {
		checkVisemes(t, readers.visemes(story, noise(rate), rate), 1000)
	}
}

// shapeAt gives the shape that shows at ms.
func shapeAt(vs []Viseme, ms int) int {
	s := shapeSil
	for _, v := range vs {
		if v.MS > ms {
			break
		}
		s = v.Shape
	}
	return s
}

// tone is a vowel: a buzz with formants, shaped by a slow swell.
func tone(ms int, f1, f2 float64) []float32 {
	const rate = 22050
	x := make([]float32, rate*ms/1000)
	for i := range x {
		s := 0.0
		for h := 1; h < 40; h++ {
			hz := 120 * float64(h)
			s += (math.Exp(-math.Pow((hz-f1)/150, 2)) + 0.5*math.Exp(-math.Pow((hz-f2)/200, 2)) + 0.05/float64(h)) * math.Sin(2*math.Pi*hz*float64(i)/rate)
		}
		x[i] = float32(0.2 * s * math.Min(1, 8*math.Sin(math.Pi*float64(i)/float64(len(x)))))
	}
	return x
}

func TestMouthClosesOnSilence(t *testing.T) {
	const rate = 22050
	var x []float32
	x = append(x, make([]float32, rate/5)...)
	x = append(x, tone(400, 750, 1200)...)
	x = append(x, make([]float32, rate/2)...) // 600 to 1100 ms
	x = append(x, tone(400, 750, 1200)...)
	x = append(x, make([]float32, rate*3/10)...)
	for _, text := range []string{"Ah, ah.", "Ah ah.", "Ah and all other things."} { // the pause may come as a surprise
		vs := readers.visemes(text, x, rate)
		checkVisemes(t, vs, len(x)*1000/rate)
		for _, ms := range []int{0, 100, 680, 850, 1040, 1600, 1750} {
			if s := shapeAt(vs, ms); s != shapeSil {
				t.Errorf("%q: shape %d at %d ms of silence", text, s, ms)
			}
		}
		for _, ms := range []int{400, 1300} {
			if s := shapeAt(vs, ms); s == shapeSil {
				t.Errorf("%q: the mouth is shut at %d ms while it speaks", text, ms)
			}
		}
	}
}

func TestLipsCloseInTheStop(t *testing.T) {
	const rate = 22050
	x := tone(260, 750, 1200)
	x = append(x, make([]float32, rate*70/1000)...) // the stop: 260 to 330 ms
	x = append(x, tone(300, 750, 1200)...)
	vs := readers.visemes("abba", x, rate)
	if s := shapeAt(vs, 295); s != shapePP {
		t.Errorf("the lips are open in the stop: %+v", vs)
	}
	for _, ms := range []int{130, 480} {
		if s := shapeAt(vs, ms); s != shapeAA {
			t.Errorf("shape %d in the vowel at %d ms: %+v", s, ms, vs)
		}
	}
	for i, v := range vs[:len(vs)-1] {
		if v.Shape == shapePP && vs[i+1].MS-v.MS < minClosure*hopMS {
			t.Errorf("the lips touch for %d ms only", vs[i+1].MS-v.MS)
		}
	}
}

// A louder vowel opens the mouth wider.
func TestOpeningFollowsLoudness(t *testing.T) {
	loud := opening(segment{class: cA, stress: true}, shapeAA, 0)
	soft := opening(segment{class: cA, stress: true}, shapeAA, -1.5)
	schwa := opening(segment{class: cAH}, shapeAA, 0)
	if !(loud > soft && loud > schwa && schwa > 0.2 && loud <= 1) {
		t.Errorf("loud %v, soft %v, schwa %v", loud, soft, schwa)
	}
}

func TestAlignCoversEverything(t *testing.T) {
	x := hum(story, 5)
	fs := readers.analyse(x, 22050)
	segs := segments(phonemes(pronounce(story)))
	readers.align(fs, segs)
	at := 0
	for i, s := range segs {
		if s.start != at || s.end < s.start {
			t.Fatalf("segment %d goes from %d to %d, but the last one ended at %d", i, s.start, s.end, at)
		}
		at = s.end
	}
	if at != len(fs) {
		t.Errorf("%d of %d frames", at, len(fs))
	}
}

func BenchmarkVisemes(b *testing.B) {
	said := pronounce(story)
	x := hum(said, 1)
	b.ReportMetric(float64(len(x))/22050, "audio-s")
	for b.Loop() {
		readers.visemes(said, x, 22050)
	}
}

func TestBritishSounds(t *testing.T) {
	sounds := func(k *sounds, text string) string {
		var b strings.Builder
		for _, p := range k.phones(text) {
			if p.code != pauseWord && p.code != pauseShort && p.code != pauseLong {
				b.WriteByte(p.code)
			}
		}
		return b.String()
	}
	for text, want := range map[string][2]string{
		"server":  {"sRvR", "s^vx"},
		"start":   {"stArt", "stAt"},
		"go":      {"Go", "Gxu"},
		"near":    {"nir", "nix"},
		"red":     {"rEd", "rEd"},
		"port":    {"pOrt", "pOt"},
		"the bad": {"9xb@d", "9xb@d"},
	} {
		if a, b := sounds(&readers, text), sounds(&accented, text); a != want[0] || b != want[1] {
			t.Errorf("%s: %s and %s, not %v", text, a, b, want)
		}
	}
}
