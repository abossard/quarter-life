package voice

import "strings"

// Both models swallow a consonant or a weak vowel at the start of a line: "tests are green" becomes "s are green", and
// "approve" becomes "prove". In the middle of a line they speak clearly. So a short word goes in front of such a line, the
// run-up, and is cut off again.

// onset is the first sound of a line.
type onset int

const (
	onsetSafe onset = iota // or another sound that is safe at the start, like l
	onsetSoft              // m, n and a weak vowel: swallowed, and they may follow the run-up without a pause
	onsetHard              // swallowed, and there is always a pause in front
)

func onsetOf(said string) onset {
	for _, p := range phonemes(said) {
		switch {
		case strings.IndexByte("., ", p.code) >= 0:
		case p.code == 'm' || p.code == 'n' || isVowelCode(p.code) && !p.stress:
			return onsetSoft
		case isVowelCode(p.code) || strings.IndexByte("lrwy", p.code) >= 0:
			return onsetSafe
		default:
			return onsetHard
		}
	}
	return onsetSafe
}

// speak lets a model say a phrase from its first sound on.
func (k *sounds) speak(v synth, said string, speaker int, speed float32) ([]float32, int, error) {
	line, first := said, onsetOf(said)
	if k.british {
		line = respellAccent.Replace(said)
	}
	if first == onsetSafe {
		return v.speak(line, speaker, speed)
	}
	x, rate, err := v.speak(k.runUp+line, speaker, speed)
	if err != nil {
		return nil, 0, err
	}
	return k.cutRunUp(x, said, first, rate), rate, nil
}

// cutRunUp returns the audio from the end of the run-up on. said is the line without it.
func (k *sounds) cutRunUp(x []float32, said string, first onset, rate int) []float32 {
	fs := k.analyse(x, rate)
	if len(fs) == 0 {
		return x
	}
	segs := segments(k.phones(k.runUp + said))
	k.align(fs, segs)
	i := 1 // behind the silence at the start
	for segs[i].class != cSil {
		i++
	}
	// The aligner knows about where the run-up ends, but may take a short pause for a part of the sounds around it.
	// The place where the voice falls is better, if there is one.
	const shortest, near = 80 / hopMS, 100 / hopMS
	mark, cut, best := (segs[i].start+segs[i].end)/2, segs[i].start, len(fs)
	for _, t := range dips(fs) {
		if away := max(t-mark, mark-t); t > segs[1].start+shortest && away < best && (first == onsetHard || t > segs[i].start-near && t < segs[i].end+near) {
			cut, best = t, away
		}
	}
	return x[cut*rate*hopMS/1000:]
}

// dips lists the quietest frame of every place where the voice falls and rises again.
func dips(fs []frame) []int {
	const depth = 0.4 // log10
	var out []int
	low, top := 0, float32(-10)
	falling := false
	for t := range fs {
		e := fs[t][0]
		switch {
		case falling && e <= fs[low][0]:
			low = t
		case falling && e > fs[low][0]+depth:
			out = append(out, low)
			falling, top = false, e
		case !falling && e < top-depth:
			falling, low = true, t
		case !falling:
			top = max(top, e)
		}
	}
	return out
}
