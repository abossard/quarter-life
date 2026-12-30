class_name TerminalScreen
extends Node3D
## A CRT that shows a pane. Owner: station module.
## Origin: middle of the glass. The glass faces +Z, to the person at the desk.

enum { PANE, SAVER, CARRIER_LOST }

const GLASS := Vector2(0.56, 0.41)
const SAFE := Vector2(0.512, 0.366)      ## what the round corners of the tube leave for text
const BULGE := 0.028
const MODELS: Array[String] = ["crt_office", "crt_terminal", "crt_iron"]
const BADGE: Array[Vector3] = [Vector3(-0.235, -0.2685, 0.0572), Vector3(-0.215, -0.276, 0.0692), Vector3(-0.19, -0.265, 0.0392)]
const TOP: Array[float] = [0.2605, 0.284, 0.265]          ## height of the flat top
const LED: Array[Vector3] = [Vector3(0.255, -0.2685, 0.059), Vector3(0.25, -0.276, 0.07), Vector3(0.25, -0.265, 0.042)]
const STRETCH := 1.18                    ## how far a cell may leave its natural shape to fill the glass
const BUDGET := 2200                     ## microseconds a frame for all screens together
const BUDGET_READING := 7000
const AGAIN := 2.0                       ## seconds between two attempts to find a slot for a glyph
const TURN := 30                         ## frames after which a screen with much to draw lets the next one go on
const GLASS_LAYER := 1 << 19
const NOTICE := "\n\n\n\u001b[1m         NO CARRIER\u001b[0m\n\n    the process has left\n        the building"

var window_id := ""
var style := 0
var glow := Color.BLACK                  ## what the screen throws into the room now

var _grid := TermGrid.new()
var _mat: ShaderMaterial
var _light: OmniLight3D
var _led: MeshInstance3D
var _valves: MeshInstance3D
var _mode := SAVER
var _kind := "agent"
var _latest := {}
var _rev := -1
var _wait_until := 0.0
var _again_at := 0.0
var _power := 1.0
var _level := 1.0
var _reading := false
var _resting := false                    ## the screen saver runs over the pane
var _parsing := false
var _glowing := 0.0                      ## what the shader knows of TermGrid.glow_left()
var _tween: Tween

static var _queue: Array[TerminalScreen] = []
static var _pumped := -1
static var _turn := 0                    ## frames that the first in the queue has had
static var _glass: ArrayMesh

## Builds the tube. style is an index in MODELS; shell a material for the case; phosphor the colour of plain text.
func build(new_style: int, shell: Material = null, phosphor := Color("#D4DCE2"), seed := 0.0) -> void:
	for c in get_children():
		c.queue_free()
	style = new_style
	var case := StationKit.make(MODELS[style], {} if shell == null else {"shell": shell})
	add_child(case)
	_valves = case.get_node_or_null("Valves")
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://station/term/crt.gdshader")
	GlyphAtlas.ensure()
	_mat.set_shader_parameter("atlas", GlyphAtlas.texture)
	_mat.set_shader_parameter("mark", preload("res://station/textures/mark.png"))
	_mat.set_shader_parameter("aspect", GLASS.x / GLASS.y)
	_mat.set_shader_parameter("seed", seed)
	_mat.set_shader_parameter("phosphor", phosphor)
	_mat.set_shader_parameter("calm", 1.0 if Settings.calm else 0.0)
	_grid.fg = phosphor.to_rgba32() >> 24 & 255 | (phosphor.to_rgba32() >> 16 & 255) << 8 | (phosphor.to_rgba32() >> 8 & 255) << 16
	var paper := phosphor * 0.045
	_grid.bg = roundi(paper.r * 255.0) | roundi(paper.g * 255.0) << 8 | roundi(paper.b * 255.0) << 16
	var tube := MeshInstance3D.new()
	tube.name = "Glass"
	tube.mesh = _glass_mesh()
	tube.material_override = _mat
	tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tube.layers = GLASS_LAYER                    # its own light must not mirror in it
	add_child(tube)
	_led = MeshInstance3D.new()
	var dot := SphereMesh.new()
	dot.radius = 0.0034
	dot.height = 0.0068
	dot.radial_segments = 8
	dot.rings = 4
	_led.mesh = dot
	_led.position = LED[style]
	_led.material_override = StationKit.surface("led_green")
	add_child(_led)
	_light = OmniLight3D.new()
	_light.position = Vector3(0, -0.02, 0.26)
	_light.omni_range = 1.7
	_light.omni_attenuation = 1.3
	_light.light_size = 0.1
	_light.light_specular = 0.2
	_light.light_cull_mask = 0xFFFFFFFF & ~GLASS_LAYER
	_light.light_volumetric_fog_energy = 0.6
	_light.distance_fade_enabled = true
	_light.distance_fade_begin = 11.0
	_light.distance_fade_length = 3.0
	add_child(_light)
	_apply_power(_power)
	_show_mode()

func _ready() -> void:
	if _mat == null:
		build(0)
	Bus.terminal_opened.connect(func(id: String) -> void: if id == window_id: set_reading(true))
	Bus.terminal_closed.connect(func(id: String) -> void: if id == window_id: set_reading(false))
	Settings.changed.connect(func(key: String) -> void: if key == "calm": _mat.set_shader_parameter("calm", 1.0 if Settings.calm else 0.0))

func _enter_tree() -> void:
	if _parsing:
		_queue.push_back(self)

func _exit_tree() -> void:
	_queue.erase(self)

## Takes a `screen` message. Cheap: the work is done later, a few lines a frame.
func show_screen(screen: Dictionary) -> void:
	var rev := int(screen.get("rev", -1))
	if screen.is_empty() or (rev >= 0 and rev == _rev and _mode == PANE):
		return
	_rev = rev
	_latest = screen
	set_process(true)

## kind: "agent", "process" or "shell". A dormant shell is dim, an exited pane has no carrier.
func set_kind(kind: String, exited := false) -> void:
	_kind = "exited" if exited else kind
	var wanted := 0.62 if _kind == "shell" else 1.0
	if wanted != _level:
		_level = wanted
		_mat.set_shader_parameter("level", _level)
	if exited:
		if _mode != CARRIER_LOST:
			_mode = CARRIER_LOST
			_grid.set_content(NOTICE, 28, 10)
			_enqueue()
			_show_mode()
	elif _mode == CARRIER_LOST:
		_mode = SAVER
		_rev = -1
		_show_mode()
		if not _latest.is_empty():
			set_process(true)
	else:
		_relight()

## Warms the tube up or lets the picture collapse. at_once skips the show.
func set_power(on: bool, at_once := false) -> void:
	var target := 1.0 if on else 0.0
	if _tween:
		_tween.kill()
	if at_once or not is_inside_tree():
		_apply_power(target)
		return
	_tween = create_tween()
	_tween.tween_method(_apply_power, _power, target, (0.95 if on else 0.5) * absf(target - _power))

## The screen saver, while somebody sleeps in front of it. The pane goes on behind it, and whoever reads it full size sees the pane.
func set_resting(on: bool) -> void:
	if on == _resting:
		return
	_resting = on
	_show_mode()

## What is on the glass now: PANE, SAVER or CARRIER_LOST.
func showing() -> int:
	return SAVER if _resting and not _reading and _mode == PANE else _mode

## A calm, still picture for someone who reads the pane full size.
func set_reading(on: bool) -> void:
	_reading = on
	_wait_until = 0.0
	if _resting:
		_show_mode()
	if is_inside_tree():
		create_tween().tween_method(func(v: float) -> void: _mat.set_shader_parameter("reading", v), 0.0 if on else 1.0, 1.0 if on else 0.0, 0.4)

## Dips the picture for a moment, as a bad supply does. Used while the station is broken.
func stutter(amount := 1.0) -> void:
	if _power < 1.0 or not is_inside_tree() or Settings.calm:
		return
	var t := create_tween()
	t.tween_method(_apply_power, 1.0, 1.0 - 0.45 * amount, 0.05)
	t.tween_method(_apply_power, 1.0 - 0.45 * amount, 1.0, 0.16)

## Size of the picture on the glass, in metres.
func picture_size() -> Vector2:
	if _mode != PANE or _grid.cols == 0:
		return SAFE
	return _fit() * GLASS

## Where a camera with this vertical field of view sees the whole pane, in the space of this node.
func view_from(fov: float, aspect := 16.0 / 9.0) -> Transform3D:
	var size := picture_size()
	var half := tan(deg_to_rad(fov) * 0.5)
	var away := maxf(size.y * 0.5 / half, size.x * 0.5 / (half * aspect))
	return Transform3D(Basis.IDENTITY, Vector3(0, 0, away * 1.035 + BULGE * 0.7))

func _process(_delta: float) -> void:
	_pump()
	var now := Store.played
	var warm := _cool()
	if _latest.is_empty() or _parsing or _mode == CARRIER_LOST:
		if not _parsing and not _grid.lacks:
			if not warm:
				set_process(false)
		elif not _parsing and now >= _again_at and not GlyphAtlas.is_full():
			_grid.again()
			_enqueue()
		return
	if now < _wait_until:
		return
	_wait_until = now + _interval()
	var s := _latest
	_latest = {}
	_grid.set_content(str(s.get("content", "")), int(s.get("cols", 80)), int(s.get("rows", 24)))
	var c: Variant = s.get("cursor")
	var at := Vector2(-1, -1)
	if c is Array and (c as Array).size() >= 2:
		at = Vector2(float(c[0]), float(c[1]))
	_mat.set_shader_parameter("cursor", at)
	_enqueue()

## What was just written glows brighter for a moment. False when all of the page has cooled down.
func _cool() -> bool:
	var left := _grid.glow_left()
	if left < 0.03:
		left = 0.0
	if left != _glowing:
		_glowing = left
		_mat.set_shader_parameter(&"fresh", left)
	return left > 0.0

## Far and hidden screens are drawn less often.
func _interval() -> float:
	if _reading:
		return 0.0
	if not is_visible_in_tree():
		return 3.0
	var cam := get_viewport().get_camera_3d()
	var d := cam.global_position.distance_to(global_position) if cam else 0.0
	return 0.0 if d < 5.0 else (0.35 if d < 11.0 else 1.2)

func _enqueue() -> void:
	set_process(true)
	if _parsing:
		return
	_parsing = true
	if _reading:
		_queue.push_front(self)
	else:
		_queue.push_back(self)

## One call a frame does the parsing for every screen, within the budget.
static func _pump() -> void:
	var frame := Engine.get_process_frames()
	if frame == _pumped:
		return
	_pumped = frame
	var now := Time.get_ticks_usec()
	while not _queue.is_empty():
		var s := _queue[0]
		var until := now + (BUDGET_READING if s._reading else BUDGET)
		if not s._grid.work(until):
			_turn += 1
			if _turn >= TURN:
				# What somebody reads waits for one other only.
				_turn = 0
				_queue.pop_front()
				_queue.insert(mini(1, _queue.size()) if s._reading else _queue.size(), s)
			return
		_turn = 0
		_queue.pop_front()
		s._parsing = false
		s._shown()
		if Time.get_ticks_usec() > until:
			return

func _shown() -> void:
	_again_at = Store.played + AGAIN
	_mat.set_shader_parameter("cells", _grid.cells)
	_mat.set_shader_parameter("thumb", _grid.thumb)
	_mat.set_shader_parameter("warm", _grid.warm)
	_cool()
	_mat.set_shader_parameter("grid", Vector2(_grid.cols, _grid.rows))
	_mat.set_shader_parameter("fit", _fit())
	if _mode == SAVER:
		_mode = PANE
		_show_mode()
		if _power >= 1.0 and is_inside_tree():
			create_tween().tween_method(_apply_power, 0.35, 1.0, 0.45)
	_relight()

func _show_mode() -> void:
	_mat.set_shader_parameter("mode", showing())
	if _mode != PANE:
		_mat.set_shader_parameter("cursor", Vector2(-1, -1))
	_relight()

func _fit() -> Vector2:
	var natural := (_grid.cols * GlyphAtlas.CELL.x) / float(_grid.rows * GlyphAtlas.CELL.y)
	var glass := SAFE.x / SAFE.y
	var k := natural / glass
	var used := SAFE
	if k > STRETCH:
		used.y *= STRETCH / k
	elif k < 1.0 / STRETCH:
		used.x *= k * STRETCH
	return used / GLASS

func _apply_power(v: float) -> void:
	_power = v
	_mat.set_shader_parameter("power", v)
	_led.visible = v > 0.02
	if _valves:
		_valves.transparency = 0.0 if v > 0.3 else 0.5
	_relight()

func _relight() -> void:
	if _light == null:
		return
	match showing():
		SAVER: glow = Color("#FF7A20") * 0.24
		CARRIER_LOST: glow = Color("#9DB8E0") * 0.42
		_:
			# A page of text is mostly black, so what counts is its hue and how full it is.
			var a := _grid.average.srgb_to_linear()
			var peak := maxf(maxf(a.r, a.g), maxf(a.b, 0.0005))
			var hue := Color(a.r / peak, a.g / peak, a.b / peak).lerp(Color.WHITE, 0.15)
			glow = hue * clampf(pow(peak, 0.42) * 1.35, 0.22, 1.3)
	glow *= smoothstep(0.3, 0.9, _power) * _level
	var energy := maxf(glow.r, maxf(glow.g, glow.b))
	_light.visible = energy > 0.01
	if _light.visible:
		_light.light_color = Color(glow.r / energy, glow.g / energy, glow.b / energy)
		_light.light_energy = energy * 1.15

## A patch of a sphere, a little larger than the hole in the case.
static func _glass_mesh() -> ArrayMesh:
	if _glass:
		return _glass
	const NX := 20
	const NY := 16
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in NY + 1:
		for i in NX + 1:
			var u := Vector2(i / float(NX), j / float(NY))
			var p := u * 2.0 - Vector2.ONE
			var z := BULGE * (1.0 - 0.62 * p.x * p.x - 0.38 * p.y * p.y)
			st.set_uv(u)
			st.set_normal(Vector3(p.x * 0.62 * 2.0 * BULGE / (GLASS.x * 0.5), -p.y * 0.38 * 2.0 * BULGE / (GLASS.y * 0.5), 1.0).normalized())
			st.add_vertex(Vector3(p.x * GLASS.x * 0.5, -p.y * GLASS.y * 0.5, z - 0.004))
	for j in NY:
		for i in NX:
			var a := j * (NX + 1) + i
			for k: int in [a, a + 1, a + NX + 1, a + 1, a + NX + 2, a + NX + 1]:
				st.add_index(k)
	_glass = st.commit()
	return _glass
