class_name CharacterRig
extends SkeletonModifier3D
## What the clips cannot know: where to look, where the keyboard and the ear are, breath, posture and fingers.
## Runs after the AnimationTree. All positions are in skeleton space: +Z ahead, +X to the person's left, y = 0 the floor.

const HEAD_YAW := 1.15       ## how far the head turns away from the chest
const HEAD_UP := 0.55
const HEAD_DOWN := 0.75
const EYE_YAW := 0.45
const EYE_PITCH := 0.32
const BEND := 0.95           ## how far hips and back bend for something out of reach
const GIVE_UP := 2.3         ## beyond this angle a target is behind the back and the head stays with the body
const FINGERS: Array[String] = ["Finger1", "Finger2", "Finger3", "Finger4"]
const CURL := [0.30, 0.52, 0.30]
const GRIP := [0.72, 1.02, 0.70]     ## round the handle of a telephone

## Head and eyes follow this while look_goal is above 0.
var look_point := Vector3(0, 1.5, 2)
var look_goal := 0.0
var look_speed := 5.0
## The middle of the home row, on top of the keys.
var keys := Vector3(0, 0.78, 0.35)
var typing_goal := 0.0
var tap_goal := 0.0          ## 0 hands rest on the keys, 1 they type
var left_hand_goal := 1.0    ## share of the typing pose for each hand: 0 frees it for a gesture
var right_hand_goal := 1.0
## The right hand goes to a point, or with the handset to the ear.
var reach_point := Vector3.ZERO
var reach_goal := 0.0
var ear_goal := 0.0
var ear_grip := Transform3D.IDENTITY       ## the right hand at the ear, seen from the head
var handset_grip := Transform3D.IDENTITY   ## the handset, seen from that hand
var sips := false            ## a mug in the right hand finds the lips when it comes near
var lean_goal := 0.0         ## forward, radians
var side_goal := 0.0         ## to the left, radians
var slump_goal := 0.0
var stoop := 0.0             ## of old age, radians: the upper back bends and the head comes forward
var upright := 0.0           ## brings a clip that leans back in the chair up to the desk, radians at the hips
var sits_up := 0.0           ## the same without a keyboard, 0..1
var breath_rate := 0.26
var breath_depth := 1.0
var detail := true           ## fingers and eyes: only for people close by

var eye_pitch := 0.0         ## read by the face for the lids
var nod_time := 99.0
var nod_kind := 0            ## 1 yes, 2 no

var _sk: Skeleton3D
var _rim := Vector3.ZERO     ## of the mug, seen from the hand
var _lips := Vector3.ZERO    ## seen from the head
var _b := {}
var _spread := 0.0
var _phase := randf() * TAU
var _look := Vector2.ZERO    ## smoothed yaw and pitch, seen from the chest
var _look_w := 0.0
var _typing := 0.0
var _left := 1.0
var _right := 1.0
var _tap := 0.0
var _reach := 0.0
var _ear := 0.0
var _lean := 0.0
var _side := 0.0
var _slump := 0.0
var _dart := Vector2.ZERO
var _dart_time := 0.0
var _head_front := Vector3.BACK
var _chest_front := Vector3.BACK
var _hands := {}             ## "L" | "R" -> {finger, palm, joints, press, wander, goal, next}

func setup(skeleton: Skeleton3D) -> void:
	_sk = skeleton
	for n: String in ["Spine", "L Thigh", "R Thigh", "Spine1", "Spine2", "Neck", "Head", "REye", "LEye", "L Clavicle", "R Clavicle", "L UpperArm", "R UpperArm", "L Forearm", "R Forearm", "L Hand", "R Hand"]:
		_b[n] = skeleton.find_bone("Bip01 " + n)
	_head_front = _rest_q("Head").inverse() * Vector3.BACK
	_chest_front = _rest_q("Spine2").inverse() * Vector3.BACK
	for side: String in ["L", "R"]:
		_hands[side] = _measure_hand(side)

## handset: where the handset is, seen from the head. The palm lies on its back, the index finger next to the earpiece.
func hold_handset(handset: Transform3D) -> void:
	var into := -handset.basis.z
	var along := handset.basis.y
	var finger := (into.cross(along) * 0.94 + along * 0.34).normalized()
	var frame := Basis(finger, into, finger.cross(into)) * (_hands["R"]["frame"] as Basis).inverse()
	ear_grip = Transform3D(frame.orthonormalized(), handset.origin - finger * 0.088 - into * 0.040)
	handset_grip = ear_grip.affine_inverse() * handset

func sip(rim: Vector3, lips: Vector3) -> void:
	_rim = rim
	_lips = lips
	sips = true

## A place given in the hand's own frame (x along the fingers, y out of the palm), as a child of the hand bone sees it.
func in_palm(side: String, at: Transform3D) -> Transform3D:
	return Transform3D(_hands[side]["frame"]) * at

func nod(yes := true) -> void:
	nod_kind = 1 if yes else 2
	nod_time = 0.0

func hand_pose(side: String) -> Transform3D:
	return _sk.get_bone_global_pose(_b[side + " Hand"])

func _process_modification_with_delta(delta: float) -> void:
	if _sk == null:
		return
	_phase = fmod(_phase + delta * breath_rate * TAU, TAU)
	_typing = move_toward(_typing, typing_goal, delta * 2.2)
	_left = move_toward(_left, left_hand_goal, delta * 2.0)
	_right = move_toward(_right, right_hand_goal, delta * 2.0)
	_tap = move_toward(_tap, tap_goal, delta * 4.0)
	_reach = move_toward(_reach, reach_goal, delta * 2.4)
	_ear = move_toward(_ear, ear_goal, delta * 2.0)
	_lean = lerpf(_lean, lean_goal, 1.0 - exp(-3.5 * delta))
	_side = lerpf(_side, side_goal, 1.0 - exp(-3.5 * delta))
	_slump = lerpf(_slump, slump_goal, 1.0 - exp(-1.5 * delta))
	nod_time += delta
	_torso(_stretch())
	_gaze(delta)
	if _typing > 0.001:
		_type(delta)
	if _reach > 0.001:
		var way := reach_point - _sk.get_bone_global_pose(_b["R UpperArm"]).origin
		var finger := Vector3(way.x, -0.25 * way.length(), way.z).normalized()
		var palm := (Vector3.DOWN - finger * finger.dot(Vector3.DOWN)).normalized()
		var over := Basis(finger, palm, finger.cross(palm)) * (_hands["R"]["frame"] as Basis).inverse()
		var w := smoothstep(0.0, 1.0, _reach)
		_arm("R", Transform3D(over.orthonormalized(), reach_point - finger * 0.085 - palm * 0.035), w, 0.35, w * 0.8)
	if sips:
		var hand := hand_pose("R")
		var miss := _sk.get_bone_global_pose(_b["Head"]) * _lips - hand * _rim
		var close := 1.0 - smoothstep(0.20, 0.36, miss.length())
		if close > 0.001:
			_arm("R", Transform3D(hand.basis, hand.origin + miss * close), 1.0, 0.0, 0.0)
	if _ear > 0.001:
		var w := smoothstep(0.0, 1.0, _ear)
		_arm("R", _sk.get_bone_global_pose(_b["Head"]) * ear_grip, w, 0.95, w)
		_curl("R", GRIP, w)

# ---------------------------------------------------------------- torso and head

## What the back has to add when the arm alone is too short: x forward, y to the left, z the right shoulder ahead.
func _stretch() -> Vector3:
	if _reach < 0.001:
		return Vector3.ZERO
	var hips := _sk.get_bone_global_pose(_b["Spine"]).origin
	var shoulder := _sk.get_bone_global_pose(_b["R UpperArm"]).origin
	var elbow := _sk.get_bone_global_pose(_b["R Forearm"]).origin
	var arm := shoulder.distance_to(elbow) + elbow.distance_to(_sk.get_bone_global_pose(_b["R Hand"]).origin) + 0.06
	shoulder.z += (shoulder.y - hips.y) * upright * maxf(_typing, sits_up)
	var way := reach_point - shoulder
	var short := (way.length() - arm) / 0.30
	var bend := clampf(short, 0.0, 1.0) * smoothstep(0.0, 1.0, _reach)
	var flat := Vector2(way.x, way.z).normalized()
	# Small people come further to the edge of the seat; they would not reach it by bending more.
	return Vector3(flat.y * BEND, flat.x * BEND, 0.5 + clampf(short - 1.0, 0.0, 1.2) * 0.65) * bend

func _torso(more: Vector3) -> void:
	var breath := sin(_phase) * 0.012 * breath_depth
	var up := upright * smoothstep(0.0, 1.0, maxf(_typing, sits_up))
	var lean := _lean + more.x
	var side := _side + more.y
	var round_back := _slump * 0.30 - breath * 0.6
	if stoop > 0.001:
		var l := _global_q("L UpperArm")
		var r := _global_q("R UpperArm")
		_turn("Spine1", _tilt(stoop * 0.35, 0.0))
		_turn("Spine2", _tilt(stoop * 0.60, 0.0))
		_turn("Neck", _tilt(stoop * 0.45, 0.0))
		_turn("Head", _tilt(stoop * -1.20, 0.0))
		_let_hang("L", l)
		_let_hang("R", r)
	if absf(lean) + absf(up) + absf(side) > 0.001:
		# The thighs hang on the lowest bone of the back. They stay where they are when the hips bend.
		var left := _global_q("L Thigh")
		var right := _global_q("R Thigh")
		_turn("Spine", _tilt(lean * 0.5 + up, side * 0.5))
		_set_global(_b["L Thigh"], left)
		_set_global(_b["R Thigh"], right)
	if more.z > 0.001:
		_sk.set_bone_pose_position(0, _sk.get_bone_pose_position(0) + Vector3(0, 0, more.z * 0.24))   # to the edge of the seat
	# The shoulder comes ahead by a turn about the back itself, however far that is bent.
	var spine := (_sk.get_bone_global_pose(_b["Neck"]).origin - _sk.get_bone_global_pose(_b["Spine1"]).origin).normalized()
	var twist := Quaternion(spine, more.z * 0.5)
	_turn("Spine1", _tilt(lean * 0.28 + round_back * 0.55, side * 0.28) * twist)
	_turn("Spine2", _tilt(lean * 0.22 + round_back * 0.45 - breath, side * 0.22) * twist)
	# The neck gives back what the back bends, or the chin would sink to the chest.
	_turn("Neck", _tilt((lean + up + round_back) * -0.55 + _slump * 0.38, side * -0.4))
	if absf(breath) > 0.0001:
		_turn("L Clavicle", Quaternion(Vector3.BACK, breath * 1.6))
		_turn("R Clavicle", Quaternion(Vector3.BACK, -breath * 1.6))

## An arm that hangs goes on hanging when the back bends, and a raised one goes with the shoulder.
func _let_hang(side: String, was: Quaternion) -> void:
	var upper: int = _b[side + " UpperArm"]
	var drop := _sk.get_bone_global_pose(upper).origin.y - _sk.get_bone_global_pose(_b[side + " Hand"]).origin.y
	_set_global(upper, _global_q(side + " UpperArm").slerp(was, smoothstep(0.10, 0.40, drop)))

static func _tilt(forward: float, left: float) -> Quaternion:
	var v := Vector3(forward, 0, -left)
	var angle := v.length()
	return Quaternion(v / angle, angle) if angle > 0.0001 else Quaternion.IDENTITY

func _gaze(delta: float) -> void:
	var head := _sk.get_bone_global_pose(_b["Head"])
	var chest := _angles(_sk.get_bone_global_pose(_b["Spine2"]).basis.orthonormalized() * _chest_front)
	var now := _angles(head.basis.orthonormalized() * _head_front)
	var eyes := head.origin + head.basis.orthonormalized() * (_head_front * 0.09) + Vector3(0, 0.09, 0)
	var to := look_point - eyes
	var want := _angles(to)
	var yaw := wrapf(want.x - chest.x, -PI, PI)
	var on := look_goal if absf(yaw) < GIVE_UP and to.length() > 0.15 else 0.0
	_look_w = move_toward(_look_w, on, delta * 1.8)
	var limited := Vector2(clampf(yaw, -HEAD_YAW, HEAD_YAW), clampf(want.y, -HEAD_DOWN, HEAD_UP))
	if _look_w < 0.02:
		_look = Vector2(wrapf(now.x - chest.x, -PI, PI), now.y)
	elif on > 0.0:
		_look = _look.lerp(limited, 1.0 - exp(-look_speed * delta))
	var w := smoothstep(0.0, 1.0, _look_w)
	var goal := Vector2(now.x + wrapf(chest.x + _look.x - now.x, -PI, PI) * w, lerpf(now.y, _look.y, w))
	if nod_time < 1.3:
		var swing := sin(nod_time / 1.3 * TAU * 2.0) * (1.0 - nod_time / 1.3)
		if nod_kind == 1:
			goal.y -= absf(swing) * 0.16
		else:
			goal.x += swing * 0.22
	if w > 0.001 or nod_time < 1.3:
		var all := (_aim(goal) * _aim(now).inverse()).normalized()
		var some := Quaternion.IDENTITY.slerp(all, 0.12)
		var most := Quaternion.IDENTITY.slerp(all, 0.5)
		_turn("Spine2", some)
		_turn("Neck", most * some.inverse())
		_turn("Head", all * most.inverse())
	if detail:
		_eyes(delta, want if on > 0.0 else goal, goal, w)

func _eyes(delta: float, want: Vector2, head: Vector2, w: float) -> void:
	_dart_time -= delta
	if _dart_time <= 0.0:
		_dart_time = randf_range(0.35, 2.2)
		_dart = Vector2(randfn(0.0, 0.05), randfn(0.0, 0.03)) * (0.45 if w > 0.5 else 1.6)
	var yaw := clampf(wrapf(want.x - head.x, -PI, PI) * w + _dart.x, -EYE_YAW, EYE_YAW)
	var pitch := clampf((want.y - head.y) * w + _dart.y, -EYE_PITCH, EYE_PITCH)
	eye_pitch = lerpf(eye_pitch, pitch, 1.0 - exp(-30.0 * delta))
	var frame := _global_q("Head") * _rest_q("Head").inverse()
	var turn := frame * _aim(Vector2(yaw, pitch)) * frame.inverse()
	_turn("LEye", turn)
	_turn("REye", turn)

# ---------------------------------------------------------------- hands

func _measure_hand(side: String) -> Dictionary:
	var hand := _sk.get_bone_global_rest(_b[side + " Hand"])
	var origin := func(f: String) -> Vector3: return _sk.get_bone_global_rest(_sk.find_bone("Bip01 %s %s" % [side, f])).origin
	var finger: Vector3 = ((origin.call("Finger2") as Vector3) - hand.origin).normalized()
	var across: Vector3 = ((origin.call("Finger1") as Vector3) - (origin.call("Finger4") as Vector3)).normalized()
	var palm := finger.cross(across).normalized()
	# With the arms hanging out to the side the palms face the body.
	var inward := Vector3.LEFT if side == "L" else Vector3.RIGHT
	if palm.dot(inward + Vector3.DOWN * 0.3) < 0.0:
		palm = -palm
	across = palm.cross(finger).normalized()
	var bend := finger.cross(palm).normalized()   # turns a finger towards the palm
	var joints: Array = []
	for f in FINGERS:
		var chain: Array = []
		for j: String in ["", "1", "2"]:
			var bone := _sk.find_bone("Bip01 %s %s%s" % [side, f, j])
			chain.append([bone, _sk.get_bone_rest(bone).basis.get_rotation_quaternion(), _sk.get_bone_global_rest(bone).basis.orthonormalized().inverse() * bend])
		joints.append(chain)
	var inv := hand.basis.orthonormalized().inverse()
	return {"frame": Basis(inv * finger, inv * palm, inv * finger.cross(palm)), "joints": joints, "press": [0.0, 0.0, 0.0, 0.0],
		"goal": [0.0, 0.0, 0.0, 0.0], "wander": Vector3.ZERO, "to": Vector3.ZERO, "next": randf() * 0.3}

func _type(delta: float) -> void:
	var w := smoothstep(0.0, 1.0, _typing)
	for side: String in ["L", "R"]:
		var out := 1.0 if side == "L" else -1.0
		var h: Dictionary = _hands[side]
		var share := w * smoothstep(0.0, 1.0, _left if side == "L" else _right)
		if share < 0.001:
			continue
		_strike(h, delta)
		var press: Array = h["press"]
		var hit: float = maxf(maxf(press[0], press[1]), maxf(press[2], press[3]))
		var ahead := Vector3(-out * 0.30, -0.10, 1.0).normalized()
		var down := (Vector3.DOWN + ahead * ahead.dot(Vector3.UP) - Vector3(out, 0, 0) * 0.12).normalized()
		var target := Basis(ahead, down, ahead.cross(down)) * (h["frame"] as Basis).inverse()
		var wrist: Vector3 = keys + Vector3(out * 0.098, 0.084 - hit * 0.008, -0.125) + h["wander"]
		_arm(side, Transform3D(target.orthonormalized(), wrist), share, 0.75, share)
		if detail:
			_curl(side, CURL, share, press)

func _curl(side: String, angles: Array, share: float, press: Array = []) -> void:
	var joints: Array = _hands[side]["joints"]
	for f in 4:
		var chain: Array = joints[f]
		for j in 3:
			var angle: float = angles[j]
			if j == 0 and not press.is_empty():
				angle += press[f] * 0.26 - _tap * 0.05
			var goal: Quaternion = (chain[j][1] as Quaternion) * Quaternion(chain[j][2] as Vector3, angle)
			_sk.set_bone_pose_rotation(chain[j][0], _sk.get_bone_pose_rotation(chain[j][0]).slerp(goal, share))

## Picks which finger comes down next. Hands take turns by chance, with short gaps as between words.
func _strike(h: Dictionary, delta: float) -> void:
	h["next"] -= delta
	if h["next"] <= 0.0 and _tap > 0.4:
		var f := randi() % 4
		h["goal"][f] = 1.0
		h["next"] = randf_range(0.09, 0.24) if randf() > 0.12 else randf_range(0.4, 0.9)
		h["to"] = Vector3(randf_range(-0.028, 0.028), 0.0, randf_range(-0.012, 0.022))
	h["wander"] = (h["wander"] as Vector3).lerp((h["to"] as Vector3) * _tap, 1.0 - exp(-9.0 * delta))
	for f in 4:
		h["press"][f] = move_toward(h["press"][f], h["goal"][f], delta * (22.0 if h["goal"][f] > 0.0 else 9.0))
		if h["press"][f] >= 0.98:
			h["goal"][f] = 0.0

## Two-bone reach. pole: how strongly the elbow is drawn down and out, or towards a point. grip: how strongly the hand
## takes the target's angle.
func _arm(side: String, target: Transform3D, w: float, pole: float, grip: float, elbow_to := Vector3.INF) -> void:
	var out := 1.0 if side == "L" else -1.0
	var upper: int = _b[side + " UpperArm"]
	var fore: int = _b[side + " Forearm"]
	var hand: int = _b[side + " Hand"]
	var a := _sk.get_bone_global_pose(upper).origin
	var b := _sk.get_bone_global_pose(fore).origin
	var hand_pose_now := _sk.get_bone_global_pose(hand)
	var c := hand_pose_now.origin
	var hand_q := hand_pose_now.basis.get_rotation_quaternion()
	var goal := c.lerp(target.origin, w)
	var l1 := a.distance_to(b)
	var l2 := b.distance_to(c)
	var dir := goal - a
	var d := clampf(dir.length(), absf(l1 - l2) + 0.02, (l1 + l2) * 0.995)
	dir = dir.normalized()
	var natural := (b - a) - dir * (b - a).dot(dir)
	var hint := Vector3(out * 0.55, -1.0, -0.35).normalized() if elbow_to == Vector3.INF else elbow_to - a
	hint -= dir * hint.dot(dir)
	var knee := (natural.normalized().lerp(hint.normalized(), pole * w)).normalized()
	var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var elbow := a + dir * (l1 * cos_a) + knee * (l1 * sqrt(1.0 - cos_a * cos_a))
	var first := Quaternion((b - a).normalized(), (elbow - a).normalized())
	_turn_bone(upper, first)
	var c1 := elbow + first * (c - b)
	var end := a + dir * d
	_turn_bone(fore, Quaternion((c1 - elbow).normalized(), (end - elbow).normalized()))
	# Half of the wrist's twist goes to the forearm, as in a real arm.
	var axis := (end - elbow).normalized()
	var wish := _sk.get_bone_global_pose(hand).basis.get_rotation_quaternion() if grip <= 0.0 else hand_q.slerp(target.basis.get_rotation_quaternion(), grip)
	var diff := wish * _sk.get_bone_global_pose(hand).basis.get_rotation_quaternion().inverse()
	if diff.w < 0.0:
		diff = -diff
	var twist := 2.0 * atan2(Vector3(diff.x, diff.y, diff.z).dot(axis), diff.w)
	_turn_bone(fore, Quaternion(axis, clampf(twist, -1.6, 1.6) * 0.5))
	_set_global(hand, wish)

# ---------------------------------------------------------------- bones

static func _angles(v: Vector3) -> Vector2:
	return Vector2(atan2(v.x, v.z), atan2(v.y, Vector2(v.x, v.z).length()))

static func _aim(a: Vector2) -> Quaternion:
	return Quaternion(Vector3.UP, a.x) * Quaternion(Vector3.RIGHT, -a.y)

func _rest_q(bone: String) -> Quaternion:
	return _sk.get_bone_global_rest(_b[bone]).basis.get_rotation_quaternion()

func _global_q(bone: String) -> Quaternion:
	return _sk.get_bone_global_pose(_b[bone]).basis.get_rotation_quaternion()

func _turn(bone: String, q: Quaternion) -> void:
	_turn_bone(_b[bone], q)

## Turns a bone about its own origin, by a rotation given in skeleton space.
func _turn_bone(bone: int, q: Quaternion) -> void:
	_set_global(bone, q * _sk.get_bone_global_pose(bone).basis.get_rotation_quaternion())

func _set_global(bone: int, q: Quaternion) -> void:
	var p := _sk.get_bone_parent(bone)
	_sk.set_bone_pose_rotation(bone, (_sk.get_bone_global_pose(p).basis.get_rotation_quaternion().inverse() * q).normalized())
