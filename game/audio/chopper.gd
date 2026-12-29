extends RefCounted
## Cuts speech into words and sets them again one by one on an even beat, all equally loud: how a building talks.
## Pure functions; sfx.gd runs them on a worker thread.

const HOP := 0.008            ## seconds between two looks at the loudness
const FLOOR := -40.0          ## dB under the loudest moment: below this nothing is said
const SAID := -32.0           ## above this something is said
const PAUSE := 11             ## looks without a sound that make a pause
const BEAT := 0.09            ## every word starts on a multiple of this
const GAP := 0.06             ## at least this much silence between two words
const STOP := 0.42            ## after a comma or a full stop
const RISE := 0.004
const FALL := 0.014
const EVEN := 5.0             ## dB that a word may be raised or lowered against the others
const LEVEL := -13.0          ## dBFS of the loudest moment of a word: every voice that announces is equally loud

## Short words that nobody stresses take less time than their letters say.
const WEAK: Array[String] = ["a", "an", "the", "to", "of", "in", "on", "at", "is", "it", "as", "and", "or", "for", "you", "your", "has", "have", "was", "are", "be", "can", "with", "from"]

static func chop(stream: AudioStream, text := "") -> AudioStream:
	var wav := stream as AudioStreamWAV
	if wav == null or wav.format != AudioStreamWAV.FORMAT_16_BITS or wav.stereo or wav.data.size() < 2000:
		return stream
	var env := loudness(wav.data, wav.mix_rate)
	var cuts := cut_by_text(env, words_of(text)) if text.strip_edges() != "" else cut_by_ear(env)
	if cuts.size() < 2:
		return stream
	var out := AudioStreamWAV.new()
	out.format = AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate = wav.mix_rate
	out.data = _set_again(wav.data, wav.mix_rate, env, cuts, words_of(text))
	return out

## Loudness in dB under the loudest moment, one value for every HOP.
static func loudness(data: PackedByteArray, rate: int) -> PackedFloat32Array:
	var hop := int(rate * HOP)
	var n := data.size() / 2
	var out := PackedFloat32Array()
	var top := 1.0
	for at in range(0, n - hop, hop):
		var sum := 0.0
		for i in range(at, at + hop, 2):
			var v := float(data.decode_s16(i * 2))
			sum += v * v
		out.append(sum)
		top = maxf(top, sum)
	for i in out.size():
		out[i] = 10.0 * log(maxf(out[i], 1.0) / top) / log(10.0)
	return out

## [{length: how long the word takes against the others, stop: a pause may come after it}]
static func words_of(text: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for w in text.to_lower().split(" ", false):
		var beats := 0
		var letters := 0
		var was_vowel := false
		var bare := ""
		for c in w:
			var vowel := c in "aeiouyäöüéèáóíàêôåæø"
			if c.is_valid_int():
				beats += 1
				letters += 3
			elif vowel and not was_vowel:
				beats += 1
			if vowel or (c >= "a" and c <= "z"):
				letters += 1
				bare += c
			was_vowel = vowel
		if letters == 0:
			if not out.is_empty():
				out[-1]["stop"] = true
			continue
		if beats > 1 and bare.ends_with("e") and not bare.ends_with("le"):
			beats -= 1             # nobody says the last letter of "suite"
		var length := 0.45 + 0.25 * maxi(beats, 1) + 0.06 * letters
		if bare in WEAK:
			length *= 0.3
		out.append({"length": length, "stop": w.right(1) in ".,:;!?"})
	return out

## Borders between words, as indices into env: the first is the start of the first word, the last the end of the last one.
## Of all ways to cut, takes the one whose words have about the length that their letters ask for, whose cuts lie where it
## is quiet, and whose pauses lie between words, best after a comma or a full stop. The numbers were fitted to the time
## stamps of a speech recogniser on 24 lines of ten voices: half of the cuts are within 0.08 s, nine of ten within 0.17 s.
static func cut_by_text(env: PackedFloat32Array, words: Array[Dictionary]) -> PackedInt32Array:
	var said := _spoken(env)
	var first := said.x
	var n := said.y - said.x
	var count := words.size()
	if count < 2 or n < count * 6:
		return cut_by_ear(env)
	# Time counts only while something is heard; loud[i]: how much of it lies before i.
	var loud := PackedInt32Array([0])
	for i in n:
		loud.append(loud[i] + (1 if env[first + i] > SAID else 0))
	var sum := 0.0
	for w in words:
		sum += w["length"]
	var unit := loud[n] / sum
	# begun[i]: pauses that begin up to i; over[i]: pauses that are over at i; by[i]: 1 beside a pause.
	var begun := PackedInt32Array()
	var over := PackedInt32Array()
	var by := PackedByteArray()
	for list: Variant in [begun, over]:
		list.resize(n + 1)
	by.resize(n + 1)
	by[n] = 1
	begun.fill(0)
	over.fill(0)
	var longest := 0
	var k := 0
	while k < n:
		var m := k
		while m < n and env[first + m] <= SAID:
			m += 1
		if m - k >= PAUSE:
			longest = maxi(longest, m - k)
			begun[k] += 1
			over[m] += 1
			for i in range(maxi(k - 2, 0), mini(m + 3, n + 1)):
				by[i] = 1
		k = m + 1
	for i in range(1, n + 1):
		begun[i] += begun[i - 1]
		over[i] += over[i - 1]
	var best := PackedFloat32Array()
	best.resize(n + 1)
	best.fill(INF)
	best[0] = 0.0
	var from: Array[PackedInt32Array] = []
	for w in count:
		var want := maxf(float(words[w]["length"]) * unit, 4.0)
		var slack := want * 0.2 + 8.0
		var low := maxi(4, int(want * 0.3))
		var high := int(want * 2.2) + 10 + longest
		var stops: bool = words[w]["stop"]
		var next := PackedFloat32Array()
		next.resize(n + 1)
		next.fill(INF)
		var back := PackedInt32Array()
		back.resize(n + 1)
		for end in range(n if w == count - 1 else low, n + 1):
			var here := 0.0 if end == n else maxf(env[first + end] - FLOOR, 0.0) * 0.039
			if (by[end] == 1) != stops:
				here += 0.3 if stops else 0.2
			for start in range(maxi(0, end - high), end - low + 1):
				if best[start] == INF:
					continue
				var off := (loud[end] - loud[start] - want) / slack
				var cost := best[start] + off * off + here + 1.5 * maxi(over[end] - begun[start], 0)
				if cost < next[end]:
					next[end] = cost
					back[end] = start
		best = next
		from.append(back)
	if best[n] == INF:
		return cut_by_ear(env)
	var cuts := PackedInt32Array([n])
	var at := n
	for w in range(count - 1, -1, -1):
		at = from[w][at]
		cuts.append(at)
	cuts.reverse()
	for i in cuts.size():
		cuts[i] += first
	return cuts

## Without the text: cuts at the valleys of the loudness.
static func cut_by_ear(env: PackedFloat32Array) -> PackedInt32Array:
	var said := _spoken(env)
	var cuts := PackedInt32Array([said.x])
	var near := 14                                      # looks to either side
	for i in range(said.x + 18, said.y - 14):
		if i - cuts[-1] < 24:
			continue
		var left := -INF
		var right := -INF
		var lowest := true
		for k in range(1, near):
			left = maxf(left, env[i - k])
			right = maxf(right, env[mini(i + k, env.size() - 1)])
			if env[i - k] < env[i] or env[mini(i + k, env.size() - 1)] < env[i]:
				lowest = false
				break
		if lowest and minf(left, right) - env[i] > 11.0:
			cuts.append(i)
	cuts.append(said.y)
	return cuts

static func _spoken(env: PackedFloat32Array) -> Vector2i:
	var a := 0
	var b := env.size() - 1
	while a < b and env[a] < FLOOR:
		a += 1
	while b > a and env[b] < FLOOR:
		b -= 1
	return Vector2i(maxi(a - 1, 0), mini(b + 2, env.size()))

static func _set_again(data: PackedByteArray, rate: int, env: PackedFloat32Array, cuts: PackedInt32Array, words: Array[Dictionary]) -> PackedByteArray:
	var hop := int(rate * HOP)
	var spans: Array[Vector2i] = []
	var levels := PackedFloat32Array()
	var known := words.size() == cuts.size() - 1
	for i in cuts.size() - 1:
		var a := cuts[i]
		var b := cuts[i + 1]
		var top := -INF
		for k in range(a, b):
			top = maxf(top, env[k])
		while a < b and env[a] < top - 30.0:
			a += 1
		while b > a and env[b - 1] < top - 30.0:
			b -= 1
		if (b - a) * HOP < 0.04:
			continue
		spans.append(Vector2i(maxi(a - 1, cuts[i]), mini(b + 1, cuts[i + 1])))
		levels.append(top)
	var middle := 0.0
	for v in levels:
		middle += v / levels.size()
	var raise := LEVEL - _loudest(data, hop, env) - middle
	var out := PackedByteArray()
	for i in spans.size():
		var word := data.slice(spans[i].x * hop * 2, mini(spans[i].y * hop * 2, data.size()))
		_shape(word, rate, db_to_linear(raise + clampf(middle - levels[i], -EVEN, EVEN)))
		out.append_array(word)
		if i == spans.size() - 1:
			break
		var gap := STOP if known and words[i]["stop"] else GAP
		var next := ceilf((out.size() / 2.0 / rate + gap) / BEAT) * BEAT
		out.resize(int(next * rate) * 2)
	return out

## dBFS of the moment that env calls 0 dB.
static func _loudest(data: PackedByteArray, hop: int, env: PackedFloat32Array) -> float:
	var at := 0
	for i in env.size():
		if env[i] > env[at]:
			at = i
	var sum := 0.0
	for i in range(at * hop, (at + 1) * hop):
		sum += pow(data.decode_s16(i * 2) / 32768.0, 2.0)
	return linear_to_db(sqrt(sum / hop))

## The same loudness for every word, and soft edges.
static func _shape(word: PackedByteArray, rate: int, gain: float) -> void:
	var n := word.size() / 2
	var rise := mini(int(rate * RISE), n / 2)
	var fall := mini(int(rate * FALL), n / 2)
	for i in n:
		var g := gain
		if i < rise:
			g *= float(i) / rise
		elif i >= n - fall:
			g *= float(n - 1 - i) / fall
		word.encode_s16(i * 2, clampi(roundi(word.decode_s16(i * 2) * g), -32767, 32767))
