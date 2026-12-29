package voice

import (
	"math"
	"math/rand/v2"
	"slices"
	"testing"
)

// glide is a buzz whose pitch goes from one frequency to another.
func glide(from, to float64, rate, ms int) []float32 {
	x := make([]float32, rate*ms/1000)
	phase := 0.0
	for i := range x {
		hz := from * math.Pow(to/from, float64(i)/float64(len(x)))
		phase += hz / float64(rate)
		for h := 1; h <= 12; h++ {
			x[i] += float32(0.3 / float64(h) * math.Cos(2*math.Pi*float64(h)*phase))
		}
	}
	return x
}

// pitches gives the tenth and the ninetieth percentile of the pitch in Hz.
func pitches(x []float32, rate int) (low, high float64) {
	var hz []float64
	for _, p := range pitchTrack(x, rate, rate/100) {
		if p > 0 {
			hz = append(hz, float64(rate)/float64(p))
		}
	}
	if len(hz) == 0 {
		return 0, 0
	}
	slices.Sort(hz)
	return hz[len(hz)/10], hz[len(hz)*9/10]
}

func TestAnnounceFlattensThePitch(t *testing.T) {
	const rate = 22050
	x := glide(140, 260, rate, 1500)
	y := announce(x, rate)
	if len(y) != len(x) {
		t.Fatalf("%d samples became %d", len(x), len(y))
	}
	lo, hi := pitches(x, rate)
	lo2, hi2 := pitches(y, rate)
	before, after := 12*math.Log2(hi/lo), 12*math.Log2(hi2/lo2)
	if before < 7 || after > before*0.45 || after < before*0.15 {
		t.Errorf("the melody went from %.1f to %.1f semitones", before, after)
	}
	if mid := math.Sqrt(lo2 * hi2); mid < 170 || mid > 215 {
		t.Errorf("the voice moved to %.0f Hz", mid)
	}
	if a, b := loudRMS(x, rate), loudRMS(y, rate); b < a*0.7 || b > a*1.4 {
		t.Errorf("the level went from %.3f to %.3f", a, b)
	}
}

func TestAnnounceLeavesNoiseAlone(t *testing.T) {
	const rate = 22050
	rng := rand.New(rand.NewPCG(1, 1))
	noise := make([]float32, rate)
	for i := range noise {
		noise[i] = float32(0.1 * rng.NormFloat64())
	}
	for name, x := range map[string][]float32{"nothing": nil, "one sample": {0.5}, "silence": make([]float32, rate), "noise": noise} {
		y := announce(x, rate)
		if len(y) != len(x) {
			t.Fatalf("%s: %d samples became %d", name, len(x), len(y))
		}
		for i := range y {
			if v := float64(y[i]); math.IsNaN(v) || math.Abs(v) > 1.5 {
				t.Fatalf("%s: sample %d is %v", name, i, v)
			}
		}
	}
}
