package voice

import (
	"math"
	"slices"
)

// The announcer is a calm human voice whose melody is pressed towards one note. The words stay clear, but
// something is off about her. The loudspeaker itself is the business of the game's audio.

// melody is how much of the rise and fall of the pitch is left: 1 is a person, 0 a machine.
const melody = 0.3

// announce flattens the pitch without a change of tempo or timbre (pitch-synchronous overlap and add).
func announce(x []float32, rate int) []float32 {
	marks, periods := pitchMarks(x, rate)
	var voiced []float64
	for _, p := range periods {
		if p > 0 {
			voiced = append(voiced, float64(p))
		}
	}
	if len(voiced) < 8 {
		return x
	}
	slices.Sort(voiced)
	middle := voiced[len(voiced)/2]

	out := make([]float32, len(x))
	weight := make([]float32, len(x))
	m := 0
	for at := float64(marks[0]); at < float64(len(x)); {
		for m+1 < len(marks) && math.Abs(float64(marks[m+1])-at) <= math.Abs(float64(marks[m])-at) {
			m++
		}
		left, right := rate/200, rate/200
		if m > 0 {
			left = marks[m] - marks[m-1]
		}
		if m+1 < len(marks) {
			right = marks[m+1] - marks[m]
		}
		to := int(at)
		for i := -left; i < right; i++ {
			from, dst := marks[m]+i, to+i
			if from < 0 || from >= len(x) || dst < 0 || dst >= len(x) {
				continue
			}
			span := right
			if i < 0 {
				span = left
			}
			w := float32(0.5 + 0.5*math.Cos(math.Pi*float64(i)/float64(span)))
			out[dst] += w * x[from]
			weight[dst] += w
		}
		if p := periods[m]; p > 0 {
			at += middle * math.Pow(float64(p)/middle, melody)
		} else {
			at += float64(right)
		}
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

// pitchMarks finds the pulses of the voice. The period is 0 where there is no pitch; marks then are 5 ms apart.
func pitchMarks(x []float32, rate int) (marks, periods []int) {
	hop := rate / 100
	track := pitchTrack(x, rate, hop)
	plain := rate / 200
	at := 0
	for at < len(x) {
		t := min(at/hop, len(track)-1)
		p := 0
		if t >= 0 {
			p = track[t]
		}
		if p == 0 {
			marks, periods = append(marks, at), append(periods, 0)
			at += plain
			continue
		}
		if len(periods) == 0 || periods[len(periods)-1] == 0 { // the voice sets in: start on a peak
			best := at
			for i := at; i < min(at+p, len(x)); i++ {
				if x[i] > x[best] {
					best = i
				}
			}
			at = best
		}
		// The next pulse is where the wave repeats best.
		step, score := p, math.Inf(-1)
		for d := p * 3 / 4; d <= p*5/4; d++ {
			if s := similarity(x, at, at+d, p); s > score {
				step, score = d, s
			}
		}
		marks, periods = append(marks, at), append(periods, step)
		at += step
	}
	if len(marks) == 0 {
		marks, periods = []int{0}, []int{0}
	}
	return marks, periods
}

// similarity is the normalized correlation of the n samples around a and b.
func similarity(x []float32, a, b, n int) float64 {
	a, b = a-n/2, b-n/2
	if a < 0 || b < 0 || a+n > len(x) || b+n > len(x) {
		return -1
	}
	var ab, aa, bb float64
	for i := range n {
		u, v := float64(x[a+i]), float64(x[b+i])
		ab += u * v
		aa += u * u
		bb += v * v
	}
	return ab / (math.Sqrt(aa*bb) + 1e-9)
}

// pitchTrack gives the period of the voice in samples for each hop, or 0.
func pitchTrack(x []float32, rate, hop int) []int {
	shortest, longest := rate/380, rate/75
	quiet := loudRMS(x, rate) * 0.06
	raw := make([]int, len(x)/hop)
	scores := make([]float64, longest+1)
	for t := range raw {
		at := t*hop + hop/2
		if a, b := max(0, at-hop), min(len(x), at+hop); rms(x[a:b]) < quiet {
			continue
		}
		best := 0.0
		for lag := shortest; lag <= longest; lag++ {
			scores[lag] = similarity(x, at-lag/2, at-lag/2+lag, rate/45)
			best = max(best, scores[lag])
		}
		if best < 0.6 {
			continue
		}
		for lag := shortest + 1; lag < longest; lag++ { // the first good peak, not one an octave below
			if scores[lag] > 0.9*best && scores[lag] >= scores[lag-1] && scores[lag] >= scores[lag+1] {
				raw[t] = lag
				break
			}
		}
	}
	// A median over 50 ms removes jumps.
	out := make([]int, len(raw))
	for t := range raw {
		if raw[t] == 0 {
			continue
		}
		var near []int
		for i := max(0, t-2); i <= min(len(raw)-1, t+2); i++ {
			if raw[i] > 0 {
				near = append(near, raw[i])
			}
		}
		slices.Sort(near)
		out[t] = near[len(near)/2]
	}
	return out
}
