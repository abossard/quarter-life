extends RefCounted
## Two things of Godot 4.8 that can hang the whole game, and that a single line anywhere brings back. See docs/DESIGN.md.

## Each of these switches a second group of shaders on while the game runs.
const LATE_SHADERS: Array[String] = ["SSS_STRENGTH", "SSS_TRANSMITTANCE", "subsurf_scatter", "FEATURE_SUBSURFACE", "use_taa", "sdfgi_enabled", "VoxelGI", "LightmapGI",
	"MODE_FSR2", "scaling_3d/mode=2", "scaling_3d/mode=4", "scaling_3d_mode = 2", "scaling_3d_mode = 4", "METALFX_TEMPORAL", "CompositorEffect", "DEBUG_DRAW_MOTION_VECTORS"]

## The lines of the game's own files that hold one of these words, as "file:line word".
func _find(words: Array[String], kinds: Array[String], spare: Callable) -> PackedStringArray:
	var out := PackedStringArray()
	for f in _files("res://"):
		if not f.get_extension() in kinds or "/tests/" in f or spare.call(f):
			continue
		var lines := FileAccess.get_file_as_string(f).split("\n")
		for i in lines.size():
			for w in words:
				if w in lines[i].get_slice("//" if f.contains(".gdshader") else "#", 0):
					out.append("%s:%d %s" % [f, i + 1, w])
	return out

func _files(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for d in DirAccess.get_directories_at(dir):
		if not d.begins_with("."):
			out.append_array(_files(dir.path_join(d)))
	for f in DirAccess.get_files_at(dir):
		out.append(dir.path_join(f))
	return out

func test_no_shaders_are_switched_on_late() -> String:
	return ", ".join(_find(LATE_SHADERS, ["gd", "gdshader", "gdshaderinc", "tscn", "tres", "godot"], func(_f: String) -> bool: return false))

func test_there_is_one_way_out() -> String:
	# Tools without a window of their own end as they like.
	return ", ".join(_find([".quit("], ["gd"], func(f: String) -> bool: return "/dev/" in f and f != "res://dev/shot.gd" or f == "res://core/leave.gd"))
