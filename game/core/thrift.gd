class_name Thrift
extends Node
## Leaves out what nobody can make out from where they stand, for the renderer of browsers, where every lamp, every small thing
## and every line of letters costs a call of its own. Moods.make() starts it; from then on it sees to each new node once.
## A node that says itself how far it is seen is left alone.

const SMALL := 7.5          ## metres; lamps that reach less far go out in the distance
const LETTERS := 130.0      ## times their height: there they are four pixels high
const THINGS := 100.0       ## times their length: there they are six pixels long
const TINY := 0.4           ## metres; longer things are always there
const A_FRAME := 250        ## nodes looked at in one frame
const GROWN := 3.0          ## seconds after which what comes in by growing has its size

static var _one: Thrift

var _new: Array[Node] = []
var _small: Array[Array] = []      ## [when, node]: still so small that they may be growing
var _clock := 0.0

static func begin() -> void:
	if not Moods.plain() or is_instance_valid(_one):
		return
	_one = Thrift.new()
	_one.name = "Thrift"
	(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(_one)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for n in get_tree().root.find_children("*", "VisualInstance3D", true, false):
		_note(n)
	get_tree().node_added.connect(_note)

func _note(n: Node) -> void:
	if n is OmniLight3D or n is SpotLight3D or n is Label3D or n is MeshInstance3D:
		_new.append(n)

## A frame later, when whoever made the node has said the rest about it.
func _process(delta: float) -> void:
	_clock += delta
	for i in mini(A_FRAME, _new.size()):
		var n: Variant = _new.pop_back()
		if is_instance_valid(n) and (n as Node).is_inside_tree():
			if n is GeometryInstance3D and _scale_of(n) < 0.3:
				_small.append([_clock + GROWN, n])
			else:
				see_to(n)
	while not _small.is_empty() and float(_small[0][0]) < _clock:
		var n: Variant = _small.pop_front()[1]
		if is_instance_valid(n) and (n as Node).is_inside_tree():
			see_to(n)

static func see_to(n: Node) -> void:
	var lamp := n as Light3D
	if lamp:
		var reach := (lamp as OmniLight3D).omni_range if lamp is OmniLight3D else (lamp as SpotLight3D).spot_range if lamp is SpotLight3D else 0.0
		if not lamp.distance_fade_enabled and reach > 0.0 and reach < SMALL:
			lamp.distance_fade_enabled = true
			lamp.distance_fade_begin = 8.0 + reach * 2.0
			lamp.distance_fade_length = 6.0
		return
	var thing := n as GeometryInstance3D
	if thing == null or thing.visibility_range_end > 0.0:
		return
	var letters := thing as Label3D
	if letters:
		# Signs over heads turn to the eye, and look after themselves.
		if letters.billboard == BaseMaterial3D.BILLBOARD_DISABLED and not letters.no_depth_test:
			letters.visibility_range_end = maxf(letters.font_size * letters.pixel_size * _scale_of(letters) * LETTERS, 5.0)
		return
	var mesh := (thing as MeshInstance3D).mesh if thing is MeshInstance3D else null
	if mesh == null or (thing as MeshInstance3D).skin or thing.custom_aabb.size != Vector3.ZERO:
		return
	var long := mesh.get_aabb().get_longest_axis_size() * _scale_of(thing)
	if long > 0.0 and long < TINY:
		thing.visibility_range_end = maxf(long * THINGS, 5.0)

static func _scale_of(n: Node3D) -> float:
	var s := n.global_basis.get_scale().abs()
	return s[s.max_axis_index()]
