class_name MonitorWall
extends Node3D
## Nine small tubes that show the galleries. The pictures are drawn from what the keep knows, not filmed: a hall in
## perspective, its doors with their names, a light over each that says how it stands there, and the people who are up.
##
## Origin: the middle of the wall of tubes, at the wall. +Z into the room.

const Shell := preload("res://level/office_shell.gd")
const Feed := preload("res://keeper/monitor_feed.gd")

const GRID := 3
const STEP := Vector2(0.60, 0.50)
const TUBE := Vector2(0.47, 0.355)
const PIXELS := Vector2i(384, 288)

var plan: FloorPlan           ## the floors, once the level has them

var _view: SubViewport
var _feed: Feed
var _wait := 0.0
var _seen := VisibleOnScreenNotifier3D.new()

func build() -> void:
	name = "MonitorWall"
	_view = SubViewport.new()
	_view.size = PIXELS * GRID
	_view.disable_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	_feed = Feed.new()
	_feed.size = _view.size
	_feed.cell = PIXELS
	_view.add_child(_feed)
	var k := MeshKit.new()
	var iron := LevelMats.iron()
	var wood := Shell.oak()
	var half := Vector2(STEP.x * GRID, STEP.y * GRID) * 0.5
	# A rack: posts, shelves, a foot of drawers.
	for x in GRID + 1:
		var px := -half.x + x * STEP.x
		k.block(iron, Vector3(px - 0.015, -half.y - 0.03, 0.02), Vector3(px + 0.015, half.y + 0.03, 0.05), 0.003)
		k.block(iron, Vector3(px - 0.015, -half.y - 0.03, 0.34), Vector3(px + 0.015, half.y + 0.03, 0.37), 0.003)
	for y in GRID + 1:
		var py := -half.y + y * STEP.y
		k.block(iron, Vector3(-half.x - 0.02, py - 0.012, 0.02), Vector3(half.x + 0.02, py + 0.004, 0.37), 0.003)
	add_child(k.instance("Rack"))
	var glass := ShaderMaterial.new()
	glass.shader = preload("res://keeper/monitor.gdshader")
	glass.set_shader_parameter("picture", _view.get_texture())
	glass.set_shader_parameter("grid", GRID)
	var shells: Array[Material] = [Mats.plain(Color("#8E866F"), 0.5), Mats.plain(Color("#2E2D2C"), 0.45), Mats.plain(Color("#4A5B50"), 0.48)]
	for i in GRID * GRID:
		var at := Vector3(-half.x + (i % GRID + 0.5) * STEP.x, half.y - (int(i / float(GRID)) + 0.5) * STEP.y - 0.03, 0.0)
		var tilt := Basis(Vector3.UP, 0.03 * ((i * 7) % 5 - 2)) * Basis(Vector3.RIGHT, 0.10 if i < GRID else 0.0)
		var set_box := MeshInstance3D.new()
		set_box.mesh = _case(shells[(i * 5 + int(i / 3.0)) % 3], i)
		set_box.transform = Transform3D(tilt, at)
		add_child(set_box)
		var tube := MeshInstance3D.new()
		tube.mesh = _tube()
		tube.material_override = glass
		tube.set_instance_shader_parameter("cell", i)
		tube.transform = Transform3D(tilt, at) * Transform3D(Basis.IDENTITY, Vector3(-0.028, 0, 0.352))
		tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(tube)
	_seen.aabb = AABB(Vector3(-half.x, -half.y, 0), Vector3(half.x * 2.0, half.y * 2.0, 0.5))
	add_child(_seen)

## Case of a small set: a hood, a bezel, two knobs and a lamp beside the glass.
static func _case(shell: Material, i: int) -> ArrayMesh:
	var k := MeshKit.new()
	var w := STEP.x * 0.5 - 0.022
	var h := STEP.y * 0.5 - 0.025
	k.block(shell, Vector3(-w, -h, 0.05), Vector3(w, h, 0.30), 0.016)
	k.block(shell, Vector3(-w, -h, 0.28), Vector3(w, -TUBE.y * 0.5 - 0.004, 0.365), 0.010)
	k.block(shell, Vector3(-w, TUBE.y * 0.5 + 0.004, 0.28), Vector3(w, h, 0.385), 0.010)
	k.block(shell, Vector3(-w, -h, 0.28), Vector3(-0.028 - TUBE.x * 0.5 - 0.002, h, 0.365), 0.010)
	k.block(shell, Vector3(TUBE.x * 0.5 - 0.024, -h, 0.28), Vector3(w, h, 0.365), 0.010)
	var dark := Mats.plain(Color("#120E0C"), 0.3)
	for y: float in [0.10, 0.035]:
		k.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(w - 0.026, y, 0.363)))
		k.cylinder(dark, Vector3.ZERO, 0.012, 0.014, 12, 0.003)
		k.pop()
	for y in 5:
		k.box(dark, Vector3(w - 0.026, -0.05 - y * 0.017, 0.365), Vector3(0.026, 0.006, 0.003), 0.0)
	k.sphere(Mats.glow(Color("#FF4A20") if i % 4 else Color("#54FF8A"), 2.0), Vector3(w - 0.026, 0.150, 0.366), 0.0045, 8)
	return k.bake()

## The face of the tube: slightly bulged, UV from the upper left.
static func _tube() -> ArrayMesh:
	return KeepParts.shared("keeper_tube", func(k: MeshKit) -> void:
		var rows: Array[PackedVector3Array] = []
		for y in 9:
			var row := PackedVector3Array()
			for x in 11:
				var u := Vector2(x / 10.0, y / 8.0) * 2.0 - Vector2.ONE
				row.append(Vector3(u.x * TUBE.x * 0.5, -u.y * TUBE.y * 0.5, 0.018 * (1.0 - 0.5 * u.length_squared())))
			rows.append(row)
		k.grid(Mats.plain(Color.BLACK, 0.2), rows, true))

func refresh() -> void:
	_feed.plan = plan
	_feed.queue_redraw()
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE

func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0 and _seen.is_on_screen():
		_wait = 0.2
		_feed.clock += 0.2
		refresh()
