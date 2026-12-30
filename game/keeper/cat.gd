class_name OfficeCat
extends Node3D
## It sleeps on the ledger. It breathes, an ear turns to whoever comes near, and close by one hears that it approves.

const MODEL := "res://keeper/models/cat.glb"      ## loaded late: at the very first import there is no such scene yet
const SHELLS := 22

var _fur: ShaderMaterial
var _ears := {}                 ## "L", "R" -> the fur and the inside, which turn together
var _rest := {}                 ## node -> how it lies
var _time := 0.0
var _twitch := 4.0
var _purr: AudioStreamPlayer3D

func build() -> void:
	name = "Cat"
	var model := (load(MODEL) as PackedScene).instantiate() as Node3D
	add_child(model)
	_fur = ShaderMaterial.new()
	_fur.shader = preload("res://keeper/fur.gdshader")
	var looks := {"line": Mats.plain(Color("#2A130A"), 0.6), "nose": Mats.plain(Color("#D2777A"), 0.35), "whisker": Mats.plain(Color("#F3EBDD"), 0.5), "ear": _ear_skin()}
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var kind := (mi.mesh.surface_get_material(0) as Material).resource_name if mi.mesh.surface_get_material(0) else "fur"
		var part := mi as Node3D
		var ear := mi.name.begins_with("Ear")
		if ear or mi.name.begins_with("Lining"):
			var which := str(mi.name).right(1)
			part = _grow(mi, 9) if ear else mi
			_ears.get_or_add(which, []).append(part)
			_rest[part] = part.basis
		if kind == "fur":
			if not ear:
				_grow(mi, SHELLS if Settings.quality > 0 else 12)
			continue
		mi.material_override = looks.get(kind)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _ear_skin() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.9
	m.backlight_enabled = true
	m.backlight = Color("#6A2418")
	return m

func _grow(skin: MeshInstance3D, n: int) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.use_colors = true        # OpenGL multiplies the colours of the skin with them, and without any they are black
	many.mesh = skin.mesh
	many.instance_count = n
	for i in n:
		many.set_instance_transform(i, Transform3D.IDENTITY)
		many.set_instance_color(i, Color.WHITE)
		many.set_instance_custom_data(i, Color(i / float(n - 1), 0, 0, 0))
	var coat := MultiMeshInstance3D.new()
	coat.multimesh = many
	coat.material_override = _fur
	coat.transform = skin.transform
	coat.visibility_range_end = 14.0
	skin.get_parent().add_child(coat)
	skin.queue_free()
	return coat

func _process(delta: float) -> void:
	_time += delta
	# In, a rest, out, a longer rest.
	_fur.set_shader_parameter("breath", pow(0.5 + 0.5 * sin(_time * 1.55), 1.4))
	_twitch -= delta
	if _twitch < 0.0:
		_twitch = randf_range(3.0, 11.0) if _nearest() > 2.2 else randf_range(1.2, 4.0)
		for node: Node3D in _ears.get("LR"[randi() % 2], []):
			var t := create_tween()
			for a: float in [0.38, -0.10, 0.22, 0.0]:
				t.tween_property(node, "basis", Basis(Vector3.UP, a) * _rest[node], 0.07)
	_hum()

func _nearest() -> float:
	var eye := get_viewport().get_camera_3d()
	return eye.global_position.distance_to(global_position) if eye else INF

func _hum() -> void:
	var near := _nearest() < 1.7
	if near and _purr == null:
		_purr = AudioStreamPlayer3D.new()
		_purr.stream = purr()
		_purr.bus = &"World" if AudioServer.get_bus_index(&"World") >= 0 else &"Master"
		_purr.unit_size = 0.6
		_purr.max_distance = 4.0
		_purr.volume_db = -14.0
		add_child(_purr)
		_purr.play()
	elif not near and _purr:
		var gone := _purr
		_purr = null
		var t := create_tween()
		t.tween_property(gone, "volume_db", -60.0, 1.2)
		t.tween_callback(gone.queue_free)

static var _purring: AudioStreamWAV

## Twenty-six small knocks a second, brighter on the way in than on the way out. Four seconds that close on themselves.
static func purr() -> AudioStreamWAV:
	if _purring:
		return _purring
	const RATE := 11025
	const LONG := RATE * 4
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var data := PackedByteArray()
	data.resize(LONG * 2)
	var low := 0.0
	var lower := 0.0
	for i in LONG:
		var t := i / float(RATE)
		var way := fposmod(t, 2.0)
		var inwards := way < 0.9
		var swell := sin(PI * (way / 0.9 if inwards else (way - 0.9) / 1.1))
		var beat := pow(0.5 + 0.5 * sin(TAU * 26.0 * t), 5.0)
		low += (rng.randf_range(-1.0, 1.0) - low) * (0.16 if inwards else 0.09)
		lower += (low - lower) * 0.35
		var v := lower * beat * swell * (2.2 if inwards else 3.0) + sin(TAU * 52.0 * t) * beat * swell * 0.10
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 30000.0))
	_purring = AudioStreamWAV.new()
	_purring.format = AudioStreamWAV.FORMAT_16_BITS
	_purring.mix_rate = RATE
	_purring.data = data
	_purring.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_purring.loop_end = LONG
	return _purring
