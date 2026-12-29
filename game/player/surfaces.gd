extends RefCounted
## What a floor sounds like. A collider may say so itself with set_meta("surface", "metal"); otherwise the material
## of the mesh it belongs to decides.

const BY_MATERIAL := {
	"blue_metal_plate": "metal", "box_profile_metal_sheet": "metal", "green_metal_rust": "metal", "metal_plate": "metal",
	"metal_grate_rusty": "grate", "dark_wooden_planks": "wood", "medieval_wood": "wood", "old_wooden_floor_02": "wood",
	"dirty_carpet": "carpet", "quatrefoil_jacquard_fabric": "carpet", "leather_red_02": "carpet",
	"concrete_wall_006": "concrete", "hangar_concrete_floor": "concrete", "painted_concrete": "concrete",
	"checkered_pavement_tiles": "tile", "large_grey_tiles": "tile", "marble_mosaic_tiles": "tile", "patterned_slate_tiles": "tile",
}

static var _seen := {}

static func of(collider: Object) -> String:
	if collider == null or not collider is Node:
		return "stone"
	var id := collider.get_instance_id()
	if not _seen.has(id):
		_seen[id] = _look_up(collider as Node)
	return _seen[id]

static func _look_up(body: Node) -> String:
	var n := body
	for i in 4:
		if n == null:
			break
		if n.has_meta("surface"):
			return str(n.get_meta("surface"))
		n = n.get_parent()
	var mesh := body.get_parent() as MeshInstance3D
	if mesh == null:
		for c in body.get_children() + body.get_parent().get_children():
			if c is MeshInstance3D:
				mesh = c
				break
	if mesh == null:
		return "stone"
	var m: Material = mesh.material_override
	if m == null and mesh.mesh and mesh.mesh.get_surface_count() > 0:
		m = mesh.get_active_material(0)
	if m is BaseMaterial3D and (m as BaseMaterial3D).albedo_texture:
		var folder := (m as BaseMaterial3D).albedo_texture.resource_path.get_base_dir().get_file()
		return BY_MATERIAL.get(folder, "stone")
	return "stone"
