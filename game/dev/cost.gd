class_name ViewCost
extends RefCounted
## What decides how fast a view is drawn, as one row of a table. tools/shot.sh prints it for every picture with --cost=1:
##   RENDERER=gl_compatibility tools/shot.sh res://boot/main.tscn OUT --cost=1 --shots=tour --fixture=res://dev/fixtures/keep.json
## With --cost=only it saves no pictures. The time of the scripts is only worth something without a picture to draw:
##   $GODOT --headless --path game res://dev/shot.tscn -- --scene=res://boot/main.tscn --cost=only …
##
##   draws     draw calls of colours and shadows. A surface is drawn once more for every light with a shadow on it.
##   objects   surfaces, those in shadows too
##   k tris    thousands of triangles, and those of the shadows
##   lamps     lights that the camera could see by, how many of them have shadows, and the most that one object takes
##   ms        milliseconds of all scripts and nodes in a frame: the usual one, and the worst
##   tex, buf  megabytes of textures and of meshes

const FRAMES := 12
const HEAD := "%-26s %6s %7s %7s %7s  %-9s %6s %6s %5s %5s %5s"

static var _started := false

## Takes some frames. Give it a view that has settled.
static func row(tree: SceneTree, title: String, plain_count := false) -> String:
	var view := tree.root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view, true)
	# A reflection is painted once, over many frames, and would count as well. The least of some frames is without the last of it;
	# where no picture is wanted, none is painted.
	if plain_count:
		for probe: ReflectionProbe in tree.root.find_children("*", "ReflectionProbe", true, false):
			probe.hide()
	var sums := {"draws": PackedInt32Array(), "objects": PackedInt32Array(), "tris": PackedInt32Array(), "shade": PackedInt32Array()}
	var times := PackedFloat32Array()
	for i in FRAMES:
		var before := Time.get_ticks_usec()
		await tree.process_frame
		var seen := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE
		var shade := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW
		sums["draws"].append(_info(view, seen, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME) + _info(view, shade, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
		sums["objects"].append(_info(view, seen, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME) + _info(view, shade, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME))
		sums["tris"].append(_info(view, seen, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
		sums["shade"].append(_info(view, shade, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
		times.append((Time.get_ticks_usec() - before) / 1000.0)
	times.sort()
	var most := {}
	for k: String in sums:
		var list: PackedInt32Array = sums[k]
		list.sort()
		most[k] = list[0]
	var lamps := lamps_of(tree)
	var out := ""
	if not _started:
		_started = true
		out = HEAD % ["COST view", "draws", "objects", "k tris", "+shade", "lamps", "nodes", "ms", "worst", "tex", "buf"] + "\n"
	return out + HEAD % [title.left(26), most["draws"], most["objects"], roundi(most["tris"] / 1000.0), roundi(most["shade"] / 1000.0), "%d/%d/%d" % [lamps.x, lamps.y, lamps.z],
		processing(tree.root), "%.1f" % times[times.size() >> 1], "%.1f" % times[-1],
		roundi(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0), roundi(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576.0)]

static func _info(view: RID, type: RenderingServer.ViewportRenderInfoType, what: RenderingServer.ViewportRenderInfo) -> int:
	return RenderingServer.viewport_get_render_info(view, type, what)

## x: lights that are on and reach into the view, y: those with shadows, z: the most of one kind that reach one visible mesh.
static func lamps_of(tree: SceneTree) -> Vector3i:
	var cam := tree.root.get_camera_3d()
	if cam == null:
		return Vector3i.ZERO
	var on: Array[Light3D] = []
	var out := Vector3i.ZERO
	for l: Light3D in tree.root.find_children("*", "Light3D", true, false):
		if is_on(l, cam):
			on.append(l)
			out.x += 1
			out.y += int(l.shadow_enabled)
	for g: GeometryInstance3D in tree.root.find_children("*", "GeometryInstance3D", true, false):
		if not g.is_visible_in_tree():
			continue
		var box := g.global_transform * g.get_aabb()
		var spots := 0
		var omnis := 0
		for l in on:
			if l is OmniLight3D and box.grow((l as OmniLight3D).omni_range).has_point(l.global_position):
				omnis += 1
			elif l is SpotLight3D and (l.global_transform * l.get_aabb()).intersects(box):
				spots += 1
		out.z = maxi(out.z, maxi(omnis, spots))
	return out

## What the surfaces in the view belong to, the most first: surfaces, thousands of triangles at full detail, meshes, whose.
static func parts(tree: SceneTree, most := 40) -> String:
	var cam := tree.root.get_camera_3d()
	var sums := {}
	for g: GeometryInstance3D in tree.root.find_children("*", "GeometryInstance3D", true, false):
		if not g.is_visible_in_tree() or not _in_view(g, cam):
			continue
		var mesh: Mesh = (g as MeshInstance3D).mesh if g is MeshInstance3D else null
		var times := 1
		if g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh:
			var mm := (g as MultiMeshInstance3D).multimesh
			mesh = mm.mesh
			times = mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
		var surfaces := mesh.get_surface_count() if mesh else 1
		var tris := 0
		for i in surfaces if mesh is ArrayMesh else 0:
			var am := mesh as ArrayMesh
			var n := am.surface_get_array_index_len(i)
			tris += (n if n > 0 else am.surface_get_array_len(i)) / 3 * times
		var key := _whose(g)
		var sum: Array = sums.get(key, [0, 0, 0])
		sums[key] = [sum[0] + surfaces, sum[1] + tris, sum[2] + 1]
	var keys := sums.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return sums[a][0] > sums[b][0])
	var out := ""
	for k: String in keys.slice(0, most):
		out += "  %5d %7.1f %5d  %s\n" % [sums[k][0], sums[k][1] / 1000.0, sums[k][2], k]
	return out

static func _in_view(g: GeometryInstance3D, cam: Camera3D) -> bool:
	var box := g.global_transform * g.get_aabb()
	if g.visibility_range_end > 0.0 and cam.global_position.distance_to(box.get_center()) > g.visibility_range_end:
		return false
	for p in cam.get_frustum():
		var near := box.position + Vector3(box.size.x if p.normal.x < 0 else 0.0, box.size.y if p.normal.y < 0 else 0.0, box.size.z if p.normal.z < 0 else 0.0)
		if p.is_point_over(near):
			return false
	return true

## The way to it, without numbers and with the class or the picture of nodes that have no name.
static func _whose(g: Node) -> String:
	var names: PackedStringArray = []
	var n := g
	while n and n.get_parent() and names.size() < 5:
		var script := n.get_script() as Script
		var word := String(script.get_global_name()) if script and script.get_global_name() != &"" else String(n.name)
		if n == g and word.begins_with("@") and g is MeshInstance3D and (g as MeshInstance3D).mesh:
			word = (g as MeshInstance3D).mesh.resource_path.get_file()
		names.insert(0, word.rstrip("0123456789_").left(26) if not word.begins_with("@") else word.get_slice("@", 1))
		n = n.get_parent()
	return "/".join(names)

static func is_on(l: Light3D, cam: Camera3D) -> bool:
	if not l.is_visible_in_tree() or l.light_energy <= 0.0:
		return false
	if l is DirectionalLight3D:
		return true
	if l.distance_fade_enabled and l.global_position.distance_to(cam.global_position) > l.distance_fade_begin + l.distance_fade_length:
		return false
	var box := l.global_transform * l.get_aabb()
	for p in cam.get_frustum():
		# The planes look outwards. A box is outside when its nearest corner is.
		if p.is_point_over(box.get_support(-p.normal)):
			return false
	return true

## Nodes with a script or an animation that work in every frame.
static func processing(root: Node) -> int:
	var sum := 0
	for n in root.find_children("*", "", true, false):
		sum += int(n.is_processing() and n.can_process())
	return sum

# --- what the time goes into --------------------------------------------------------------------------------------------

## Leaves one thing after the other out of the view and prints how long a picture then takes. For the machine with the real graphics card.
static func why(tree: SceneTree) -> void:
	var view := tree.root
	var world := view.find_world_3d()
	var air := world.environment if world.environment else world.fallback_environment
	for we: WorldEnvironment in tree.root.find_children("*", "WorldEnvironment", true, false):
		air = we.environment
	print("%-22s %8s %8s %8s" % ["WHY without", "ms", "gpu ms", "cpu ms"])
	await _time(tree, "nothing")
	await _time(tree, "nothing, again")
	var hidden := func(title: String, whose: Callable) -> void:
		var out: Array[Node3D] = []
		for n: Node in tree.root.find_children("*", "VisualInstance3D", true, false):
			if (n as Node3D).visible and whose.call(n):
				out.append(n)
		for n in out:
			n.visible = false
		await _time(tree, "%s (%d)" % [title, out.size()])
		for n in out:
			if is_instance_valid(n):
				n.visible = true
	await hidden.call("mirrors", func(n: Node) -> bool: return n is ReflectionProbe)
	await hidden.call("seen through", _is_seen_through)
	await hidden.call("particles", func(n: Node) -> bool: return n is GPUParticles3D or n is CPUParticles3D)
	await hidden.call("many at once", func(n: Node) -> bool: return n is MultiMeshInstance3D)
	await hidden.call("letters", func(n: Node) -> bool: return n is Label3D)
	await hidden.call("own shaders", func(n: Node) -> bool: return n is MeshInstance3D and _materials(n).any(func(m: Material) -> bool: return m is ShaderMaterial))
	await hidden.call("lamps under 7.5 m", func(n: Node) -> bool: return n is OmniLight3D and (n as OmniLight3D).omni_range < 7.5)
	await hidden.call("spots", func(n: Node) -> bool: return n is SpotLight3D)
	await hidden.call("omnis", func(n: Node) -> bool: return n is OmniLight3D)
	await hidden.call("lamps", func(n: Node) -> bool: return n is Light3D)
	await hidden.call("everything", func(n: Node) -> bool: return n is GeometryInstance3D)
	var shades: Array[Light3D] = []
	for l: Light3D in tree.root.find_children("*", "Light3D", true, false):
		if l.shadow_enabled:
			shades.append(l)
			l.shadow_enabled = false
	await _time(tree, "shadows (%d)" % shades.size())
	for l in shades:
		l.shadow_enabled = true
	for what: String in ["ssao_enabled", "ssil_enabled", "volumetric_fog_enabled", "glow_enabled", "adjustment_enabled"]:
		if air and air.get(what):
			air.set(what, false)
			await _time(tree, what.trim_suffix("_enabled"))
			air.set(what, true)
	var smooth := view.msaa_3d
	view.msaa_3d = Viewport.MSAA_DISABLED
	await _time(tree, "msaa")
	view.msaa_3d = smooth
	view.scaling_3d_scale = 0.5
	await _time(tree, "3 of 4 pixels")
	view.scaling_3d_scale = 1.0
	await _time(tree, "nothing, at last")

static func _time(tree: SceneTree, title: String) -> void:
	var view := tree.root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view, true)
	var all := [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
	for i in 14:
		var before := Time.get_ticks_usec()
		await tree.process_frame
		if i >= 5:      # the first ones still finish what was there before
			all[0].append((Time.get_ticks_usec() - before) / 1000.0)
			all[1].append(RenderingServer.viewport_get_measured_render_time_gpu(view))
			all[2].append(RenderingServer.viewport_get_measured_render_time_cpu(view) + RenderingServer.get_frame_setup_time_cpu())
	var usual := all.map(func(list: PackedFloat32Array) -> float:
		list.sort()
		return list[list.size() >> 1])
	print("%-22s %8.1f %8.1f %8.1f" % [title, usual[0], usual[1], usual[2]])

static func _materials(g: GeometryInstance3D) -> Array[Material]:
	var out: Array[Material] = []
	if g.material_override:
		return [g.material_override]
	var mesh: Mesh = (g as MeshInstance3D).mesh if g is MeshInstance3D else (g as MultiMeshInstance3D).multimesh.mesh if g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh else null
	for i in mesh.get_surface_count() if mesh else 0:
		var m := (g as MeshInstance3D).get_active_material(i) if g is MeshInstance3D else mesh.surface_get_material(i)
		if m:
			out.append(m)
	return out

static func _is_seen_through(n: Node) -> bool:
	if n is Label3D or not n is GeometryInstance3D:
		return false
	return _materials(n).any(func(m: Material) -> bool:
		if m is BaseMaterial3D:
			return (m as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or (m as BaseMaterial3D).blend_mode != BaseMaterial3D.BLEND_MODE_MIX
		var shader := (m as ShaderMaterial).shader if m is ShaderMaterial else null
		return shader != null and (shader.code.contains("blend_add") or shader.code.contains("ALPHA =")))
