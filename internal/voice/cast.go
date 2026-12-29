package voice

import "slices"

// member is a speaker with the speed that suits it. 1 is the pace of the crew.
type member struct {
	id    int
	speed float32
}

// Numbers up to 903 are speakers of the first voice model. Those of the second follow from accentBase, in the order
// of their own model.
const (
	speakers       = 904
	accentBase     = 1000
	accentSpeakers = 109
)

// The crew was chosen by measurement. Out went every voice that clips, hisses, booms, rushes, drags, changes from line
// to line or scores low in the DNSMOS quality models, and every voice that our own speech recognition gets words wrong of.
//
// Voices up to 903 come from all 904 American readers of LibriTTS-R. Those from 1000 on come from the 109 speakers of the
// VCTK corpus; its Americans stay out, there are enough of them. Some stay in with a mistake in ten lines or so because
// nobody else has their accent. A speed below 1 is common there: the model reads fast. Genders are as the speakers of the
// two corpora gave them.
//
// The order matters. The first ten of each gender have ten different accents, and after that the two models take turns.
// Within a model, each voice is the one that differs most from all before it (by speaker embedding). A change to these
// lists gives agents another voice.
var (
	women = []member{
		{389, 1.09}, {1091, 0.87}, {1017, 1.05}, {1085, 0.83}, {1042, 1.05}, {1080, 1.01}, {1046, 0.8}, {1088, 0.81},
		{1087, 0.87}, {1051, 0.88}, {430, 0.94}, {1089, 0.93}, {93, 0.97}, {1083, 1.05}, {75, 1}, {1063, 0.86},
		{274, 1.04}, {1000, 0.68}, {366, 1.03}, {1001, 0.81}, {85, 1.11}, {1103, 1}, {638, 1.1}, {1044, 0.92},
		{691, 0.99}, {1031, 1.05}, {370, 1.02}, {1030, 0.78}, {344, 1.09}, {1049, 0.95}, {593, 1.05}, {1066, 1},
		{639, 1.04}, {1100, 1.05}, {147, 1}, {1048, 0.76}, {661, 1.12}, {1035, 1}, {412, 1.01}, {1056, 0.75},
		{95, 1.01}, {1006, 0.97}, {871, 0.95}, {1086, 0.92}, {193, 0.98}, {1002, 0.87}, {267, 1.02}, {1054, 0.92},
		{103, 1.06}, {1090, 1.03}, {672, 1.09}, {1077, 0.85}, {0, 0.97}, {1011, 1.05}, {150, 1.05}, {1074, 1.05},
		{625, 1.08}, {651, 1.12}, {525, 1.04}, {403, 1.04}, {493, 0.99}, {832, 1.02}, {567, 1.04}, {579, 1.01},
		{872, 1.12}, {382, 1.03}, {347, 0.89}, {488, 1.01}, {40, 1.03}, {656, 1.12}, {290, 0.89}, {599, 1.05},
		{837, 1.06}, {665, 0.93}, {268, 0.98}, {282, 1.05}, {129, 0.94}, {650, 1}, {667, 0.92}, {239, 1.06},
	}
	men = []member{
		{772, 1.02}, {1020, 0.71}, {1010, 1.05}, {1009, 0.93}, {1061, 0.93}, {1032, 1.05}, {1092, 0.76}, {1025, 1.05},
		{1097, 1.05}, {1047, 1.04}, {342, 0.95}, {1004, 0.94}, {176, 0.92}, {1093, 1.05}, {124, 0.88}, {1019, 0.73},
		{789, 1.04}, {1028, 0.8}, {303, 0.99}, {1104, 1.01}, {629, 0.93}, {1023, 0.82}, {797, 0.98}, {1026, 0.93},
		{726, 0.98}, {1106, 1.05}, {460, 1.04}, {1105, 0.62}, {132, 0.95}, {1102, 0.83}, {824, 0.98}, {1060, 0.7},
		{620, 1}, {1064, 0.76}, {569, 0.99}, {1076, 0.78}, {609, 1.11}, {1062, 0.89}, {784, 1.05}, {1082, 0.93},
		{186, 1.12}, {1084, 0.88}, {385, 1}, {1081, 0.9}, {543, 0.99}, {1016, 0.97}, {490, 1.06}, {1095, 1},
		{272, 0.95}, {1098, 0.83}, {666, 1.06}, {1007, 0.9}, {720, 1.02}, {1079, 0.8}, {123, 1.05}, {642, 1.07},
		{522, 1.02}, {591, 0.95}, {357, 1.05}, {183, 1}, {859, 1.05}, {152, 1.03}, {320, 0.92}, {417, 1.07},
		{637, 0.9}, {808, 1.09}, {431, 1.07}, {851, 0.91}, {278, 1}, {204, 0.96}, {82, 1.12}, {752, 0.96},
		{594, 0.98}, {136, 0.98}, {542, 0.94}, {734, 1.12}, {696, 1.07}, {291, 1.02}, {847, 0.94},
	}
)

// accentGroups says where the voices from accentBase on are from, as VCTK lists them. It has one word for all of England; the
// three here go by the town that it names. The French speaker is there with her country only. The accents are milder than
// those of the people themselves: the model reads every line with the sounds of the south of England, and what is left is
// what it learned about each speaker.
var accentGroups = map[string][]int{
	"Australian":       {1025},
	"Canadian":         {1083, 1049, 1047, 1105},
	"French":           {1063},
	"Indian":           {1087, 1092, 1026},
	"Irish":            {1046, 1030, 1056, 1097, 1106},
	"Midlands English": {1089, 1004, 1104},
	"New Zealand":      {1042},
	"Northern English": {1091, 1001, 1048, 1054, 1077, 1074, 1009, 1023, 1064, 1082},
	"Northern Irish":   {1017, 1044, 1006, 1061, 1028},
	"Scottish":         {1080, 1103, 1100, 1002, 1020, 1093, 1102, 1062, 1084, 1016, 1098, 1007, 1079},
	"South African":    {1051, 1031, 1035, 1032},
	"Southern English": {1085, 1000, 1066, 1086, 1090, 1011, 1010, 1019, 1060, 1076, 1081, 1095},
	"Welsh":            {1088},
}

// Accent names the accent of a voice of the cast, like "Scottish". It is empty for the announcer and for other numbers.
func Accent(voice int) string {
	for name, ids := range accentGroups {
		if slices.Contains(ids, voice) {
			return name
		}
	}
	for _, crew := range [][]member{women, men} {
		if voice < accentBase && slices.ContainsFunc(crew, func(m member) bool { return m.id == voice }) {
			return "American"
		}
	}
	return ""
}

// announcer is a low, even voice, slowed down. announce does the rest.
var announcer = member{64, 0.88}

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
	switch {
	case voice >= 0 && voice < speakers:
		return member{voice, 1}
	case voice >= accentBase && voice < accentBase+accentSpeakers:
		return member{voice, 0.9} // the usual speed of that model
	}
	n := uint(voice) % uint(len(women)+len(men))
	if n < uint(len(women)) {
		return women[n]
	}
	return men[n-uint(len(women))]
}

// Voices lists the chosen speakers of a gender, "f" or "m"; anything else gives both. The first ones differ most
// from each other, so a castle that hands them out in this order has the most distinct voices and the most accents.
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
