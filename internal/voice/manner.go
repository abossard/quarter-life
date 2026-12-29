package voice

import (
	"math"
	"math/rand/v2"
	"slices"
)

// Manner says how somebody speaks, on top of the voice that they have. The zero value changes nothing.
type Manner struct {
	// Pace is the speed: 1 is their own, 0.7 slow, 1.3 fast. 0 means 1.
	Pace float64
	// Pitch raises or lowers the voice, in semitones from -4 to 4.
	Pitch float64
	// Age is in years. A voice slows a little with age, drops a little and gets slightly rough. 0 leaves it as it is.
	Age float64
}

// delivery is a manner in the units of the synthesis. It is part of the key of the line cache, so it comes in steps
// that nobody hears: somebody whose age grows by the minute still finds the lines of a moment ago.
type delivery struct {
	speed float32 // on the speed of the member
	pitch float32 // semitones
	years float32 // 0 to 1, from the age at which voices begin to change to the oldest in the keep
}

const (
	settled, oldest = 40.0, 84.0 // years; oldest is where the age of the people in the keep ends

	ageSlows  = 0.13  // an old voice takes this much more time
	ageDrops  = 1.5   // semitones, for a high voice; a low one drops by a third of it
	ageJitter = 0.008 // how much one pulse of an old voice differs from the next in length, relative
	ageTremor = 0.05  // and in strength
	lowVoice  = 150.0 // Hz: between the middle of most men's voices and most women's
)

func (m Manner) delivery() delivery {
	within := func(v, lo, hi, step float64) float32 {
		if math.IsNaN(v) {
			return 0
		}
		return float32(math.Round(max(lo, min(hi, v))/step) * step)
	}
	pace := 1.0
	if m.Pace > 0 {
		pace = m.Pace
	}
	d := delivery{pitch: within(m.Pitch, -4, 4, 0.25)}
	if m.Age > 0 {
		d.years = within((m.Age-settled)/(oldest-settled), 0, 1, 0.1)
	}
	d.speed = within(within64(pace, 0.7, 1.3)*(1-ageSlows*float64(d.years)), 0.6, 1.3, 0.02)
	return d
}

func within64(v, lo, hi float64) float64 { return max(lo, min(hi, v)) }

// colour changes the pitch and the steadiness of a voice. It keeps the time: every sound stays where it was,
// so mouth shapes that were found before still fit.
func (d delivery) colour(x []float32, rate int, seed uint64) []float32 {
	if d.pitch == 0 && d.years == 0 {
		return x
	}
	p, ok := findPulses(x, rate)
	if !ok {
		return x
	}
	drop := ageDrops * float64(d.years)
	if float64(rate)/p.middle < lowVoice {
		drop /= 3
	}
	longer := math.Pow(2, (drop-float64(d.pitch))/12)
	// The same line by the same person always sounds the same.
	rng := rand.New(rand.NewPCG(seed, uint64(len(x))))
	uneven := func(amount float64) float64 {
		return 1 + amount*float64(d.years)*within64(rng.NormFloat64(), -2, 2)
	}
	return p.respace(x, func(period float64) (float64, float32) {
		return period * longer * uneven(ageJitter), float32(uneven(ageTremor))
	})
}

// pulses are the beats of the vocal cords in a recording.
type pulses struct {
	marks, periods []int
	middle         float64 // the middle period, in samples
	plain          int     // the distance of marks where there is no voice
}

func findPulses(x []float32, rate int) (pulses, bool) {
	p := pulses{plain: rate / 200}
	p.marks, p.periods = pitchMarks(x, rate)
	var voiced []int
	for _, n := range p.periods {
		if n > 0 {
			voiced = append(voiced, n)
		}
	}
	if len(voiced) < 8 {
		return p, false
	}
	slices.Sort(voiced)
	p.middle = float64(voiced[len(voiced)/2])
	return p, true
}

// respace puts the pulses of a voice at other distances, without a change of tempo or timbre (pitch-synchronous overlap
// and add). next gives the distance and the strength for a pulse that had a period.
func (p pulses) respace(x []float32, next func(period float64) (float64, float32)) []float32 {
	out := make([]float32, len(x))
	weight := make([]float32, len(x))
	m := 0
	for at := float64(p.marks[0]); at < float64(len(x)); {
		for m+1 < len(p.marks) && math.Abs(float64(p.marks[m+1])-at) <= math.Abs(float64(p.marks[m])-at) {
			m++
		}
		left, right := p.plain, p.plain
		if m > 0 {
			left = p.marks[m] - p.marks[m-1]
		}
		if m+1 < len(p.marks) {
			right = p.marks[m+1] - p.marks[m]
		}
		step, strength := float64(right), float32(1)
		if n := p.periods[m]; n > 0 {
			step, strength = next(float64(n))
		}
		to := int(at)
		for i := -left; i < right; i++ {
			from, dst := p.marks[m]+i, to+i
			if from < 0 || from >= len(x) || dst < 0 || dst >= len(x) {
				continue
			}
			span := right
			if i < 0 {
				span = left
			}
			w := float32(0.5 + 0.5*math.Cos(math.Pi*float64(i)/float64(span)))
			out[dst] += strength * w * x[from]
			weight[dst] += w
		}
		at += step
	}
	for i, w := range weight {
		if w > 0.05 {
			out[i] /= max(w, 0.5)
		} else {
			out[i] = x[i]
		}
	}
	return out
}
