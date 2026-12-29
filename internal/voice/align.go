package voice

import (
	"math"
	"math/bits"
)

// The aligner finds when each sound of a line is spoken. The voice model gives no timing, so the
// known sequence of sounds is fitted to the audio: every sound class has a typical spectrum and a
// typical length (see acoustics.go), and dynamic programming picks the cheapest cut.

// hopMS is the length of one analysis frame.
const hopMS = 10

// bandEdges split the spectrum, in Hz: voicing, first formant, second formant (two bands), hiss (two bands).
var bandEdges = [...]float64{70, 300, 800, 1500, 2500, 4500, 8000}

// dims is the size of a frame: the level, the shape of the spectrum in each band and the change of the level.
const dims = len(bandEdges) + 1

type frame [dims]float32

// class is an acoustic class of sounds. Several phones that look and sound alike share one.
type class uint8

const (
	cSil class = iota
	cPB
	cM
	cF
	cTH
	cTD
	cN
	cL
	cKG
	cNG
	cCH
	cS
	cR
	cW
	cY
	cH
	cA
	cAH
	cE
	cI
	cO
	cU
	classes
)

// acoustic holds the measured mean and spread of a class. Lengths are the logarithm of a number of frames.
type acoustic struct {
	mean, dev      frame
	length, spread float32
}

// sounds is what the aligner knows about the speakers of a voice model.
type sounds struct {
	average [len(bandEdges) - 1]float32 // the mean spectrum of a speaking voice in log10 per band
	stress  float32                     // how much longer a stressed vowel is, on the log scale
	class   [classes]acoustic
	quiet   float64 // the level of its silence, as a share of the voice: some of the room is in it
	runUp   string  // a word that the model may speak in front of a line, one that is easy to cut off
	british bool    // the model reads its lines the southern English way
}

// segment is one sound of a line, in frames once aligned.
type segment struct {
	class      class
	stress     bool
	pause      byte // for silence: which kind of pause it is
	start, end int
}

// phoneClass expands a phone into its classes. Diphthongs move the mouth, so they are two.
var phoneClass = map[byte][]class{
	'p': {cPB}, 'b': {cPB}, 'm': {cM}, 'f': {cF}, 'v': {cF}, '0': {cTH}, '9': {cTH}, 't': {cTD}, 'd': {cTD}, 'n': {cN}, 'l': {cL},
	'g': {cNG}, 'k': {cKG}, 'G': {cKG}, 'h': {cH}, 'c': {cCH}, 'j': {cCH}, 'S': {cCH}, 'Z': {cCH}, 's': {cS}, 'z': {cS}, 'r': {cR},
	'w': {cW}, 'y': {cY}, 'A': {cA}, '@': {cA}, '^': {cAH}, 'x': {cAH}, 'O': {cO}, 'W': {cA, cU}, 'a': {cA, cI}, 'E': {cE}, 'R': {cR},
	'e': {cE, cI}, 'i': {cI}, 'Y': {cI}, 'o': {cO, cU}, 'X': {cO, cI}, 'u': {cU}, 'U': {cU},
}

func segments(ps []phone) []segment {
	var out []segment
	for _, p := range ps {
		if p.code == pauseLong || p.code == pauseShort || p.code == pauseWord {
			out = append(out, segment{class: cSil, pause: p.code})
			continue
		}
		for _, c := range phoneClass[p.code] {
			out = append(out, segment{class: c, stress: p.stress})
		}
	}
	return out
}

// analyse turns audio into frames. The level is relative to the loud parts of the line, in units of 10 dB.
func (k *sounds) analyse(pcm []float32, rate int) []frame {
	hop := rate * hopMS / 1000
	if hop == 0 || len(pcm) < hop {
		return nil
	}
	size := 1 << bits.Len(uint(rate*23/1000)) // about 23 to 32 ms
	window := make([]float64, size)
	for i := range window {
		window[i] = 0.5 - 0.5*math.Cos(2*math.Pi*float64(i)/float64(size))
	}
	fft := newFFT(size)
	bandOf := make([]int, size/2)
	for k := range bandOf {
		bandOf[k] = -1
		hz := float64(k) * float64(rate) / float64(size)
		for b := range len(bandEdges) - 1 {
			if hz >= bandEdges[b] && hz < bandEdges[b+1] {
				bandOf[k] = b
			}
		}
	}
	n := len(pcm) / hop
	out := make([]frame, n)
	buf := make([]complex128, size)
	const floor = 1e-9
	for t := range out {
		at := t*hop + hop/2 - size/2
		for i := range buf {
			v := 0.0
			if j := at + i; j >= 0 && j < len(pcm) {
				v = float64(pcm[j])
			}
			buf[i] = complex(v*window[i], 0)
		}
		fft.run(buf)
		var bands [len(bandEdges) - 1]float64
		total := floor
		for k, b := range bandOf {
			if b >= 0 {
				e := (real(buf[k])*real(buf[k]) + imag(buf[k])*imag(buf[k])) / float64(size*size) * 4
				bands[b] += e
				total += e
			}
		}
		out[t][0] = float32(math.Log10(total))
		for b, e := range bands {
			out[t][1+b] = float32(math.Log10((e + floor) / total))
		}
	}

	// The loud level is the reference, so that a quiet voice looks like a loud one.
	top := loudLevel(out)
	for t := range out {
		out[t][0] -= top
	}
	// The average spectrum of the speaker goes too; on a short line it leans on the general average.
	const lean = 50
	mean := k.average
	for b := range mean {
		mean[b] *= lean
	}
	count := float32(lean)
	for t := range out {
		if out[t][0] > -2.5 {
			for b := range mean {
				mean[b] += out[t][1+b]
			}
			count++
		}
	}
	for t := range out {
		for b := range mean {
			out[t][1+b] -= mean[b] / count
		}
		before, after := out[max(t-2, 0)][0], out[min(t+2, n-1)][0]
		out[t][dims-1] = clampf(after, -5, 1) - clampf(before, -5, 1)
	}
	for t := range out {
		out[t][0] = max(out[t][0], -5)
	}
	return out
}

// loudLevel is the level that one frame in ten exceeds.
func loudLevel(fs []frame) float32 {
	var hist [128]int
	for _, f := range fs {
		hist[int(clampf((f[0]+10)*10, 0, 127))]++
	}
	left := len(fs) / 10
	for i := len(hist) - 1; i >= 0; i-- {
		if left -= hist[i]; left < 0 {
			return float32(i)/10 - 10
		}
	}
	return -10
}

func clampf(v, lo, hi float32) float32 { return max(lo, min(hi, v)) }

const (
	// emitWeight tames the evidence of neighbouring frames, which is not independent.
	emitWeight = 0.35
	infinite   = 1e18
)

// maxFrames bounds the length of one sound.
func maxFrames(c class) int {
	if c >= cA {
		return 45
	}
	return 24
}

// align sets start and end of every segment. Together they cover all frames.
func (k *sounds) align(fs []frame, segs []segment) {
	T, J := len(fs), len(segs)
	if T == 0 || J == 0 {
		return
	}
	// Prefix sums of the cost of each class.
	var sums [classes][]float32
	for _, s := range segs {
		if sums[s.class] != nil {
			continue
		}
		a := &k.class[s.class]
		sum := make([]float32, T+1)
		for t := range fs {
			var cost float32
			for d := range dims {
				z := (fs[t][d] - a.mean[d]) / a.dev[d]
				cost += 0.5*min(z*z, 16) + logf(a.dev[d])
			}
			sum[t+1] = sum[t] + emitWeight*cost
		}
		sums[s.class] = sum
	}

	// The tempo of the speaker scales every typical length.
	voiced, typical := 0, float64(0)
	for _, f := range fs {
		if f[0] > -3 {
			voiced++
		}
	}
	for _, s := range segs {
		if s.class != cSil {
			typical += math.Exp(float64(k.meanLength(s)))
		}
	}
	tempo := float32(0)
	if typical > 0 && voiced > 0 {
		tempo = clampf(float32(math.Log(float64(voiced)/typical)), -0.7, 0.7)
	}

	prev := make([]float32, T+1)
	next := make([]float32, T+1)
	for t := 1; t <= T; t++ {
		prev[t] = infinite
	}
	back := make([]int32, J*(T+1)) // where segment j starts if it ends at t
	for j, s := range segs {
		sum := sums[s.class]
		row := back[j*(T+1) : (j+1)*(T+1)]
		if s.class == cSil {
			// A pause may be skipped, but if it is there it is at least 3 frames long.
			enter, skip := pauseCosts(s.pause, j == 0 || j == J-1)
			stay, from := float32(infinite), 0
			for t := range next {
				next[t], row[t] = prev[t]+skip, int32(t)
				if t >= 3 {
					if c := prev[t-3] - sum[t-3] + enter; c < stay {
						stay, from = c, t-3
					}
					if c := stay + sum[t]; c < next[t] {
						next[t], row[t] = c, int32(from)
					}
				}
			}
			prev, next = next, prev
			continue
		}
		limit := maxFrames(s.class)
		var lengthCost [64]float32
		mean, spread := k.meanLength(s)+tempo, k.class[s.class].spread
		for d := 1; d <= limit; d++ {
			z := (logf(float32(d)) - mean) / spread
			lengthCost[d] = 0.5 * z * z
		}
		next[0] = infinite
		for t := 1; t <= T; t++ {
			best, from := float32(infinite), 0
			for d := 1; d <= min(limit, t); d++ {
				if c := prev[t-d] - sum[t-d] + lengthCost[d]; c < best {
					best, from = c, t-d
				}
			}
			next[t], row[t] = best+sum[t], int32(from)
		}
		prev, next = next, prev
	}
	if prev[T] >= infinite/2 {
		k.spreadEvenly(T, segs) // more sounds than frames, or a very long tail
		return
	}
	end := T
	for j := J - 1; j >= 0; j-- {
		segs[j].end = end
		end = int(back[j*(T+1)+end])
		segs[j].start = end
	}
}

func (k *sounds) meanLength(s segment) float32 {
	l := k.class[s.class].length
	if s.stress && s.class >= cA {
		l += k.stress
	}
	return l
}

// pauseCosts says how surprising it is that a pause is there, or that it is not.
func pauseCosts(kind byte, edge bool) (enter, skip float32) {
	switch {
	case edge:
		return 0, 0.5
	case kind == pauseLong:
		return 0, 6
	case kind == pauseShort:
		return 1, 1.5
	}
	return 7, 0
}

func (k *sounds) spreadEvenly(T int, segs []segment) {
	total, at := float32(0), float32(0)
	for _, s := range segs {
		total += float32(math.Exp(float64(k.meanLength(s))))
	}
	for i := range segs {
		segs[i].start = int(at / total * float32(T))
		at += float32(math.Exp(float64(k.meanLength(segs[i]))))
		segs[i].end = int(at / total * float32(T))
	}
	segs[len(segs)-1].end = T
}

func logf(v float32) float32 { return float32(math.Log(float64(v))) }

// fft is a plain radix-2 transform with its tables.
type fft struct {
	rev     []int
	twiddle []complex128
}

func newFFT(n int) *fft {
	f := &fft{rev: make([]int, n), twiddle: make([]complex128, n/2)}
	shift := 64 - bits.TrailingZeros(uint(n))
	for i := range f.rev {
		f.rev[i] = int(bits.Reverse64(uint64(i)) >> shift)
	}
	for i := range f.twiddle {
		s, c := math.Sincos(-2 * math.Pi * float64(i) / float64(n))
		f.twiddle[i] = complex(c, s)
	}
	return f
}

func (f *fft) run(x []complex128) {
	for i, j := range f.rev {
		if i < j {
			x[i], x[j] = x[j], x[i]
		}
	}
	for size := 2; size <= len(x); size *= 2 {
		step := len(x) / size
		for lo := 0; lo < len(x); lo += size {
			for k := range size / 2 {
				a, b := x[lo+k], x[lo+k+size/2]*f.twiddle[k*step]
				x[lo+k], x[lo+k+size/2] = a+b, a-b
			}
		}
	}
}
