class_name Shades
extends RefCounted
## Which lamps throw shadows. With OpenGL every such lamp has everything in its reach drawn once more, and adds its light too
## brightly to the rest. So only the moon outside keeps its shadow there, and the others get theirs back at high quality.
##
##   Shades.wish(lamp)                 always, or with OpenGL only at high quality
##   Shades.wish(lamp, 1, 1)           from medium quality on, with both renderers

const GROUP := &"shades"
const NEVER := 3

static func wish(lamp: Light3D, from := 0, from_plain := 2) -> void:
	lamp.set_meta(GROUP, from_plain if Moods.plain() else from)
	lamp.add_to_group(GROUP)
	lamp.shadow_enabled = Settings.quality >= int(lamp.get_meta(GROUP))

## After a change of the quality.
static func tune(tree: SceneTree) -> void:
	for lamp: Light3D in tree.get_nodes_in_group(GROUP):
		lamp.shadow_enabled = Settings.quality >= int(lamp.get_meta(GROUP))
