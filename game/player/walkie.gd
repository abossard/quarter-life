extends Node3D
## The walkie-talkie in the person's left hand: brass, bakelite, a needle that follows the voice, and a lamp. It comes up
## while the line to the manager is open, waits lower down while the manager thinks, and goes away by itself.

const Crowbar := preload("res://player/crowbar.gd")

const VIEW_LAYER := 1 << 18     ## its own light shines on nothing else
const WRIST := Vector3(-0.013, -0.038, 0.049)

## Poses in camera space: the hand, its rotation in degrees, the elbow.
const TALK := [Vector3(-0.165, -0.195, -0.43), Vector3(-6, 24, 9), Vector3(-0.34, -0.52, 0.10)]
const WAIT := [Vector3(-0.235, -0.285, -0.45), Vector3(4, 12, 14), Vector3(-0.38, -0.62, 0.10)]
const AWAY := [Vector3(-0.30, -0.66, -0.34), Vector3(38, -8, 12), Vector3(-0.42, -0.98, 0.15)]

var player: Player
var goal := "away"              ## "away" | "talk" | "wait"
var level := 0.0                ## 0 to 1: how loud the voice is that it hears
var on_air := false

var _hand := Node3D.new()
var _sleeve := Node3D.new()
var _arm := Skeleton3D.new()
var _light := OmniLight3D.new()
var _needle := Node3D.new()
var _aerial := Node3D.new()
var _lamp := MeshInstance3D.new()
var _lamp_mat := StandardMaterial3D.new()
var _bars: Array[MeshInstance3D] = []
var _pose := AWAY
var _swing := 0.0
var _lag := Vector2.ZERO
var _last_look := Vector2.ZERO

func _ready() -> void:
	add_child(_hand)
	add_child(_sleeve)
	_make_arm()
	_make_set()
	for mi: MeshInstance3D in _hand.find_children("*", "MeshInstance3D", true, false) + _sleeve.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.layers = 1 | VIEW_LAYER
		mi.lod_bias = 100.0
		for i in mi.mesh.get_surface_count():
			mi.set_surface_override_material(i, Crowbar.view_material(mi.get_active_material(i)))
	_lamp_mat = _lamp.get_surface_override_material(0)
	_light.light_cull_mask = VIEW_LAYER
	_light.position = Vector3(0.25, 0.35, 0.10)
	_light.omni_range = 2.2
	_light.light_energy = 0.6
	_light.light_color = Color("#FFD9B0")
	_light.light_volumetric_fog_energy = 0.0
	add_child(_light)
	visible = false

func is_up() -> bool:
	return visible

func _process(delta: float) -> void:
	var want: Array = {"talk": TALK, "wait": WAIT}.get(goal, AWAY)
	if player.is_held() and goal != "talk":
		want = AWAY
	if not visible and want == AWAY:
		return
	var w := 1.0 - exp(-(11.0 if want != AWAY else 7.0) * delta)
	_pose = [_pose[0].lerp(want[0], w), _pose[1].lerp(want[1], w), _pose[2].lerp(want[2], w)]
	visible = want != AWAY or (_pose[0] as Vector3).distance_to(AWAY[0]) > 0.02
	var look := Vector2(player.yaw, player.pitch)
	var turn := Vector2(wrapf(look.x - _last_look.x, -PI, PI), look.y - _last_look.y) / maxf(delta, 0.001)
	_last_look = look
	_lag = _lag.lerp(turn.limit_length(5.0), 1.0 - exp(-11.0 * delta))
	var phase := player.stride * PI
	var step := Vector3(cos(phase) * 0.010, -absf(cos(phase)) * 0.014, 0) * player.bob
	var breath := 0.0 if Settings.calm else sin(Store.played * 1.4 + 1.0) * 0.0022
	_hand.position = _pose[0] + step + Vector3(_lag.x * 0.010, -_lag.y * 0.010 + breath, 0)
	_hand.rotation_degrees = _pose[1] + Vector3(_lag.y * 1.4, _lag.x * 2.0, _lag.x * 1.2)
	_bend_wrist(_pose[2])
	_swing = lerpf(_swing, level, 1.0 - exp(-(26.0 if level > _swing else 9.0) * delta))
	_needle.rotation.z = lerpf(0.85, -0.85, clampf(_swing * 1.05, 0.0, 1.0))
	_aerial.rotation.z = _lag.x * 0.02
	_lamp_mat.emission_energy_multiplier = Mats.energy(5.0 if on_air else 0.15)
	for i in _bars.size():
		_bars[i].visible = on_air and _swing * _bars.size() > i + 0.2

## The sleeve runs from the wrist to the elbow, whatever the hand does.
func _bend_wrist(elbow: Vector3) -> void:
	var wrist := _hand.transform * WRIST
	var z := (elbow - wrist).normalized()
	var x := _hand.basis.y.cross(z).normalized()
	# The arm is the right one, seen in a mirror.
	_sleeve.transform = Transform3D(Basis(-x, z.cross(x), z * 1.8), wrist - z * 0.012)
	_arm.set_bone_pose_rotation(1, Quaternion(Vector3.BACK, (z * _hand.basis) * Vector3(-1, 1, 1)))

func _make_arm() -> void:
	var mirror := Node3D.new()
	mirror.scale.x = -1.0
	_hand.add_child(mirror)
	Crowbar.build_arm(mirror, _sleeve, _arm)

## The grip lies along Y through the fist; the box stands on it with its face to you (+Z).
func _make_set() -> void:
	var k := MeshKit.new()
	var brass := Mats.plain(Color("#B98638"), 0.32, 1.0)
	var worn := Mats.plain(Color("#8A6428"), 0.45, 1.0)
	var shell := Mats.plain(Color("#1C1512"), 0.28)
	var rubber := Mats.plain(Color("#141414"), 0.8)
	k.cylinder(rubber, Vector3(0, -0.060, 0), 0.0135, 0.125, 18, 0.003)
	for i in 7:
		k.push(Transform3D(Basis.IDENTITY, Vector3(0, -0.050 + i * 0.012, 0)))
		k.torus(shell, 0.0135, 0.0016, 18, 6)
		k.pop()
	k.cylinder(brass, Vector3(0, -0.068, 0), 0.0155, 0.010, 20, 0.003)
	k.cylinder(brass, Vector3(0, 0.060, 0), 0.0165, 0.010, 20, 0.002)
	# The box: bakelite between two brass caps.
	k.box(shell, Vector3(0, 0.131, 0), Vector3(0.078, 0.118, 0.036), 0.007)
	k.box(brass, Vector3(0, 0.075, 0), Vector3(0.083, 0.010, 0.041), 0.003)
	k.box(brass, Vector3(0, 0.191, 0), Vector3(0.083, 0.012, 0.041), 0.004)
	for x: float in [-0.036, 0.036]:
		for y: float in [0.085, 0.178]:
			k.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(x, y, 0.0178)))
			k.lathe(brass, PackedVector2Array([Vector2(0.0036, 0.0), Vector2(0.0030, 0.0016), Vector2(0.0, 0.0022)]), 10)
			k.pop()
	# The mouthpiece: a ring of brass over a black net with holes.
	k.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0.106, 0.018)))
	k.torus(brass, 0.021, 0.0022, 32, 8)
	k.cylinder(rubber, Vector3.ZERO, 0.0205, 0.0014, 28)
	k.pop()
	for ring: Array in [[0.0, 1], [0.0070, 6], [0.0138, 12]]:
		for i: int in ring[1]:
			var a := TAU * i / float(ring[1])
			k.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(cos(a) * ring[0], 0.106 + sin(a) * ring[0], 0.0196)))
			k.torus(worn, 0.0021, 0.0006, 10, 5)
			k.pop()
	# The dial.
	k.box(brass, Vector3(-0.010, 0.158, 0.0178), Vector3(0.050, 0.034, 0.004), 0.0012)
	k.box(Mats.glow(Color("#FFE2A8"), 0.85), Vector3(-0.010, 0.158, 0.0196), Vector3(0.044, 0.028, 0.0012), 0.0)
	for i in 9:
		var a := lerpf(-0.85, 0.85, i / 8.0)
		var c := Vector3(-0.010 + sin(a) * 0.0195, 0.1475 + cos(a) * 0.0195, 0.0204)
		k.push(Transform3D(Basis(Vector3.BACK, -a), c))
		k.box(Mats.plain(Color("#8E1A10") if i > 6 else Color("#2A2018"), 0.8), Vector3.ZERO, Vector3(0.0009, 0.0042, 0.0003), 0.0)
		k.pop()
	# Knobs on top, and the button that the thumb lies on.
	k.cylinder(brass, Vector3(-0.024, 0.197, 0), 0.0085, 0.010, 20, 0.002)
	k.cylinder(worn, Vector3(-0.006, 0.197, 0), 0.0055, 0.007, 16, 0.001)
	k.box(Mats.plain(Color("#B5391B"), 0.45), Vector3(0.0415, 0.112, 0.0), Vector3(0.005, 0.030, 0.014), 0.002)
	k.cylinder(brass, Vector3(0.027, 0.197, 0), 0.0070, 0.016, 18, 0.002)
	_hand.add_child(k.instance("Set"))
	var hand := MeshKit.new()
	hand.box(Mats.plain(Color("#1A0F08"), 0.6), Vector3(0, 0.0095, 0), Vector3(0.0010, 0.019, 0.0004), 0.0)
	_needle.position = Vector3(-0.010, 0.1475, 0.0208)
	_needle.add_child(hand.instance("Needle"))
	_hand.add_child(_needle)
	var whip := MeshKit.new()
	var y := 0.0
	for part: Array in [[0.0034, 0.075], [0.0026, 0.070], [0.0018, 0.065]]:
		whip.cylinder(brass, Vector3(0, y, 0), part[0], part[1], 10)
		y += part[1]
	whip.sphere(brass, Vector3(0, y, 0), 0.0042, 10)
	_aerial.position = Vector3(0.027, 0.212, 0)
	_aerial.add_child(whip.instance("Aerial"))
	_hand.add_child(_aerial)
	# Lamp and five lights that climb with the voice.
	var bead := SphereMesh.new()
	bead.radius = 0.0048
	bead.height = 0.0096
	_lamp.mesh = bead
	_lamp.position = Vector3(0.027, 0.166, 0.0180)
	bead.material = Mats.glow(Color("#FF3A1C"), 5.0)
	_hand.add_child(_lamp)
	for i in 5:
		var b := MeshInstance3D.new()
		var m := BoxMesh.new()
		m.size = Vector3(0.0050, 0.0046, 0.0016)
		m.material = Mats.glow(Color("#FF8A1E") if i < 4 else Color("#FF3A1C"), 3.2)
		b.mesh = m
		b.position = Vector3(-0.031, 0.084 + i * 0.0088, 0.0188)
		_hand.add_child(b)
		_bars.append(b)
