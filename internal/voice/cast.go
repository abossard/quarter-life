package voice

import "slices"

// member is a speaker of the Piper model with the speed that suits it. 1 is the pace of the crew.
type member struct {
	id    int
	speed float32
}

// The crew was chosen by measurement from all 904 speakers. Each spoke three lines; out went every voice that clips,
// hisses, booms, rushes, drags, changes from line to line or scores low in the DNSMOS quality models, and every
// voice that our own speech recognition got a word wrong of. The genders are those that LibriTTS-R lists for its readers.
//
// The order matters: each voice is the one that differs most from all before it (by speaker embedding), so the
// first ten sound least alike. A change to these lists gives agents another voice.
var (
	women = []member{
		{389, 1.09}, {430, 0.94}, {93, 0.97}, {75, 1}, {274, 1.04}, {366, 1.03}, {85, 1.11}, {638, 1.1},
		{691, 0.99}, {370, 1.02}, {344, 1.09}, {593, 1.05}, {639, 1.04}, {147, 1}, {661, 1.12}, {412, 1.01},
		{95, 1.01}, {871, 0.95}, {193, 0.98}, {267, 1.02}, {103, 1.06}, {672, 1.09}, {0, 0.97}, {150, 1.05},
		{625, 1.08}, {651, 1.12}, {525, 1.04}, {403, 1.04}, {493, 0.99}, {832, 1.02}, {567, 1.04}, {579, 1.01},
		{872, 1.12}, {382, 1.03}, {347, 0.89}, {488, 1.01}, {40, 1.03}, {656, 1.12}, {290, 0.89}, {599, 1.05},
		{837, 1.06}, {665, 0.93}, {268, 0.98}, {282, 1.05}, {129, 0.94}, {650, 1}, {667, 0.92}, {239, 1.06},
	}
	men = []member{
		{772, 1.02}, {342, 0.95}, {176, 0.92}, {124, 0.88}, {789, 1.04}, {303, 0.99}, {629, 0.93}, {797, 0.98},
		{726, 0.98}, {460, 1.04}, {132, 0.95}, {824, 0.98}, {620, 1}, {569, 0.99}, {609, 1.11}, {784, 1.05},
		{186, 1.12}, {385, 1}, {543, 0.99}, {490, 1.06}, {272, 0.95}, {666, 1.06}, {720, 1.02}, {123, 1.05},
		{642, 1.07}, {522, 1.02}, {591, 0.95}, {357, 1.05}, {183, 1}, {859, 1.05}, {152, 1.03}, {320, 0.92},
		{417, 1.07}, {637, 0.9}, {808, 1.09}, {431, 1.07}, {851, 0.91}, {278, 1}, {204, 0.96}, {82, 1.12},
		{752, 0.96}, {594, 0.98}, {136, 0.98}, {542, 0.94}, {734, 1.12}, {696, 1.07}, {291, 1.02}, {847, 0.94},
	}
)

// announcer is a low, even voice, slowed down. announce does the rest.
var announcer = member{64, 0.88}

// speakers is the number of voices in the model.
const speakers = 904

// memberOf finds the speaker for a voice number. Every number speaks: one that the model does not have gets a voice of the crew.
func memberOf(voice int) member {
	if voice == Announcer {
		return announcer
	}
	for _, crew := range [][]member{women, men} {
		if i := slices.IndexFunc(crew, func(m member) bool { return m.id == voice }); i >= 0 {
			return crew[i]
		}
	}
	if voice >= 0 && voice < speakers {
		return member{voice, 1}
	}
	n := uint(voice) % uint(len(women)+len(men))
	if n < uint(len(women)) {
		return women[n]
	}
	return men[n-uint(len(women))]
}

// Voices lists the chosen speakers of a gender, "f" or "m"; anything else gives both. The first ones differ most
// from each other, so a castle that hands them out in this order has the most distinct voices.
func Voices(gender string) []int {
	var out []int
	if gender != "m" {
		for _, m := range women {
			out = append(out, m.id)
		}
	}
	if gender != "f" {
		for _, m := range men {
			out = append(out, m.id)
		}
	}
	return out
}

// PickVoice gives a stable speaker number for a seed. gender is "f" or "m"; anything else picks from both.
func PickVoice(gender string, seed uint64) int {
	ids := Voices(gender)
	return ids[seed%uint64(len(ids))]
}
