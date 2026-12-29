extends Node3D
## Base of the dev scenes: a dark room with a warm key, a cold rim and a floor, close to how the keep lights people.

const Station := preload("mock_station.gd")

var ready_now := false

func _ready() -> void:
	Character.always_animate = true
	var we := WorldEnvironment.new()
	we.environment = Moods.make({"fog_density": 0.004})
	add_child(we)
	var mi := MeshInstance3D.new()
	var p := PlaneMesh.new()
	p.size = Vector2(60, 60)
	mi.mesh = p
	mi.material_override = Mats.get_mat("large_grey_tiles", 2.5)
	add_child(mi)
	await build()
	ready_now = true

func build() -> void: pass
func ready_for_shot() -> bool: return ready_now

## Lets the game run without drawing, which is the slow part on a machine with no GPU.
func frames(n: int) -> void:
	RenderingServer.render_loop_enabled = false
	for i in n:
		await get_tree().process_frame
	RenderingServer.render_loop_enabled = true

func spot(from: Vector3, to: Vector3, color: Color, energy: float, angle := 40.0, shadow := true) -> SpotLight3D:
	var l := SpotLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.spot_range = 14.0
	l.spot_angle = angle
	l.shadow_enabled = shadow
	l.light_size = 0.12
	add_child(l)
	l.position = from
	l.look_at(to)
	return l

func person(avatar: String, state: String, at: Transform3D, named := "") -> Character:
	var id := "p%d" % get_child_count()
	var c := CharacterFactory.create({"id": id, "agent": {"name": named if named != "" else avatar.replace("_", " "), "state": state, "avatar": avatar}})
	add_child(c)
	c.global_transform = at
	return c

func seated(avatar: String, state: String, at: Transform3D, named := "") -> Character:
	var ws: Workstation = Station.new()
	add_child(ws)
	ws.global_transform = at
	ws.setup({"id": avatar}, Palette.ORANGE)
	var c := person(avatar, state, at, named)
	c.assign(ws)
	return c

static func at(x: float, z := 0.0, yaw := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(x, 0, z))
