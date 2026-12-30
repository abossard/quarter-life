class_name HeldMesh
extends Mesh
## A surface that lies only in the memory of the game. SurfaceTool takes meshes alone, and any other would go to the graphics card and back.

var arrays: Array = []

func _surface_get_arrays(_index: int) -> Array:
	return arrays

func _surface_get_primitive_type(_index: int) -> int:
	return Mesh.PRIMITIVE_TRIANGLES

func _get_surface_count() -> int:
	return 1
