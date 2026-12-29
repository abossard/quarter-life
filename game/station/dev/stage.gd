extends Node3D
## Base of the dev scenes for desks: a stone corner of the keep with a warm and a cold lamp, and a way to let time pass without drawing.

var ready_now := false

func _ready() -> void:
	var we := WorldEnvironment.new()
	we.environment = Moods.make()
	add_child(we)
	await build()
	ready_now = true

func build() -> void: pass
func ready_for_shot() -> bool: return ready_now

## A floor and a wall behind the desks, `wide` metres to each side of x.
func room(x: float, wide: float) -> void:
	slab(Vector3(wide * 2.0, 0.2, 14), Vector3(x, -0.1, 1), Mats.get_mat("monastery_stone_floor", 2.4, Color(0.7, 0.7, 0.72)))
	slab(Vector3(wide * 2.0, 5.5, 0.3), Vector3(x, 2.75, -1.85), Mats.get_mat("castle_brick_01", 2.6, Color(0.62, 0.62, 0.66)))

func slab(size: Vector3, at: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.position = at
	mi.material_override = m
	add_child(mi)

func lamp(at: Vector3, colour: Color, energy: float, reach := 5.0, shadow := true) -> void:
	var o := OmniLight3D.new()
	o.position = at
	o.light_color = colour
	o.light_energy = energy
	o.omni_range = reach
	o.shadow_enabled = shadow
	add_child(o)

## Lets the game run without drawing, which is the slow part on a machine with no GPU.
func frames(n: int) -> void:
	RenderingServer.render_loop_enabled = false
	for i in n:
		await get_tree().process_frame
	RenderingServer.render_loop_enabled = true
