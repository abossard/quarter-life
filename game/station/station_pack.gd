class_name StationPack
extends RefCounted
## Puts many surfaces together into one mesh with one surface for each material; all aged materials count as one.
## A desk is thirty models of which five ever move: the rest is drawn at once.

const HELD := &"held"

static var asked := 0                      ## how often the graphics card had to be asked

var sources: Array[MeshInstance3D] = []    ## what add_node took

var _tools := {}                           ## material -> SurfaceTool

func is_empty() -> bool:
	return _tools.is_empty()

func add(mesh: Mesh, surface: int, material: Material, at := Transform3D.IDENTITY) -> void:
	var copy := HeldMesh.new()
	copy.arrays = arrays_of(mesh, surface)
	if material and material.has_meta("row"):
		copy.arrays = copy.arrays.duplicate()
		var a := copy.arrays
		var count := (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var uv := PackedVector2Array()
		uv.resize(count)
		uv.fill(Vector2(int(material.get_meta("row")) + 0.5, 0.0))
		a[Mesh.ARRAY_TEX_UV] = uv
		if a[Mesh.ARRAY_COLOR] == null:
			var clean := PackedColorArray()
			clean.resize(count)
			clean.fill(Color(1, 0, 0))
			a[Mesh.ARRAY_COLOR] = clean
		material = StationKit.table_material()
	if not _tools.has(material):
		_tools[material] = SurfaceTool.new()
	(_tools[material] as SurfaceTool).append_from(copy, 0, at)

## What a mesh is made of. Only the graphics card knows that, and it finishes everything else before it answers, which is a stutter each time.
## So it is asked once for each mesh, and never for one that a pack has made.
static func arrays_of(mesh: Mesh, surface: int) -> Array:
	var held: Dictionary = mesh.get_meta(HELD, {})
	if not held.has(surface):
		asked += 1
		var a := mesh.surface_get_arrays(surface)
		for i in range(Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM3 + 1):
			a[i] = null       # no material here reads them, and a surface that has them must also say how they are written
		held[surface] = a
		_hold(mesh, held)
	return held[surface]

static func _hold(mesh: Mesh, held: Dictionary) -> void:
	if not mesh.has_meta(HELD):
		mesh.changed.connect(mesh.remove_meta.bind(HELD), CONNECT_ONE_SHOT)
	mesh.set_meta(HELD, held)

## Puts the meshes right below a node, which never move on their own, together into one. They must not be looked for later.
static func weld(root: Node3D) -> MeshInstance3D:
	var pack := StationPack.new()
	for c in root.get_children():
		if c is MeshInstance3D and c.get_child_count() == 0 and c.get_script() == null and not c.is_queued_for_deletion():
			pack.add_node(c, (c as Node3D).transform)
	if pack.sources.size() < 2:
		return null
	var words := PackedStringArray()
	for c in pack.sources:
		if (c as MeshInstance3D).mesh is TextMesh:
			words.append(((c as MeshInstance3D).mesh as TextMesh).text)
		root.remove_child(c)
		c.free()
	pack.sources.clear()
	var one := MeshInstance3D.new()
	one.name = "Welded"
	one.mesh = pack.commit(false)
	one.set_meta(&"words", words)      # letters are only triangles now
	root.add_child(one)
	return one

## The mesh of this node, whose own place is `at`, and with deep = true all visible ones below it.
func add_node(root: Node3D, at: Transform3D, deep := true) -> void:
	if not root.visible:
		return
	var mi := root as MeshInstance3D
	if mi and mi.mesh:
		for i in mi.mesh.get_surface_count():
			add(mi.mesh, i, mi.get_active_material(i), at)
		sources.append(mi)
	for c in root.get_children() if deep else []:
		if c is Node3D:
			add_node(c, at * (c as Node3D).transform)

## Leaves out what has this material.
func drop(material_name: String) -> void:
	for m: Material in _tools.keys():
		if m and m.resource_name == material_name and material_name != "":
			_tools.erase(m)

## again: this mesh will be put into another pack.
func commit(again := true) -> ArrayMesh:
	var out := ArrayMesh.new()
	var held := {}
	for m: Material in _tools:
		var a := (_tools[m] as SurfaceTool).commit_to_arrays()
		held[out.get_surface_count()] = a
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		out.surface_set_material(out.get_surface_count() - 1, m)
	if again:
		_hold(out, held)
	return out
