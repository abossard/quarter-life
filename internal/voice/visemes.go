package voice

// Mouth shapes, in the order that the protocol names them.
const (
	shapeSil = iota
	shapePP
	shapeFF
	shapeTH
	shapeDD
	shapeKK
	shapeCH
	shapeSS
	shapeNN
	shapeRR
	shapeAA
	shapeE
	shapeI
	shapeO
	shapeU
)

// classShape is the mouth shape of an acoustic class.
var classShape = [classes]int{
	cSil: shapeSil, cPB: shapePP, cM: shapePP, cF: shapeFF, cTH: shapeTH, cTD: shapeDD, cN: shapeNN, cL: shapeNN,
	cKG: shapeKK, cNG: shapeKK, cCH: shapeCH, cS: shapeSS, cR: shapeRR, cW: shapeU, cY: shapeI, cH: shapeAA,
	cA: shapeAA, cAH: shapeAA, cE: shapeE, cI: shapeI, cO: shapeO, cU: shapeU,
}

const (
	quietLevel = -3.2 // below this, in units of 10 dB under the loud parts, nothing is heard
	minSilence = 7    // frames: a shorter gap is a stop consonant or a breath between sounds
	minShape   = 3    // frames: a shorter shape cannot be seen, so its neighbour takes over
	minClosure = 5    // frames: lips that touch for less look like a twitch
)

// visemes gives the mouth shapes for a line that was spoken as pcm. text is the respelled line.
func (k *sounds) visemes(text string, pcm []float32, rate int) []Viseme {
	fs := k.analyse(pcm, rate)
	if len(fs) == 0 {
		return []Viseme{{}}
	}
	segs := segments(k.phones(text))
	k.align(fs, segs)

	shape := make([]int8, len(fs))
	weight := make([]float32, len(fs))
	for i, s := range segs {
		sh := classShape[s.class]
		if s.class == cH && i+1 < len(segs) {
			sh = classShape[segs[i+1].class] // an h has the shape of the vowel that follows
		}
		for t := s.start; t < s.end; t++ {
			shape[t], weight[t] = int8(sh), opening(s, sh, fs[t][0])
		}
	}
	silence(fs, shape)
	closeLips(segs, shape)
	return pack(shape, weight, len(pcm)*1000/rate)
}

// opening says how far a shape goes: loud and stressed vowels open wide, a schwa hardly does.
func opening(s segment, shape int, level float32) float32 {
	switch {
	case shape == shapeSil:
		return 0
	case shape == shapePP:
		return 1
	case shape == shapeFF:
		return 0.9
	}
	loud := clampf(1+level/2.5, 0, 1)
	if s.class < cH {
		return 0.45 + 0.35*loud
	}
	w := 0.35 + 0.65*loud
	switch {
	case s.class == cH:
		w *= 0.6
	case s.class == cAH && !s.stress:
		w *= 0.65
	case !s.stress:
		w *= 0.85
	}
	return w
}

// silence closes the mouth wherever nothing is heard for a while, whatever the aligner thinks.
func silence(fs []frame, shape []int8) {
	for t := 0; t < len(fs); {
		if fs[t][0] >= quietLevel {
			t++
			continue
		}
		end := t
		for end < len(fs) && fs[end][0] < quietLevel {
			end++
		}
		if end-t >= minSilence || t == 0 || end == len(fs) {
			for i := t; i < end; i++ {
				shape[i] = shapeSil
			}
		}
		t = end
	}
}

// closeLips makes sure that every p, b and m is seen: the lips stay shut long enough for a frame or two of the game.
func closeLips(segs []segment, shape []int8) {
	for _, s := range segs {
		if s.class != cPB && s.class != cM {
			continue
		}
		start, end := s.start, s.end
		for end-start < minClosure && (start > 0 || end < len(shape)) {
			if start > 0 { // the lips shut before the sound
				start--
			}
			if end-start < minClosure && end < len(shape) {
				end++
			}
		}
		for t := start; t < end; t++ {
			if shape[t] != shapeSil {
				shape[t] = shapePP
			}
		}
	}
}

// pack joins frames of one shape and drops shapes that are too short to see. The last entry shuts the mouth.
func pack(shape []int8, weight []float32, ms int) []Viseme {
	type run struct {
		shape      int8
		start, end int
	}
	var runs []run
	for t, s := range shape {
		if n := len(runs); n > 0 && runs[n-1].shape == s {
			runs[n-1].end = t + 1
			continue
		}
		runs = append(runs, run{s, t, t + 1})
	}
	kept := runs[:0]
	for _, r := range runs {
		n := len(kept)
		switch {
		case n > 0 && kept[n-1].shape == r.shape:
			kept[n-1].end = r.end
		case n > 0 && r.end-r.start < minShape && r.shape != shapePP && r.shape != shapeSil:
			kept[n-1].end = r.end
		case n > 0 && kept[n-1].end-kept[n-1].start < minShape && kept[n-1].shape != shapePP && kept[n-1].shape != shapeSil:
			kept[n-1].shape, kept[n-1].end = r.shape, r.end
		default:
			kept = append(kept, r)
		}
	}
	out := make([]Viseme, 0, len(kept)+1)
	for _, r := range kept {
		if n := len(out); n > 0 && out[n-1].Shape == int(r.shape) {
			continue
		}
		var w float32
		for t := r.start; t < r.end; t++ {
			w = max(w, weight[t])
		}
		switch r.shape {
		case shapeSil:
			w = 0
		case shapePP:
			w = 1
		}
		out = append(out, Viseme{MS: r.start * hopMS, Shape: int(r.shape), Weight: float64(int(w*100+0.5)) / 100})
	}
	if last := out[len(out)-1]; last.Shape != shapeSil && last.MS < ms {
		out = append(out, Viseme{MS: ms})
	}
	return out
}
