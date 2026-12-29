package voice

import "math"

// resample converts between sample rates with a windowed sinc, so that nothing folds back into the voice band.
func resample(x []float32, from, to int) []float32 {
	if from == to || len(x) == 0 {
		return x
	}
	ratio := float64(from) / float64(to)
	cut := math.Min(1, 1/ratio) * 0.95 // of the lower Nyquist frequency
	const lobes = 12
	reach := lobes / cut
	// The kernel is tabulated: 256 steps between two input samples are finer than 16 bits.
	const steps = 256
	table := make([]float32, int(reach*steps)+2)
	for i := range table {
		d := float64(i) / steps
		w := 0.5 + 0.5*math.Cos(math.Pi*math.Min(1, d/reach))
		s := 1.0
		if d > 0 {
			s = math.Sin(math.Pi*d*cut) / (math.Pi * d * cut)
		}
		table[i] = float32(s * w * cut)
	}
	out := make([]float32, int(float64(len(x))/ratio))
	for i := range out {
		at := float64(i) * ratio
		lo, hi := max(0, int(math.Ceil(at-reach))), min(len(x)-1, int(at+reach))
		var sum float32
		for j := lo; j <= hi; j++ {
			sum += x[j] * table[int(math.Abs(at-float64(j))*steps+0.5)]
		}
		out[i] = sum
	}
	return out
}

// highPass removes offset and rumble below hz.
func highPass(x []float32, rate int, hz float64) []float32 {
	w := 2 * math.Pi * hz / float64(rate)
	sin, cos := math.Sincos(w)
	alpha := sin / math.Sqrt2
	a0 := 1 + alpha
	b0, b1 := (1+cos)/2/a0, -(1+cos)/a0
	a1, a2 := -2*cos/a0, (1-alpha)/a0
	var x1, x2, y1, y2 float64
	out := make([]float32, len(x))
	for i, v := range x {
		in := float64(v)
		y := b0*in + b1*x1 + b0*x2 - a1*y1 - a2*y2
		x2, x1, y2, y1 = x1, in, y1, y
		out[i] = float32(y)
	}
	return out
}

func rms(x []float32) float64 {
	var e float64
	for _, v := range x {
		e += float64(v) * float64(v)
	}
	return math.Sqrt(e / float64(max(1, len(x))))
}

// loudRMS is the level of the loud fifth of the audio, which is the voice and not the pauses.
func loudRMS(x []float32, rate int) float64 {
	hop := max(1, rate/50)
	var hist [120]int // dB below full scale
	var power [120]float64
	n := 0
	for i := 0; i+hop <= len(x); i += hop {
		var e float64
		for _, v := range x[i : i+hop] {
			e += float64(v) * float64(v)
		}
		e /= float64(hop)
		db := int(min(119, max(0, -10*math.Log10(e+1e-12))))
		hist[db]++
		power[db] += e
		n++
	}
	left := max(1, n/5)
	var sum float64
	count := 0
	for db := 0; db < len(hist) && count < left; db++ {
		sum += power[db]
		count += hist[db]
	}
	if count == 0 {
		return 0
	}
	return math.Sqrt(sum / float64(count))
}

// trimSilence cuts the quiet ends off and fades what is left, so that lines join without a click.
// quiet is the level of the silence, as a share of the voice.
func trimSilence(x []float32, rate int, quiet float64) []float32 {
	hop := max(1, rate/100)
	limit := math.Max(loudRMS(x, rate)*quiet, 1e-4)
	first, last := len(x), 0
	for i := 0; i < len(x); i += hop {
		end := min(i+hop, len(x))
		if rms(x[i:end]) > limit {
			first = min(first, i)
			last = end
		}
	}
	if first >= last {
		return x
	}
	first = max(0, first-leadIn*rate/1000)
	last = min(len(x), last+leadOut*rate/1000)
	out := append([]float32(nil), x[first:last]...)
	fade := min(rate*8/1000, len(out)/2)
	for i := range fade {
		g := float32(i) / float32(fade)
		out[i] *= g
		out[len(out)-1-i] *= g
	}
	return out
}

// shortenPauses cuts the silences in a line down to most ms.
func shortenPauses(x []float32, rate int, quiet float64, most int) []float32 {
	hop := max(1, rate/100)
	limit := loudRMS(x, rate) * quiet
	keep := most * rate / 1000
	out := make([]float32, 0, len(x))
	silent := 0 // samples of silence at the end of what was read
	flush := func(end int) {
		pause := x[end-silent : end]
		if silent > keep {
			out = append(out, pause[:keep/2]...)
			pause = pause[silent-(keep-keep/2):]
		}
		out = append(out, pause...)
		silent = 0
	}
	for i := 0; i < len(x); i += hop {
		end := min(i+hop, len(x))
		if rms(x[i:end]) <= limit {
			silent += end - i
			continue
		}
		flush(i)
		out = append(out, x[i:end]...)
	}
	flush(len(x))
	return out
}

// speechLevel is the loudness that every voice is brought to: about 18 dB below full scale.
const speechLevel = 0.13

// finish evens the loudness out, rounds the peaks off and makes 16-bit samples.
func finish(x []float32, rate int) []int16 {
	gain := float32(1)
	if l := loudRMS(x, rate); l > 0 {
		gain = clampf(float32(speechLevel/l), 0.1, 6)
	}
	out := make([]int16, len(x))
	const knee, room = 0.75, 0.2
	for i, v := range x {
		v *= gain
		if a := float32(math.Abs(float64(v))); a > knee {
			a = knee + room*float32(math.Tanh(float64((a-knee)/room)))
			v = float32(math.Copysign(float64(a), float64(v)))
		}
		out[i] = int16(math.Round(float64(v) * 32767))
	}
	return out
}
