class_name Cast
extends RefCounted
## What people are made of, shared by everyone: roster, avatars, materials and clips.

const DIR := "res://characters/"
## Measured on the meshes in the rest pose. The right ear and the lips are seen from the point between the eyes.
const EYES := {"m": Vector3(0, 1.686, 0.094), "f": Vector3(0, 1.612, 0.029)}
const EAR := {"m": Vector3(-0.086, -0.022, -0.094), "f": Vector3(-0.079, -0.022, -0.078)}
const LIPS := {"m": Vector3(0, -0.080, 0.036), "f": Vector3(0, -0.080, 0.029)}
const TALL := {"m": 1.80, "f": 1.74}         ## metres from the soles to the top of the head, as the library made them
const EXTRAS := {"glasses": 0.75, "opacity": 0.3}   ## cut-out parts and their gloss

static var _roster: Array = []
static var _materials := {}   ## "id/part" -> Material
static var _scenes := {}      ## id -> PackedScene
static var _clips := {}       ## "m" | "f" -> AnimationLibrary

static func roster() -> Array:
	if _roster.is_empty():
		_roster = JSON.parse_string(FileAccess.get_file_as_string(DIR + "roster.json"))
	return _roster

static func entry(id: String) -> Dictionary:
	for e: Dictionary in roster():
		if e["id"] == id:
			return e
	return {}

## The avatar of an agent: the one the bridge chose, or a stable choice among everybody. Any agent may be anyone:
## the roster is a stacked deck, in which four neighbours are always a mixed group.
static func avatar_for(window: Dictionary) -> String:
	var agent: Variant = window.get("agent")
	var a: Dictionary = agent if agent is Dictionary else {}
	var wanted: String = a.get("avatar", "")
	if not entry(wanted).is_empty():
		return wanted
	return roster()[Palette.hash_of(str(window.get("id", ""))) % roster().size()]["id"]

## One person in ten uses a wheelchair. It goes with the window, whatever they look like.
## (The number in the text only makes sure that the demo castle has one too.)
static func uses_wheelchair(window_id: String) -> bool:
	return Palette.hash_of("wheels78838 " + window_id) % 10 == 0

## How much taller or smaller than the figure of the library someone is.
static func size_of(id: String) -> float:
	var e := entry(id)
	return float(e.get("height", TALL[e["gender"]])) / TALL[e["gender"]]

static func scene_path(id: String) -> String:
	return DIR + "avatars/%s/%s.scn" % [id, id]

static func clips_path(gender: String) -> String:
	return DIR + "anim/%s.res" % gender

static func clips(gender: String) -> AnimationLibrary:
	if not _clips.has(gender):
		_clips[gender] = load(clips_path(gender))
	return _clips[gender]

## A fresh Skeleton3D with Body and Face, materials on.
static func instantiate(id: String) -> Skeleton3D:
	if not _scenes.has(id):
		_scenes[id] = load(scene_path(id))
	var skeleton: Skeleton3D = (_scenes[id] as PackedScene).instantiate()
	for mi: MeshInstance3D in skeleton.find_children("*", "MeshInstance3D", false, false):
		for s in mi.mesh.get_surface_count():
			mi.set_surface_override_material(s, material(id, (mi.mesh as ArrayMesh).surface_get_name(s), skeleton.get_meta("eye_uv")))
	return skeleton

static func texture_paths(id: String) -> PackedStringArray:
	var out := PackedStringArray()
	for f in ResourceLoader.list_directory(DIR + "avatars/" + id):
		if f.ends_with(".webp"):
			out.append(DIR + "avatars/" + id + "/" + f)
	return out

static func material(id: String, part: String, eye_uv: Rect2) -> ShaderMaterial:
	var key := id + "/" + part
	if _materials.has(key):
		return _materials[key]
	var base := DIR + "avatars/%s/%s_" % [id, part]
	var m := ShaderMaterial.new()
	if EXTRAS.has(part):
		m.shader = preload("shaders/hair.gdshader")
		m.set_shader_parameter("gloss", EXTRAS[part])
		m.set_shader_parameter("strength", 1.0 if part == "glasses" else 1.35)
	else:
		m.shader = preload("shaders/person.gdshader")
		m.set_shader_parameter("nor", load(base + "nor.webp"))
		if ResourceLoader.exists(base + "srm.webp"):
			m.set_shader_parameter("srm", load(base + "srm.webp"))
		m.set_shader_parameter("pores", pores())
		if part == "head":
			var c := eye_uv.get_center()
			m.set_shader_parameter("eye_uv", Vector4(c.x, c.y, maxf(eye_uv.size.x, eye_uv.size.y) * 0.5, 0))
		elif part != "body":
			m.set_shader_parameter("hard", 1.0)
	m.set_shader_parameter("col", load(base + "col.webp"))
	_materials[key] = m
	return m

static var _heads := {}   ## gender -> rest pose of the head bone

static func _head_rest(gender: String) -> Transform3D:
	if not _heads.has(gender):
		for e: Dictionary in roster():
			if e["gender"] == gender:
				var id: String = e["id"]
				if not _scenes.has(id):
					_scenes[id] = load(scene_path(id))
				var sk: Skeleton3D = (_scenes[id] as PackedScene).instantiate()
				_heads[gender] = sk.get_bone_global_rest(sk.find_bone("Bip01 Head")).orthonormalized()
				sk.free()
				break
	return _heads[gender]

## Puts a skeleton into one frame of a clip, without a player.
static func pose(sk: Skeleton3D, clip: Animation, time: float) -> void:
	for t in clip.get_track_count():
		var b := sk.find_bone(clip.track_get_path(t).get_concatenated_subnames())
		if clip.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			sk.set_bone_pose_rotation(b, clip.rotation_track_interpolate(t, time))
		else:
			sk.set_bone_pose_position(b, clip.position_track_interpolate(t, time))

## A place given on the figure in its rest pose (it faces +Z), seen from the head bone.
static func in_head(gender: String, at: Transform3D) -> Transform3D:
	return _head_rest(gender).affine_inverse() * at

static func between_ears(gender: String) -> Transform3D:
	return in_head(gender, Transform3D(Basis.IDENTITY, (EYES[gender] + EAR[gender]) * Vector3(0, 1, 1)))

static func lips(gender: String) -> Transform3D:
	return in_head(gender, Transform3D(Basis.IDENTITY, EYES[gender] + LIPS[gender]))

## A handset at the right ear, seen from the head bone: earpiece at its +Y, cups to -Z, the lower one before the mouth.
static func handset_in_head(gender: String) -> Transform3D:
	var ear: Vector3 = EYES[gender] + EAR[gender]
	var mouth: Vector3 = EYES[gender] + LIPS[gender] + Vector3(-0.058, -0.016, -0.004)
	var up := (ear - mouth).normalized()
	var out := (Vector3.LEFT - up * Vector3.LEFT.dot(up)).normalized()
	return in_head(gender, Transform3D(Basis(up.cross(out), up, out), ear - up * 0.082 + out * 0.026))

static var _pores: Texture2D
## Fine relief that keeps skin from looking like plastic when you stand close.
static func pores() -> Texture2D:
	if _pores == null:
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_CELLULAR
		noise.frequency = 0.09
		var image := noise.get_seamless_image(256, 256)
		image.bump_map_to_normal_map(1.6)
		image.generate_mipmaps(true)
		_pores = ImageTexture.create_from_image(image)
	return _pores
