extends RefCounted
## A voice made of nothing: a small formant synthesiser that says any text in no language at all, with the mouth shapes
## that go with it. It stands in for the speech engine in fixtures, and its timing moves the lips when voices are off.
##
## Everything is static and touches no node, so say() can run on a worker thread.

const RATE := 12000
enum { SIL, PP, FF, TH, DD, KK, CH, SS, NN, RR, AA, E, I, O, U }

## Two letters that make one sound come first.
const SOUNDS := {"th": [TH], "sh": [CH], "ch": [CH], "ph": [FF], "ck": [KK], "ng": [NN, KK], "qu": [KK, U], "wh": [U], "ee": [I], "ea": [I], "oo": [U], "ou": [AA, U], "ow": [O, U],
	"ai": [E, I], "ay": [E, I], "oa": [O], "ie": [AA, I], "er": [RR], "au": [O], "a": [AA], "e": [E], "i": [I], "o": [O], "u": [U], "b": [PP], "p": [PP], "m": [PP],
	"f": [FF], "v": [FF], "t": [DD], "d": [DD], "k": [KK], "g": [KK], "c": [KK], "q": [KK], "x": [KK, SS], "j": [CH], "s": [SS], "z": [SS], "n": [NN], "l": [NN], "r": [RR], "w": [U], "y": [I], "h": [AA]}
const DIGITS: Array[String] = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"]
## viseme -> [first formant, second formant, voice, noise, open mouth]
const SHAPE := {SIL: [500, 1500, 0.0, 0.0, 0.0], PP: [260, 900, 0.18, 0.0, 0.9], FF: [320, 1300, 0.10, 0.35, 0.7], TH: [330, 1500, 0.16, 0.25, 0.7], DD: [310, 1700, 0.12, 0.45, 0.7],
	KK: [330, 1900, 0.10, 0.40, 0.7], CH: [300, 2100, 0.05, 0.85, 0.8], SS: [300, 2500, 0.03, 0.95, 0.7], NN: [300, 1450, 0.50, 0.0, 0.6], RR: [420, 1250, 0.60, 0.0, 0.7],
	AA: [740, 1180, 1.0, 0.0, 1.0], E: [540, 1850, 0.95, 0.0, 0.9], I: [310, 2300, 0.85, 0.0, 0.8], O: [500, 900, 0.95, 0.0, 1.0], U: [330, 860, 0.8, 0.0, 0.9]}

## The sounds of a text: [[start in ms, viseme, weight], …] and at the end when it is over.
static func visemes(text: String, pace := 1.0) -> Array:
	var out: Array = [[0, SIL, 0.0]]
	var at := 60.0
	var words := _speakable(text).split(" ", false)
	for w in words.size():
		var word := words[w]
		var end := word[-1] if word[-1] in ".,;:!?" else ""
		word = word.rstrip(".,;:!?")
		var i := 0
		while i < word.length():
			var two := word.substr(i, 2)
			var sounds: Array = SOUNDS.get(two, SOUNDS.get(word[i], []))
			var last := i + 2 >= word.length()
			i += 2 if SOUNDS.has(two) else 1
			if word.substr(i - 1) == "e" and i == word.length() and word.length() > 3:
				continue   # a silent e
			for v: int in sounds:
				out.append([int(at), v, SHAPE[v][4]])
				var length := (92.0 if v >= AA else 58.0) * (1.25 if last and end != "" else 1.0)
				at += length / pace
		if end in [".", "!", "?"] and end != "" and w < words.size() - 1:
			out.append([int(at), SIL, 0.0])
			at += 300.0 / pace
		elif end != "":
			out.append([int(at), SIL, 0.0])
			at += 150.0 / pace
		else:
			at += 22.0 / pace
	out.append([int(at), SIL, 0.0])
	return out

static func duration(marks: Array) -> float:
	return float(marks[-1][0]) / 1000.0 + 0.12 if not marks.is_empty() else 0.0

## Letters that make a sound, and digits as words.
static func _speakable(text: String) -> String:
	var out := ""
	for ch in text.to_lower():
		if ch in "abcdefghijklmnopqrstuvwxyz.,;:!?":
			out += ch
		elif ch >= "0" and ch <= "9":
			out += " " + DIGITS[int(ch)] + " "
		else:
			out += " "
	while " ." in out or " ," in out:
		out = out.replace(" .", ".").replace(" ,", ",")
	return out.lstrip(".,;:!? ")

## 16-bit samples of the text. pitch in Hz; size makes the throat longer (below 1) or shorter.
static func samples(text: String, marks: Array, pitch: float, size: float, flat := 0.0) -> PackedByteArray:
	var rng := RandomNumberGenerator.new()
	rng.seed = Palette.hash_of(text)
	var total := int(duration(marks) * RATE)
	var out := PackedByteArray()
	out.resize(total * 2)
	var next := 0
	var f1 := 500.0
	var f2 := 1500.0
	var voice := 0.0
	var noise := 0.0
	var goal: Array = SHAPE[SIL]
	var phase := 0.0
	var a1 := 0.0; var a2 := 0.0; var b1 := 0.0; var b2 := 0.0; var c1 := 0.0; var c2 := 0.0
	var k1 := 0.0; var k2 := 0.0; var r1 := 0.0; var r2 := 0.0; var k3 := 0.0; var r3 := 0.0
	var lilt := 0.0
	var lilt_goal := 0.0
	var tone := pitch
	var n := 1
	var low := 0.0
	for s in total:
		while next < marks.size() and int(marks[next][0]) * RATE / 1000 <= s:
			goal = SHAPE[int(marks[next][1])]
			if int(marks[next][1]) >= AA:
				lilt_goal = rng.randf_range(-0.10, 0.16) * (1.0 - flat)
			next += 1
		if s % 32 == 0:
			# Every few milliseconds the mouth moves on and the filters follow.
			f1 += (float(goal[0]) * size - f1) * 0.24
			f2 += (float(goal[1]) * size - f2) * 0.24
			voice += (float(goal[2]) - voice) * 0.34
			noise += (float(goal[3]) - noise) * 0.45
			lilt += (lilt_goal - lilt) * 0.05
			var t := float(s) / total
			tone = pitch * (1.08 - 0.16 * t + lilt + 0.012 * sin(s * 0.0029))
			r1 = 0.972; k1 = 2.0 * r1 * cos(TAU * f1 / RATE)
			r2 = 0.962; k2 = 2.0 * r2 * cos(TAU * f2 / RATE)
			r3 = 0.93; k3 = 2.0 * r3 * cos(TAU * minf(2850.0 * size, 5200.0) / RATE)
		phase += tone / RATE
		if phase >= 1.0:
			phase -= 1.0
		# A glottal pulse: opens slowly, shuts at once.
		var pulse := (phase * phase * (3.0 - 2.0 * phase) * 2.0 - 0.9 if phase < 0.62 else -0.9 * (1.0 - phase)) * voice
		n = (n * 1103515245 + 12345) & 0x7FFFFFFF
		var hiss := (float(n >> 8) / 4194304.0 - 1.0) * noise
		var x := pulse * 0.10 + hiss * 0.008
		var y1 := x + k1 * a1 - r1 * r1 * a2
		a2 = a1; a1 = y1
		var y2 := x * 0.7 + k2 * b1 - r2 * r2 * b2
		b2 = b1; b1 = y2
		var y3 := x * 0.35 + hiss * 0.05 + k3 * c1 - r3 * r3 * c2
		c2 = c1; c1 = y3
		var mix := y1 * 0.5 + y2 * 0.8 + y3 * 0.7 + hiss * 0.035
		low += (mix - low) * 0.75
		out.encode_s16(s * 2, int(clampf(low * 0.75, -0.97, 0.97) * 32767.0))
	return out

## Pitch and size of a throat for a speaker number. The announcer is -2.
static func throat(voice: int, pronouns: String) -> Array:
	if voice == -2:
		return [186.0, 1.10]
	var part := float(Palette.hash_of("throat%d" % voice) % 1000) / 1000.0
	if pronouns.begins_with("she"):
		return [lerpf(176.0, 236.0, part), lerpf(1.10, 1.2, part)]
	if pronouns.begins_with("he"):
		return [lerpf(92.0, 138.0, part), lerpf(0.94, 1.03, part)]
	return [lerpf(132.0, 178.0, part), lerpf(1.0, 1.12, part)]

## Text that can be read out: no markdown, one line, cut at the end of a sentence.
static func plain(text: String, limit: int) -> String:
	var out := " ".join(text.replace("*", "").replace("`", "").replace("#", "").replace("\n", " ").split(" ", false))
	if out.length() <= limit:
		return out
	var cut := out.left(limit)
	var stop := maxi(cut.rfind(". "), maxi(cut.rfind("? "), cut.rfind("! ")))
	return cut.left(stop + 1) if stop > limit / 3 else cut.left(cut.rfind(" ")) + " and so on."
