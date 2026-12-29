class_name CharacterSleep
extends SkeletonModifier3D
## How somebody sleeps at a desk. The clips know no sleep, so the poses are made here, and they breathe and stir.
## Runs after CharacterRig and lays the pose over whatever that gives; without weight it does nothing.
##
##   arms    head on folded arms on the desk, face to one side
##   cheek   an elbow on the desk, the cheek in the hand
##   back    leant back, the head tipped over the shoulder, hands on the belly
##   chest   upright, chin on the chest, hands in the lap
##
## Only the desk and the seat are given. Nothing leans on the chair, so whoever brings their own chair sleeps as well in it.
## All positions are in skeleton space, as in CharacterRig.

const POSES: Array[String] = ["arms", "cheek", "back", "chest"]
const UPRIGHT: Array[String] = ["cheek", "chest"]
const DOWN := 2.4                ## seconds from awake to asleep
const UP := 0.60                 ## and back, with a start
const BREATH := 0.21             ## breaths a second
const NOD_OFF := 6.4             ## seconds that nod_off() takes

var upright := false             ## for somebody in a wheelchair
var pose := "arms"
var side := 1.0                  ## 1: turned to their left
var desk := 0.80                 ## height of the desk
var edge := 0.44                 ## and where it begins
var mouth := 0.0                 ## how far it falls open, for the face

var _sk: Skeleton3D
var _seed := 0
var _rig: CharacterRig
var _down := false
var _weight := 0.0
var _clock := 0.0
var _nod := -1.0                 ## seconds into nodding off, below 0 when not
var _droop := 0.0
var _jolt := 0.0
var _breath := 0.0
var _sigh := 0.0
var _shift := Vector3.ZERO       ## how they have moved in their sleep: head turn, head tilt, back
var _shift_to := Vector3.ZERO
var _stir_in := 6.0
var _own := Vector3.ZERO         ## no two sleep quite alike
var _bend := 0.5                 ## of the hips, found so that the head or the elbow lands on the desk
var _solved := false
var _front := Vector3.INF        ## the edge of the desk in the world
var _bones := PackedInt32Array()
var _lower := PackedInt32Array()                 ## hips and legs
var _ref: Array[Quaternion] = []
var _ref_at := Vector3.ZERO
var _from: Array[Quaternion] = []
var _rest := {}                  ## bone name -> its turn in the rest pose, standing upright and facing +Z

func setup(skeleton: Skeleton3D, rig: CharacterRig, gender: String, seed: int) -> void:
	name = "Sleep"
	_sk = skeleton
	_rig = rig
	_seed = seed
	side = 1.0 if seed / 7 % 2 == 0 else -1.0
	var r := RandomNumberGenerator.new()
	r.seed = seed
	_own = Vector3(r.randf_range(-1, 1), r.randf_range(-1, 1), r.randf_range(-1, 1))
	_clock = r.randf() / BREATH
	for b in skeleton.get_bone_count():
		var n := skeleton.get_bone_name(b)
		if n.begins_with("Bip01") and not n.ends_with("Nub"):
			_rest[n.trim_prefix("Bip01 ")] = skeleton.get_bone_global_rest(b).basis.get_rotation_quaternion()
	_seated(gender)
	_from.resize(_bones.size())

## One moment of the clip in which people sit still at the desk: legs and hips come from there.
func _seated(gender: String) -> void:
	var clip := Cast.clips(gender).get_animation(&"sit_breathe")
	for t in clip.get_track_count():
		var b := _sk.find_bone(clip.track_get_path(t).get_concatenated_subnames())
		if clip.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			_bones.append(b)
			if _sk.get_bone_name(b).get_slice(" ", 2) in ["Thigh", "Calf", "Foot", "Toe0"] or _sk.get_bone_name(b) in ["Bip01", "Bip01 Pelvis"]:
				_lower.append(b)
			_ref.append(clip.rotation_track_interpolate(t, 1.0))
		else:
			_ref_at = clip.position_track_interpolate(t, 1.0)

# ---------------------------------------------------------------- what the behaviour calls

## The head sinks, comes up with a jerk, and sinks again.
func nod_off() -> void:
	_nod = 0.0

func lie_down(c: Character, at_once := false) -> void:
	upright = upright or c.get(&"chair") != null         # a wheelchair of their own
	var poses := UPRIGHT if upright else POSES
	pose = poses[_seed % poses.size()]
	if pose == "arms" and c.age.glasses():      # nobody lies on their glasses
		pose = "back"
	if c.station:
		_front = c.station.to_global(Vector3(0, DeskSet.TOP, 0))
	_down = true
	_nod = -1.0
	_solved = false
	if at_once:
		_weight = 1.0
		_droop = 0.0

func rise() -> void:
	if _down or _droop > 0.2:
		_jolt = 1.0
	_down = false
	_nod = -1.0

## 0 awake, 1 fast asleep.
func depth() -> float:
	return smoothstep(0.0, 1.0, _weight)

## Whether the body is free for something else.
func is_up() -> bool:
	return _weight < 0.3

func nodding() -> bool:
	return _nod >= 0.0

## How far the eyes are shut.
func lids() -> float:
	return maxf(smoothstep(0.0, 0.35, _weight) if _down else smoothstep(0.55, 1.0, _weight), clampf(_droop * 1.15, 0.0, 1.0))

## Every step, also while nobody sees them.
func step(delta: float) -> void:
	_weight = move_toward(_weight, 1.0 if _down else 0.0, delta / (DOWN if _down else UP))
	_jolt = move_toward(_jolt, 0.0, delta / 0.75)
	if _nod >= 0.0:
		_nod += delta
		_droop = _sinking(_nod)
	else:
		_droop = move_toward(_droop, 0.0, delta * (0.4 if _down else 3.0))
	if _weight <= 0.0:
		mouth = 0.0
		return
	_clock += delta
	# In, out, and a pause.
	var t := fposmod(_clock * BREATH, 1.0)
	_breath = smoothstep(0.0, 0.38, t) - smoothstep(0.42, 0.88, t)
	_sigh = move_toward(_sigh, 0.0, delta * 0.16)
	_stir_in -= delta
	if _stir_in <= 0.0:
		_stir_in = randf_range(9.0, 24.0)
		_shift_to = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1))
		_sigh = 1.0
	_shift = _shift.lerp(_shift_to, 1.0 - exp(-1.8 * delta))
	mouth = {"back": 0.55, "chest": 0.12, "cheek": 0.22, "arms": 0.20}[pose] * (0.75 + 0.25 * _breath) * depth()

static func _sinking(t: float) -> float:
	var out := 0.0
	for start: float in [0.0, 3.1]:
		out = maxf(out, smoothstep(start, start + 2.3, t) * (1.0 - smoothstep(start + 2.35, start + 2.60, t)) * (0.75 if start == 0.0 else 1.0))
	return out + smoothstep(5.8, 6.6, t) * 0.5

# ---------------------------------------------------------------- the pose

func _process_modification_with_delta(_delta: float) -> void:
	if _sk == null:
		return
	if _droop > 0.001 or _jolt > 0.001:
		var up := sin(minf(_jolt * 1.3, 1.0) * PI) * 0.16 if _jolt > 0.0 else 0.0
		_rig._turn("Neck", CharacterRig._tilt(_droop * 0.24 - up * 0.4, _droop * 0.05 * side))
		_rig._turn("Head", CharacterRig._tilt(_droop * 0.36 - up * 0.6, _droop * 0.10 * side))
		_rig._turn("L Clavicle", Quaternion(Vector3.BACK, up * 0.5))
		_rig._turn("R Clavicle", Quaternion(Vector3.BACK, up * -0.5))
	if _weight <= 0.001:
		return
	var w := depth()
	for i in _bones.size():
		_from[i] = _sk.get_bone_pose_rotation(_bones[i])
	var from_at := _sk.get_bone_pose_position(0)
	var hands: Array[Transform3D] = [_rig.hand_pose("L"), _rig.hand_pose("R")]
	if _front != Vector3.INF:
		# Someone who has just sat down still sinks into the chair.
		var front := _sk.global_transform.affine_inverse() * _front
		if absf(front.y - desk) + absf(front.z - edge) > 0.001:
			desk = front.y
			edge = front.z
			_solved = false
	if not _solved:
		_solve()
	_lay()
	if w > 0.999:
		return
	var to_at := _sk.get_bone_pose_position(0)
	var to_hands: Array[Transform3D] = [_rig.hand_pose("L"), _rig.hand_pose("R")]
	for i in _bones.size():
		_sk.set_bone_pose_rotation(_bones[i], _from[i].slerp(_sk.get_bone_pose_rotation(_bones[i]), w))
	_sk.set_bone_pose_position(0, from_at.lerp(to_at, w))
	# On the way the hands take a path over the desk and not through it.
	for i in 2:
		var t := hands[i].interpolate_with(to_hands[i], w)
		t.origin.y += sin(w * PI) * 0.05
		_rig._arm(["L", "R"][i], t, 1.0, 0.0, 1.0)

## A wheelchair knows best where hips and legs go.
func _reset() -> void:
	for i in _bones.size():
		if not (upright and _bones[i] in _lower):
			_sk.set_bone_pose_rotation(_bones[i], _ref[i])
	if not upright:
		_sk.set_bone_pose_position(0, _ref_at)

func _lay() -> void:
	_reset()
	match pose:
		"arms": _arms()
		"cheek": _cheek()
		"back": _back()
		_: _chest()

## Finds the bend of the hips with which the pose touches the desk.
func _solve() -> void:
	_solved = true
	if pose not in ["arms", "cheek"]:
		return
	var low := 0.0
	var high := 1.15
	var was := _shift
	_shift = Vector3.ZERO
	for i in 9:
		_bend = (low + high) * 0.5
		_lay()
		if _gap() > 0.0:
			low = _bend
		else:
			high = _bend
	_shift = was

## How far the head (arms) or the elbow (cheek) is above its place.
func _gap() -> float:
	if pose == "arms":
		return _sk.get_bone_global_pose(_rig._b["Head"]).origin.y - (desk + 0.105)
	return _sk.get_bone_global_pose(_rig._b[("L" if side > 0.0 else "R") + " Forearm"]).origin.y - (desk + 0.045)

## Turns a bone to where it points when the body stands upright, then forward, to the left, and about itself.
func _aim(bone: String, forward: float, left := 0.0, turn := 0.0) -> void:
	_rig._set_global(_rig._b[bone], Quaternion(Vector3.UP, turn) * CharacterRig._tilt(forward, left) * (_rest[bone] as Quaternion))

## The same for the head, by the way the face looks and where the crown points.
func _face(front: Vector3, crown: Vector3) -> void:
	var z := front.normalized()
	var y := (crown - z * crown.dot(z)).normalized()
	var q := Basis(y.cross(z), y, z).get_rotation_quaternion()
	# The collar bones hang on the neck. The shoulders stay where the back holds them.
	var l := _rig._global_q("L Clavicle")
	var r := _rig._global_q("R Clavicle")
	_rig._set_global(_rig._b["Neck"], (_sk.get_bone_global_pose(_rig._b["Spine2"]).basis.get_rotation_quaternion() * (_rest["Spine2"] as Quaternion).inverse()).slerp(q, 0.45) * (_rest["Neck"] as Quaternion))
	_rig._set_global(_rig._b["L Clavicle"], l)
	_rig._set_global(_rig._b["R Clavicle"], r)
	_rig._set_global(_rig._b["Head"], q * (_rest["Head"] as Quaternion))

func _trunk(hips: float, middle: float, chest: float, left := 0.0, turn := 0.0) -> void:
	var l := _rig._global_q("L Thigh")
	var r := _rig._global_q("R Thigh")
	var b := (_breath + _sigh * 0.5) * 0.022
	_aim("Spine", hips + b * 0.5, left * 0.4)
	_rig._set_global(_rig._b["L Thigh"], l)
	_rig._set_global(_rig._b["R Thigh"], r)
	_aim("Spine1", middle - b * 0.4, left * 0.8, turn * 0.5)
	_aim("Spine2", chest - b * 1.6, left, turn)

## up and ahead: radians that the shoulders are drawn up and to the front.
func _shoulders(up: float, ahead: float) -> void:
	up += (_breath + _sigh * 0.6) * 0.035
	_rig._turn("L Clavicle", Quaternion(Vector3.BACK, up) * Quaternion(Vector3.UP, -ahead))
	_rig._turn("R Clavicle", Quaternion(Vector3.BACK, -up) * Quaternion(Vector3.UP, ahead))

## Puts a hand somewhere, with the elbow towards a point. finger and palm: where they look.
func _hand(which: String, at: Vector3, elbow: Vector3, finger: Vector3, palm: Vector3, curl: Array) -> void:
	var f := finger.normalized()
	var p := (palm - f * palm.dot(f)).normalized()
	var q := Basis(f, p, f.cross(p)) * (_rig._hands[which]["frame"] as Basis).inverse()
	_rig._arm(which, Transform3D(q.orthonormalized(), at), 1.0, 1.0, 1.0, elbow)
	_rig._curl(which, curl, 1.0)

## Where the elbow is when the hand is there and the elbow lies at that height, out to its own side.
func _elbow(which: String, hand: Vector3, height: float) -> Vector3:
	var a := _sk.get_bone_global_pose(_rig._b[which + " UpperArm"]).origin
	var b := _sk.get_bone_global_pose(_rig._b[which + " Forearm"]).origin
	var l1 := a.distance_to(b)
	var l2 := b.distance_to(_sk.get_bone_global_pose(_rig._b[which + " Hand"]).origin)
	var way := hand - a
	var d := clampf(way.length(), absf(l1 - l2) + 0.02, (l1 + l2) * 0.995)
	way = way.normalized()
	var along := (l1 * l1 + d * d - l2 * l2) / (2.0 * d)
	var middle := a + way * along
	var radius := sqrt(maxf(l1 * l1 - along * along, 0.0))
	var up := (Vector3.UP - way * way.y).normalized()
	var out := up.cross(way) * (1.0 if which == "L" else -1.0)
	var share := clampf((height - middle.y) / maxf(radius * up.y, 0.001), -1.0, 1.0)
	return middle + (up * share + out * sqrt(1.0 - share * share)) * radius

const SOFT := [0.35, 0.45, 0.25]
const LAID := [-0.22, 0.02, 0.00]     ## flat on the desk

func _arms() -> void:
	var s := side
	# A round back, or the head would lie against the screen.
	_trunk(_bend, _bend + 0.48, _bend + 0.95, s * -0.08 + _shift.z * 0.02, s * 0.08)
	_shoulders(0.20, 0.30)
	var turn := 1.02 + _own.x * 0.12 + _shift.x * 0.06
	_face(Vector3(sin(turn) * s, 0.06 + _own.y * 0.08 + _shift.y * 0.05, cos(turn) - 0.05), Vector3(-0.50 * s, 0.16, 0.85))
	var head := _sk.get_bone_global_pose(_rig._b["Head"]).origin
	var y := desk + 0.034
	# The arm on the side of the face lies in front, the other one under the head.
	var near := "L" if s > 0.0 else "R"
	var far := "R" if s > 0.0 else "L"
	var at := Vector3(-0.075 * s, y, head.z + 0.045)
	_hand(near, at, _elbow(near, at, desk + 0.045), Vector3(-1.0 * s, -0.02, 0.10), Vector3(0, -1, 0), LAID)
	at = Vector3(0.075 * s, y + 0.034, head.z + 0.115)
	_hand(far, at, _elbow(far, at, desk + 0.045), Vector3(1.0 * s, -0.03, 0.16), Vector3(0, -1, 0), LAID)

func _cheek() -> void:
	var s := side
	var which := "L" if s > 0.0 else "R"
	var other := "R" if s > 0.0 else "L"
	_trunk(_bend * 0.80, _bend + 0.10, _bend + 0.22, s * 0.22 + _shift.z * 0.015, s * -0.08)
	_shoulders(0.10, 0.12)
	var tilt := 0.42 + _own.x * 0.06 + _shift.y * 0.03
	var front := Vector3(-0.30 * s + _shift.x * 0.05, -0.20 + _own.y * 0.08, 1.0)
	_face(front, Vector3(sin(tilt) * s, cos(tilt), 0.12))
	var head := _sk.get_bone_global_pose(_rig._b["Head"])
	var q := head.basis.get_rotation_quaternion() * (_rest["Head"] as Quaternion).inverse()
	# The heel of the hand under the jaw, the fingers along the cheekbone.
	var at := head.origin + q * Vector3(0.082 * s, -0.030, 0.052)
	_hand(which, at, Vector3(0.20 * s, desk, edge + 0.12), q * Vector3(0.10 * s, 1.0, -0.22), q * Vector3(-1.0 * s, 0.12, -0.05), [0.42, 0.62, 0.40])
	var y := desk + 0.036
	at = Vector3(0.02 * s, y, edge + 0.115)
	_hand(other, at, _elbow(other, at, desk + 0.040), Vector3(1.0 * s, -0.02, 0.22), Vector3(0, -1, 0), LAID)

func _back() -> void:
	var s := side
	_sk.set_bone_pose_position(0, _sk.get_bone_pose_position(0) + Vector3(0, -0.005, 0.045))       # slid down a little
	_trunk(-0.31, -0.25, -0.10, s * 0.05 + _shift.z * 0.02)
	_shoulders(-0.04, 0.06)
	var roll := 0.46 + _own.x * 0.08 + _shift.y * 0.05
	_face(Vector3(0.38 * s + _shift.x * 0.06, 0.34 + _own.y * 0.10, 1.0), Vector3(sin(roll) * s, cos(roll), -0.30))
	_folded(Vector3(0, -0.01, 0.150))

func _chest() -> void:
	var s := side
	_trunk(-0.03, 0.10, 0.27, s * 0.04 + _shift.z * 0.02)
	_shoulders(-0.05, 0.12)
	var roll := 0.17 + _own.x * 0.08 + _shift.y * 0.04
	_face(Vector3(0.12 * s + _shift.x * 0.06, -1.05 + _own.y * 0.08, 1.0), Vector3(sin(roll) * s, cos(roll), 0.62))
	_folded(Vector3(0, -0.075, 0.165))

## One hand over the other on the belly or in the lap, at a place seen from the spine.
func _folded(at: Vector3) -> void:
	var s := side
	var spine := _sk.get_bone_global_pose(_rig._b["Spine1"])
	var belly := spine.origin + at + Vector3(0, 0.003, 0.004) * _breath
	var near := "L" if s > 0.0 else "R"
	var far := "R" if s > 0.0 else "L"
	_hand(near, belly + Vector3(0.080 * s, 0.0, 0.0), Vector3(0.34 * s, belly.y + 0.02, -0.08), Vector3(-1.0 * s, -0.18, 0.18), Vector3(0, -0.25, -1), SOFT)
	_hand(far, belly + Vector3(-0.075 * s, -0.022, 0.026), Vector3(-0.34 * s, belly.y + 0.02, -0.08), Vector3(1.0 * s, -0.10, 0.16), Vector3(0, -0.25, -1), SOFT)
