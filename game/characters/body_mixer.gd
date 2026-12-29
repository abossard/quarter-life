class_name BodyMixer
extends RefCounted
## Plays clips on one skeleton through an AnimationTree that is stepped by hand.
##
##   base    the whole body, three slots, so that a cross-fade may be interrupted by the next one
##   upper   spine, head and arms over the base: gestures of someone who sits or walks
##   phone   the right arm over both: the handset at the ear

const BASE := ["b0", "b1", "b2"]
const UPPER := ["u0", "u1"]
const UPPER_BONES: Array[String] = ["Bip01 Spine1", "Bip01 Spine2", "Bip01 Neck", "Bip01 Head"]

var tree := AnimationTree.new()
var base_clip := &""
var upper_clip := &""
var pace := 1.0           ## of everything that play and upper start; old people move slower

var _library: AnimationLibrary
var _root := AnimationNodeBlendTree.new()
var _weights := {"b0": 1.0, "b1": 0.0, "b2": 0.0, "u0": 1.0, "u1": 0.0}
var _nodes := {}          ## slot -> AnimationNodeAnimation
var _live := {&"base": "b0", &"upper": "u0"}
var _fade := {&"base": 0.0, &"upper": 0.0}       ## progress 0..1 of the running cross-fade
var _fade_rate := {&"base": 0.0, &"upper": 0.0}  ## 1 / seconds, 0 when none runs
var _amount := {&"upper": 0.0, &"phone": 0.0}
var _amount_goal := {&"upper": 0.0, &"phone": 0.0}
var _amount_rate := {&"upper": 4.0, &"phone": 4.0}
var _sent := {}

func _init(owner: Node3D, skeleton: Skeleton3D, library: AnimationLibrary) -> void:
	_library = library
	for slot: String in BASE + UPPER + ["p0"]:
		var a := AnimationNodeAnimation.new()
		a.animation = &"idle_a"
		_nodes[slot] = a
		_root.add_node(slot, a)
		_root.add_node(slot + "_rate", AnimationNodeTimeScale.new())
		_root.add_node(slot + "_seek", AnimationNodeTimeSeek.new())
		_root.connect_node(slot + "_rate", 0, slot)
		_root.connect_node(slot + "_seek", 0, slot + "_rate")
	_blend("b01", "b0_seek", "b1_seek")
	_blend("b012", "b01", "b2_seek")
	_blend("u01", "u0_seek", "u1_seek")
	_blend("with_upper", "b012", "u01", _bones(skeleton, UPPER_BONES, ["L", "R"]))
	_blend("with_phone", "with_upper", "p0_seek", _bones(skeleton, [], ["R"]))
	_root.connect_node("output", 0, "with_phone")
	(_nodes["p0"] as AnimationNodeAnimation).animation = &"phone_listen"
	tree.name = "AnimationTree"
	tree.add_animation_library(&"", library)
	tree.tree_root = _root
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	owner.add_child(tree)
	tree.root_node = tree.get_path_to(owner)
	tree.active = true

func _blend(name: String, first: String, second: String, only: Array[NodePath] = []) -> void:
	var node := AnimationNodeBlend2.new()
	if not only.is_empty():
		node.filter_enabled = true
		for path in only:
			node.set_filter_path(path, true)
	_root.add_node(name, node)
	_root.connect_node(name, 0, first)
	_root.connect_node(name, 1, second)

static func _bones(skeleton: Skeleton3D, names: Array[String], arms: Array[String]) -> Array[NodePath]:
	var out: Array[NodePath] = []
	for n in names:
		out.append(NodePath("Skeleton3D:" + n))
	for side in arms:
		for b in skeleton.get_bone_count():
			var bone := skeleton.get_bone_name(b)
			if bone.begins_with("Bip01 %s " % side) and not bone.right(5) in ["Thigh", " Calf", " Foot", " Toe0"]:
				out.append(NodePath("Skeleton3D:" + bone))
	return out

func length(clip: StringName) -> float:
	return _library.get_animation(clip).length

func clip(id: StringName) -> Animation:
	return _library.get_animation(id)

## Fades the whole body to a clip and returns its length in seconds at that rate.
func play(id: StringName, fade := 0.4, rate := 1.0, from := 0.0) -> float:
	base_clip = id
	return _start(&"base", BASE, id, fade, rate, from)

## Fades a gesture in over the base. upper_off ends it.
func upper(id: StringName, fade := 0.35, rate := 1.0, from := 0.0, amount := 1.0) -> float:
	upper_clip = id
	_amount_goal[&"upper"] = amount
	_amount_rate[&"upper"] = 1.0 / maxf(fade, 0.01)
	return _start(&"upper", UPPER, id, 0.01 if _amount[&"upper"] < 0.02 else fade, rate, from)

func upper_off(fade := 0.4) -> void:
	upper_clip = &""
	_amount_goal[&"upper"] = 0.0
	_amount_rate[&"upper"] = 1.0 / maxf(fade, 0.01)

func phone(on: bool, talking := false, fade := 0.5) -> void:
	_amount_goal[&"phone"] = 1.0 if on else 0.0
	_amount_rate[&"phone"] = 1.0 / maxf(fade, 0.01)
	if on and _amount[&"phone"] < 0.02:
		(_nodes["p0"] as AnimationNodeAnimation).animation = &"phone_talk_a" if talking else &"phone_listen"
		tree.set("parameters/p0_seek/seek_request", randf_range(4.0, 12.0))

func set_rate(rate: float) -> void:
	_send("parameters/%s_rate/scale" % _live[&"base"], rate)

func advance(delta: float) -> void:
	_step(&"base", BASE, delta)
	_step(&"upper", UPPER, delta)
	for layer: StringName in _amount:
		_amount[layer] = move_toward(_amount[layer], _amount_goal[layer], _amount_rate[layer] * delta)
	var w0: float = _weights["b0"]
	var w1: float = _weights["b1"]
	_send("parameters/b01/blend_amount", w1 / (w0 + w1) if w0 + w1 > 0.001 else 0.0)
	_send("parameters/b012/blend_amount", _weights["b2"])
	_send("parameters/u01/blend_amount", _weights["u1"])
	_send("parameters/with_upper/blend_amount", smoothstep(0.0, 1.0, _amount[&"upper"]))
	_send("parameters/with_phone/blend_amount", smoothstep(0.0, 1.0, _amount[&"phone"]))
	tree.advance(delta)

func _start(layer: StringName, slots: Array, id: StringName, fade: float, rate: float, from: float) -> float:
	var slot: String = slots[0]
	for s: String in slots:
		if s != _live[layer] and (slot == _live[layer] or _weights[s] < _weights[slot]):
			slot = s
	_live[layer] = slot
	(_nodes[slot] as AnimationNodeAnimation).animation = id
	_send("parameters/%s_rate/scale" % slot, rate * pace)
	tree.set("parameters/%s_seek/seek_request" % slot, from)
	_fade[layer] = 0.0
	_fade_rate[layer] = 1.0 / maxf(fade, 0.001)
	return (length(id) - from) / maxf(rate * pace, 0.01)

## Raises the live slot along a smooth curve and lowers the others in proportion, so that the sum stays 1.
func _step(layer: StringName, slots: Array, delta: float) -> void:
	if _fade_rate[layer] == 0.0:
		return
	var before := smoothstep(0.0, 1.0, _fade[layer])
	_fade[layer] = minf(_fade[layer] + delta * _fade_rate[layer], 1.0)
	var after := smoothstep(0.0, 1.0, _fade[layer])
	var live: String = _live[layer]
	if _fade[layer] >= 1.0:
		_fade_rate[layer] = 0.0
		for s: String in slots:
			_weights[s] = 1.0 if s == live else 0.0
		return
	var keep := (1.0 - after) / maxf(1.0 - before, 0.0001)
	var sum := 0.0
	for s: String in slots:
		if s != live:
			_weights[s] *= keep
			sum += _weights[s]
	_weights[live] = 1.0 - sum

func _send(parameter: String, value: float) -> void:
	if _sent.get(parameter, INF) != value:
		_sent[parameter] = value
		tree.set(parameter, value)
