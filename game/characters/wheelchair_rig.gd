class_name WheelchairRig
extends CharacterRig
## The rig of someone who uses a wheelchair: hips on the cushion, feet on the footplate, and hands that rest in the lap
## unless a gesture or the desk needs them, or push the rims while the chair rolls.

const FROM := -0.42              ## where a hand takes the rim, radians from the top, and where it lets go
const TO := 0.92
const BACK := 0.52               ## seconds that a hand takes to come back
const HIPS := {"m": 0.092, "f": 0.098}      ## middle of the hips above the cushion
const LAP_TOP := 0.66            ## a hand lower than this belongs in the lap; above LAP_FREE it does what the clip says
const LAP_FREE := 0.80
const IDLE := 0.12               ## these limits lie higher while nothing is being said or shown
const GRASP := [0.80, 1.15, 0.80]
const EASY := [0.22, 0.34, 0.20]
const SOLE := 0.004

var chair: Wheelchair
var rolling := 0.0               ## goal, 0..1: the hands are on the rims
var at_ease := true               ## no gesture: hands folded before the belly go to the lap as well

var _hips := 0.092
var _rolls := 0.0
var _stroke := {}                ## "L" | "R" -> {side, angle, back, way, turn, lap}
var _drive := 0.0
var _soles := {}                 ## "L" | "R" -> the foot in the rest pose, flat on the floor

func mount(on: Wheelchair, gender: String) -> void:
	chair = on
	_hips = HIPS[gender]
	sits_up = 1.0
	for s: String in ["L", "R"]:
		for n: String in [" Calf", " Foot", " Toe0"]:
			_b[s + n] = _sk.find_bone("Bip01 " + s + n)
		_soles[s] = _sk.get_bone_global_rest(_b[s + " Foot"])
		# The person's left is -X of the chair, and +X of the skeleton.
		_stroke[s] = {"side": -1 if s == "L" else 1, "angle": randf_range(FROM, 0.2), "back": 1.0, "way": 0.0, "turn": -1.0, "lap": 1.0}
	_b["Pelvis"] = _sk.find_bone("Bip01 Pelvis")

func _process_modification_with_delta(delta: float) -> void:
	if chair == null:
		super(delta)
		return
	var from_chair := _sk.global_transform.affine_inverse() * chair.global_transform
	var seat := from_chair * Vector3(0, Wheelchair.SEAT, 0) + Vector3(0, _hips, 0.005)
	_sk.set_bone_pose_position(0, _sk.get_bone_pose_position(0) + seat - _sk.get_bone_global_pose(_b["Pelvis"]).origin)
	_rolls = move_toward(_rolls, rolling, delta * 3.0)
	var push := 0.0
	for s: String in _stroke:
		push = maxf(push, _step(_stroke[s], delta))
	_drive = lerpf(_drive, push * _rolls, 1.0 - exp(-7.0 * delta))
	var lean := lean_goal
	lean_goal += 0.07 * _rolls + 0.10 * _drive
	super(delta)
	lean_goal = lean
	for s: String in _stroke:
		_leg(s, from_chair * (Wheelchair.PLATE + Vector3(_stroke[s]["side"] * 0.072, 0, 0)))
	for s: String in _stroke:
		_hand(s, from_chair, delta)

## Follows the rim while the hand is on it, and comes back through the air. Returns how hard it pushes.
func _step(h: Dictionary, delta: float) -> float:
	var way: float = chair.turned[h["side"]]
	var gone: float = way - float(h["way"])
	h["way"] = way
	var ahead := gone >= 0.0
	if h["back"] < 1.0:
		h["back"] = minf(h["back"] + delta / BACK, 1.0)
		if h["back"] >= 1.0:
			h["angle"] = FROM if ahead else TO
		return 0.0
	h["angle"] += gone / Wheelchair.TYRE
	if ahead and h["angle"] > TO or not ahead and h["angle"] < FROM:
		h["angle"] = clampf(h["angle"], FROM, TO)
		h["turn"] = -1.0 if ahead else 1.0
		h["back"] = 0.0
	return clampf(absf(gone) / maxf(delta, 0.001) / 0.8, 0.0, 1.0) * sin((float(h["angle"]) - FROM) / (TO - FROM) * PI)

func _hand(s: String, from_chair: Transform3D, delta: float) -> void:
	var h: Dictionary = _stroke[s]
	var out := 1.0 if s == "L" else -1.0
	var frame: Basis = (_hands[s]["frame"] as Basis).inverse()
	var busy := maxf(_ear, _reach) if s == "R" else 0.0
	# In the lap: on the thigh, a little before its middle.
	var hip := _sk.get_bone_global_pose(_b[s + " Thigh"]).origin
	var knee := _sk.get_bone_global_pose(_b[s + " Calf"]).origin
	var now := hand_pose(s)
	var low := 0.0 if s == "R" and sips else 1.0 - smoothstep(LAP_TOP, LAP_FREE, now.origin.y - (IDLE if at_ease else 0.0))
	h["lap"] = move_toward(h["lap"], low * (1.0 - smoothstep(0.0, 0.5, busy)), delta * 3.2)
	var typing := smoothstep(0.0, 1.0, _typing) * smoothstep(0.0, 1.0, _left if s == "L" else _right)
	var lap := smoothstep(0.0, 1.0, h["lap"]) * (1.0 - _rolls) * (1.0 - typing)
	if lap > 0.001:
		var along := (knee - hip).normalized()
		var finger := (along + Vector3(-out * 0.34, 0, 0)).normalized()
		var over := (Vector3.UP - along * along.y + Vector3(out * 0.22, 0, 0)).normalized()
		var palm := (-over - finger * finger.dot(-over)).normalized()
		var at := hip.lerp(knee, 0.70) + over * 0.092 - finger * 0.088 + Vector3(-out * 0.006, 0, 0)
		_arm(s, Transform3D((Basis(finger, palm, finger.cross(palm)) * frame).orthonormalized(), at), lap, 0.55, lap)
		if detail:
			_curl(s, EASY, lap)
	var on := smoothstep(0.0, 1.0, _rolls) * (1.0 - smoothstep(0.0, 0.5, busy))
	if on > 0.001:
		var angle: float = h["angle"]
		var off := 0.0
		if h["back"] < 1.0:
			var t: float = h["back"]
			var first := TO if h["turn"] < 0.0 else FROM
			angle = lerpf(first, FROM if h["turn"] < 0.0 else TO, smoothstep(0.0, 1.0, t))
			off = sin(t * PI)
		var spot := from_chair * chair.rim_at(h["side"], angle, 0.004 + off * 0.026) + Vector3(0, off * 0.028, 0)
		var tangent := (from_chair.basis * (Vector3(0, -sin(angle), -cos(angle)))).normalized()
		# The heel of the hand lies on the rim from outside and above; the fingers go round it, ahead and down.
		var palm := Vector3(-out * 0.80, -0.60, 0)
		palm = (palm - tangent * tangent.dot(palm)).normalized()
		var finger := tangent * 0.62 + Vector3(out * 0.12, -0.78, 0)
		finger = (finger - palm * finger.dot(palm)).normalized()
		var wrist := spot - finger * 0.070 - palm * 0.030
		_arm(s, Transform3D((Basis(finger, palm, finger.cross(palm)) * frame).orthonormalized(), wrist), on, 0.25, on)
		if detail:
			_curl(s, GRASP, on * (1.0 - 0.6 * off))

## Two bones to the footplate; the knee points up and ahead.
func _leg(s: String, plate: Vector3) -> void:
	var thigh: int = _b[s + " Thigh"]
	var calf: int = _b[s + " Calf"]
	var foot: int = _b[s + " Foot"]
	var rest: Transform3D = _soles[s]
	var a := _sk.get_bone_global_pose(thigh).origin
	var b := _sk.get_bone_global_pose(calf).origin
	var c := _sk.get_bone_global_pose(foot).origin
	var goal := plate + Vector3(0, rest.origin.y + SOLE, -0.055)
	var l1 := a.distance_to(b)
	var l2 := b.distance_to(c)
	var dir := goal - a
	var d := clampf(dir.length(), absf(l1 - l2) + 0.02, (l1 + l2) * 0.998)
	dir = dir.normalized()
	var up := Vector3(0.0, 0.8, 0.6)
	up = (up - dir * up.dot(dir)).normalized()
	var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var knee := a + dir * (l1 * cos_a) + up * (l1 * sqrt(1.0 - cos_a * cos_a))
	_turn_bone(thigh, Quaternion((b - a).normalized(), (knee - a).normalized()))
	c = _sk.get_bone_global_pose(foot).origin
	_turn_bone(calf, Quaternion((c - knee).normalized(), (a + dir * d - knee).normalized()))
	_set_global(foot, Quaternion(Vector3.RIGHT, 0.07) * rest.basis.get_rotation_quaternion())
	_sk.set_bone_pose_rotation(_b[s + " Toe0"], _sk.get_bone_rest(_b[s + " Toe0"]).basis.get_rotation_quaternion())
