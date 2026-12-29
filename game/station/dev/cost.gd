extends Node
## What a desk costs to draw: surfaces and lights of forty quiet and forty busy desks, and of one with everything on. No picture:
##   $GODOT --headless --path game res://station/dev/cost.tscn

const Samples := preload("res://station/dev/samples.gd")

func _ready() -> void:
	for what: String in ["shell", "working", "everything"]:
		var desks: Array[Workstation] = []
		for i in 40:
			var ws := Workstation.new()
			add_child(ws)
			var w := Samples.window("cost-%d" % i, "shell" if what == "shell" else "agent")
			if what == "everything":
				w = Samples.everything(w)
			ws.setup(w, Color.ORANGE)
			desks.append(ws)
		for i in 60:
			await get_tree().create_timer(0.05).timeout
		var surfaces: Array[int] = []
		var lights: Array[int] = []
		for ws in desks:
			var c := of(ws)
			surfaces.append(c.x)
			lights.append(c.y)
			ws.free()
		surfaces.sort()
		print("%s: %d to %d surfaces, median %d; %d to %d lights" % [what, surfaces[0], surfaces[-1], surfaces[20], lights.min(), lights.max()])
	get_tree().quit()

## x: surfaces that the renderer draws for everything visible below this node, shadows not counted. y: lights that are on.
static func of(root: Node) -> Vector2i:
	var out := Vector2i.ZERO
	for n: VisualInstance3D in root.find_children("*", "VisualInstance3D", true, false):
		if not n.is_visible_in_tree():
			continue
		if n is Light3D:
			out.y += int((n as Light3D).light_energy > 0.0)
		elif n is MeshInstance3D and (n as MeshInstance3D).mesh:
			out.x += (n as MeshInstance3D).mesh.get_surface_count()
		elif n is Label3D:
			out.x += 0 if (n as Label3D).text == "" else (2 if (n as Label3D).outline_size > 0 else 1)
		elif n is MultiMeshInstance3D or n is GPUParticles3D:
			out.x += 1
	return out
