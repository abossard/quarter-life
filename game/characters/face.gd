class_name CharacterFace
extends RefCounted
## Blinks, moods and lip sync on the blend shapes of the Face mesh.

const LIPS: Array[String] = ["vi_sil", "vi_pp", "vi_ff", "vi_th", "vi_dd", "vi_kk", "vi_ch", "vi_ss", "vi_nn", "vi_rr", "vi_aa", "vi_e", "vi_i", "vi_o", "vi_u"]
## Shape weights by mood. lids lets the eyelids hang. The smile, frown and wide shapes of these heads move only a few
## millimetres, so they go past 1.
const MOODS := {
	"calm": {"smile_l": 0.30, "smile_r": 0.22},
	"focus": {"brow_down": 0.55, "squint": 0.5, "press": 0.18},
	"alert": {"brow_inner": 0.85, "brow_outer_l": 0.9, "brow_outer_r": 0.9, "wide": 1.1},
	"happy": {"smile_l": 2.2, "smile_r": 2.2, "cheek": 1.0, "squint": 0.6, "vi_i": 0.35, "brow_outer_l": 0.4, "brow_outer_r": 0.4},
	"friendly": {"smile_l": 1.35, "smile_r": 1.15, "cheek": 0.45, "brow_inner": 0.2, "brow_outer_l": 0.2, "brow_outer_r": 0.2},
	"angry": {"brow_down": 1.4, "sneer": 0.8, "frown": 1.2, "press": 0.3, "squint": 0.8},
	"weary": {"frown": 1.1, "brow_inner": 0.9, "lids": 0.42},
	"doubt": {"brow_down": 0.4, "brow_outer_r": 1.3, "press": 0.5, "frown": 0.7},
	"blank": {},
}
const LEAD := 0.045   ## lips are ahead of the sound

var mood := "calm"
var murmuring := false              ## lips move without a script: small talk that nobody hears
var sleep := 0.0                    ## 1: the eyes are shut and nothing is held
var jaw := 0.0                      ## how far the mouth hangs open meanwhile
var hooded := 0.0                   ## old lids hang a little
var _mesh: MeshInstance3D
var _index := {}
var _now := {}                      ## shape -> weight now
var _blink_in := randf_range(0.5, 4.0)
var _blink := -1.0
var _wave := randf() * TAU
var _cues: Array = []
var _clock := -1.0                  ## seconds into the speech, below 0 when silent
var _cue := 0
var _voice: AudioStreamPlayer3D
var _sound := ""
var _sound_left := 0.0

func _init(mesh: MeshInstance3D) -> void:
	_mesh = mesh
	var m: ArrayMesh = mesh.mesh
	for i in m.get_blend_shape_count():
		_index[String(m.get_blend_shape_name(i))] = i
		_now[String(m.get_blend_shape_name(i))] = 0.0

## visemes: [[ms, viseme, weight], …] in time order; each holds until the next.
func start(visemes: Array, voice: AudioStreamPlayer3D) -> void:
	_cues = visemes
	_cue = 0
	_clock = 0.0
	_voice = voice

func stop() -> void:
	_clock = -1.0
	_cues = []
	_voice = null

func talking() -> bool:
	return _clock >= 0.0

## How open the mouth is, 0 to 1.
func loudness() -> float:
	return clampf(_now["vi_aa"] + _now["vi_o"] + _now["vi_e"] + _now["vi_u"] * 0.6, 0.0, 1.0)

## fine = false: only moods, for people far away.
func advance(delta: float, eye_pitch: float, fine: bool) -> void:
	var goal := {}
	var m: Dictionary = MOODS.get(mood, {})
	_wave = fmod(_wave + delta * 0.7, TAU)
	for shape: String in m:
		goal[shape] = m[shape] * (0.85 + 0.15 * sin(_wave + shape.length()))
	var mouth := 1.0
	if talking():
		mouth = 0.45
		_clock += delta
		if is_instance_valid(_voice) and _voice.playing:
			# A movie is mixed once for each frame, however long the drawing takes.
			var heard := _voice.get_playback_position() + (0.0 if OS.has_feature("movie") else AudioServer.get_time_since_last_mix())
			if absf(heard - _clock) > 0.12:
				_clock = heard
		while _cue + 1 < _cues.size() and float(_cues[_cue + 1][0]) * 0.001 <= _clock + LEAD:
			_cue += 1
		if _cue < _cues.size() and float(_cues[_cue][0]) * 0.001 <= _clock + LEAD:
			var c: Array = _cues[_cue]
			if int(c[1]) > 0:
				goal[LIPS[clampi(int(c[1]), 0, 14)]] = float(c[2])
	elif murmuring and fine:
		mouth = 0.45
		_sound_left -= delta
		if _sound_left <= 0.0:
			_sound_left = randf_range(0.08, 0.19)
			_sound = LIPS.pick_random() if randf() > 0.2 else ""
		if _sound != "":
			goal[_sound] = 0.65
	for shape: String in ["smile_l", "smile_r", "frown", "press", "vi_i"]:
		if goal.has(shape):
			goal[shape] *= mouth
	var lids: float = goal.get("lids", 0.0) + clampf(-eye_pitch * 1.3, 0.0, 0.45)
	goal.erase("lids")
	lids += hooded
	if sleep > 0.0:
		for shape: String in goal:
			goal[shape] *= 1.0 - sleep
		if not talking():
			goal["vi_aa"] = jaw
		lids = lerpf(lids, 1.0, sleep)
	if fine and sleep < 0.5:
		_blink_in -= delta
		if _blink_in <= 0.0:
			_blink = 0.0
			_blink_in = 0.22 if randf() < 0.12 else randf_range(1.8, 6.0)
	if _blink >= 0.0:
		_blink += delta
		var shut := smoothstep(0.0, 0.07, _blink) * (1.0 - smoothstep(0.11, 0.24, _blink))
		lids = maxf(lids, shut)
		if _blink > 0.25:
			_blink = -1.0
	goal["blink_l"] = lids
	goal["blink_r"] = lids
	for shape: String in _now:
		var to: float = goal.get(shape, 0.0)
		var at: float = _now[shape]
		if at == to:
			continue
		var rate := 4.0
		if shape.begins_with("vi_"):
			rate = 24.0 if to > at else 15.0
		elif shape.begins_with("blink"):
			rate = 60.0
		at = lerpf(at, to, 1.0 - exp(-rate * delta))
		if absf(at - to) < 0.003:
			at = to
		_now[shape] = at
		_mesh.set_blend_shape_value(_index[shape], at)
