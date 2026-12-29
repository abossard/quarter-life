package voice

import (
	"math"
	"reflect"
	"slices"
	"testing"
)

func TestDelivery(t *testing.T) {
	if d := (Manner{}).delivery(); d != (delivery{speed: 1}) {
		t.Errorf("the zero value gives %+v", d)
	}
	if d := (Manner{Pace: 1, Age: 25}).delivery(); d != (delivery{speed: 1}) {
		t.Errorf("a young voice gives %+v", d)
	}
	if a, b := (Manner{Age: 61.2}).delivery(), (Manner{Age: 61.9}).delivery(); a != b {
		t.Errorf("less than a year apart: %+v and %+v", a, b)
	}
	last := delivery{speed: 2}
	for age := 0.0; age <= 120; age += 5 {
		d := Manner{Age: age}.delivery()
		if d.speed > last.speed || d.years < last.years {
			t.Errorf("at %g: %+v after %+v", age, d, last)
		}
		last = d
	}
	if last.speed < 0.8 || last.years != 1 {
		t.Errorf("the oldest speaks like %+v", last)
	}
	for _, v := range []float64{math.NaN(), math.Inf(1), math.Inf(-1), -1, 1e300, 1e-300} {
		for _, m := range []Manner{{Pace: v}, {Pitch: v}, {Age: v}, {v, v, v}} {
			d := m.delivery()
			if !(d.speed >= 0.6 && d.speed <= 1.3) || !(d.pitch >= -4 && d.pitch <= 4) || !(d.years >= 0 && d.years <= 1) {
				t.Errorf("%+v gives %+v", m, d)
			}
		}
	}
}

func TestColourMovesThePitchAndNotTheTime(t *testing.T) {
	const rate = 22050
	middle := func(x []float32) float64 {
		lo, hi := pitches(x, rate)
		return math.Sqrt(lo * hi)
	}
	for _, c := range []struct {
		hz, want float64 // semitones
		m        Manner
	}{
		{220, 2, Manner{Pitch: 2}},
		{110, -2, Manner{Pitch: -2}},
		{220, -ageDrops, Manner{Age: 90}},
		{110, -ageDrops / 3, Manner{Age: 90}},
	} {
		// Three words, so that there is a rhythm to lose.
		word, gap := glide(c.hz*1.03, c.hz*0.97, rate, 400), make([]float32, rate/8)
		x := slices.Concat(gap, word, gap, word, gap, word, gap)
		y := c.m.delivery().colour(x, rate, 1)
		if len(y) != len(x) {
			t.Fatalf("%+v: %d samples became %d", c.m, len(x), len(y))
		}
		if got := 12 * math.Log2(middle(y)/middle(x)); math.Abs(got-c.want) > 0.4 {
			t.Errorf("%+v moved %g Hz by %.2f semitones, not %.2f", c.m, c.hz, got, c.want)
		}
		hop := rate / 100
		for i := 0; i+hop <= len(x); i += hop {
			// A pulse is as long as a frame, so an edge may move by one.
			quiet := rms(x[max(0, i-2*hop):min(len(x), i+3*hop)]) == 0
			if quiet && rms(y[i:i+hop]) > 0.01 {
				t.Fatalf("%+v: a pause has sound at %d ms", c.m, i*1000/rate)
			}
		}
		if again := c.m.delivery().colour(x, rate, 1); !slices.Equal(again, y) {
			t.Errorf("%+v: the same line sounds different the second time", c.m)
		}
	}
}

func TestColourLeavesOtherSoundsAlone(t *testing.T) {
	old := Manner{Age: 80, Pitch: -1}.delivery()
	for _, x := range [][]float32{nil, {0.5}, make([]float32, 100), make([]float32, 22050)} {
		if y := old.colour(x, 22050, 1); !slices.Equal(x, y) {
			t.Errorf("%d samples changed", len(x))
		}
	}
}

func TestSayAs(t *testing.T) {
	voice := &fakeVoice{}
	e := testEngine(t, voice, nil)
	say := func(speaker int, m Manner) *Speech {
		t.Helper()
		s, err := e.SayAs(t.Context(), story, speaker, m)
		if err != nil {
			t.Fatal(err)
		}
		checkSpeech(t, s)
		return s
	}
	plain, err := e.Say(t.Context(), story, 389)
	if err != nil {
		t.Fatal(err)
	}
	spoken := voice.calls.Load()
	if s := say(389, Manner{}); !reflect.DeepEqual(s, plain) || voice.calls.Load() != spoken {
		t.Error("the zero manner is not the same as Say")
	}
	low := say(389, Manner{Pitch: -2})
	if voice.calls.Load() == spoken || slices.Equal(low.PCM, plain.PCM) {
		t.Error("another manner came from the cache")
	}
	if !reflect.DeepEqual(low.Visemes, plain.Visemes) || len(low.PCM) != len(plain.PCM) {
		t.Error("another pitch moved the mouth")
	}
	spoken = voice.calls.Load()
	if say(389, Manner{Pitch: -2.02}); voice.calls.Load() != spoken {
		t.Error("nearly the same manner was spoken again")
	}
	if a, b := say(Announcer, Manner{}), say(Announcer, Manner{Age: 80, Pitch: 3}); !reflect.DeepEqual(a, b) {
		t.Error("the announcer grew old")
	}
}
