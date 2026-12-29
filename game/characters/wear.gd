class_name CharacterWear
extends RefCounted
## What shows the harness of an agent, on anybody: a lanyard with a badge, and one light piece of headgear. Who wears a
## hat, a headscarf or a cap of their own keeps it and gets an armband instead. Parent and child agents share a team:
## its colour and its sign are on their badges and on the edge of their lanyards.

## short name on the badge, colour, headgear
const STYLE := {
	"claude-code": ["CLAUDE", "#D97757", "headset"], "codex": ["CODEX", "#E9EDF0", "goggles"], "gemini-cli": ["GEMINI", "#4796E4", "visor"],
	"opencode": ["OPENCODE", "#F2C14E", "goggles"], "crush": ["CRUSH", "#E05CB0", "lamp"], "cursor-agent": ["CURSOR", "#B9C0C8", "lamp"],
	"aider": ["AIDER", "#5FCF80", "visor"], "goose": ["GOOSE", "#D8D8D8", "goggles"], "amp": ["AMP", "#F0603A", "visor"],
	"antigravity": ["ANTIGRAV", "#38B6C6", "visor"], "cline": ["CLINE", "#B978E8", "cap"], "copilot": ["COPILOT", "#8E86F5", "headset"],
	"devin": ["DEVIN", "#2FB39A", "lamp"], "droid": ["DROID", "#BFCB4A", "lamp"], "grok": ["GROK", "#8A94A0", "lamp"],
	"hermes": ["HERMES", "#C8A24A", "headset"], "kilo": ["KILO", "#EFE04C", "lamp"], "kimi": ["KIMI", "#6E7BFF", "headset"],
	"kiro": ["KIRO", "#9B6BFF", "goggles"], "letta": ["LETTA", "#E0B28A", "headset"], "maki": ["MAKI", "#E86A6A", "goggles"],
	"omh": ["OMH", "#A88B5A", "cap"], "omp": ["OMP", "#4FC3A1", "goggles"], "pi": ["PI", "#F29BB2", "visor"], "qoder": ["QODER", "#39C27F", "cap"],
	"qwen": ["QWEN", "#7D66F0", "visor"], "rovo": ["ROVO", "#3F86FF", "headset"], "vibe": ["VIBE", "#FF7F26", "cap"],
}
const HEADGEAR: Array[String] = ["headset", "goggles", "visor", "lamp", "cap"]
const TEAMS: Array[String] = ["#E5484D", "#2F9BFF", "#30C48D", "#F5C13B", "#C06BF2", "#FF8F3F", "#3FD0E0", "#F48FB1"]
const SIGNS := 6                 ## shapes that badge.gdshader can draw
const CARD := Vector2(0.116, 0.087)
const FONT := preload("res://assets/fonts/Rajdhani-Bold.ttf")
const REACH := 24.0              ## metres at which nobody can tell a badge any more
const DOWN := 0.13               ## from the clip to the lower edge of the card
const LONG := 0.075              ## from the clip to the weight of the pendulum
const SWING := 0.62              ## sine of how far it may swing out from the body
const LYING := 1.25              ## how far a lap can push it up, radians

static var _card: ArrayMesh

var harness := ""
var team := {}                   ## {color, sign} or nothing
var headgear: Node3D             ## null with a hat of one's own
var badge := Node3D.new()

var _sk: Skeleton3D
var _fit: Dictionary
var _avatar: String
var _hat: bool
var _strap := MeshInstance3D.new()
var _band: MeshInstance3D
var _crown: Node3D
var _face := ShaderMaterial.new()
var _labels: Array[Label3D] = []       ## heading, harness, agent
var _binds: Array[Array] = []          ## bone, share, the clip as that bone sees it, the body's axes as it sees them
var _hold := Transform3D.IDENTITY      ## the clip on the body, in the space of the skeleton
var _bare := false
# Spots on the clothes below the clip. Part i of them moves with a bone, and a spot is the sum of its parts up to _ends.
var _bones := PackedInt32Array()       ## that carry them
var _parts := PackedInt32Array()       ## index in _bones
var _places := PackedVector3Array()    ## as the bone sees it
var _shares := PackedFloat32Array()
var _ends := PackedInt32Array()
var _seen := true                      ## near enough to be worth it
var _turn := randi() % 3
var _tilt := 0.0                       ## how far the card stands off now, radians
var _due := 0.0                        ## and how far it should
var _weight := Vector3.INF             ## the pendulum, in the world
var _speed := Vector3.ZERO

## crown: follows the head bone.
func _init(skeleton: Skeleton3D, crown: Node3D, avatar: String) -> void:
	_sk = skeleton
	_crown = crown
	_avatar = avatar
	_hat = Cast.entry(avatar).get("hat", false)
	_fit = skeleton.get_meta("wear")
	var body := skeleton.get_node("Body") as MeshInstance3D
	_strap.name = "Lanyard"
	_strap.mesh = _fit["strap"]
	_strap.skin = body.skin
	_strap.skeleton = ^".."
	_strap.visibility_range_end = REACH
	skeleton.add_child(_strap)
	if _hat:
		_band = MeshInstance3D.new()
		_band.name = "Armband"
		_band.mesh = _fit["band"]
		_band.skin = body.skin
		_band.skeleton = ^".."
		_band.visibility_range_end = REACH
		skeleton.add_child(_band)
	for bind: int in _fit["clip_skin"]:
		var bone := _bone_of(body.skin, bind)
		_binds.append([bone, _fit["clip_skin"][bind], skeleton.get_bone_global_rest(bone).affine_inverse() * Transform3D(Basis.IDENTITY, _fit["clip"])])
	_tilt = _fit["clip_tilt"]
	_due = _tilt
	for spot: Array in _fit["below"]:
		for part: Array in spot:
			var bone := _bone_of(body.skin, part[0])
			if not bone in _bones:
				_bones.append(bone)
			_parts.append(_bones.find(bone))
			_shares.append(part[1])
			_places.append(skeleton.get_bone_global_rest(bone).affine_inverse() * (part[2] as Vector3))
		_ends.append(_parts.size())
	_make_badge()
	skeleton.skeleton_updated.connect(_follow)

func _bone_of(skin: Skin, bind: int) -> int:
	return skin.get_bind_bone(bind) if skin.get_bind_name(bind) == &"" else _sk.find_bone(skin.get_bind_name(bind))

## [short name, colour, headgear] of a harness, also of one that nobody has heard of yet.
static func style_of(id: String) -> Array:
	if STYLE.has(id):
		return [STYLE[id][0], Color(STYLE[id][1] as String), STYLE[id][2]]
	var h := Palette.hash_of(id)
	var short := id.get_slice("-", 0).get_slice("/", 0).to_upper().left(8)
	return [short if short != "" else "AGENT", Color.from_hsv(h % 360 / 360.0, 0.5, 0.88), HEADGEAR[h / 360 % HEADGEAR.size()]]

## The team of an agent: everybody who comes from the same first parent. {} for someone on their own.
static func team_of(window_id: String, agent: Dictionary) -> Dictionary:
	if window_id == "":
		return {}
	var root := window_id
	var a := agent
	for step in 8:
		var up := _parent_window(root, a)
		if up == "" or up == root:
			break
		root = up
		a = Store.agent(root)
	if root == window_id:
		var mine := false
		for w in Store.agents():
			if str(w["id"]) != window_id and _parent_window(str(w["id"]), w["agent"]) == window_id:
				mine = true
				break
		if not mine:
			return {}
	var h := Palette.hash_of(root)
	return {"color": Color(TEAMS[h % TEAMS.size()]), "sign": h / TEAMS.size() % SIGNS}

## parent may be a window or the name of an agent, first in the same session.
static func _parent_window(window_id: String, agent: Dictionary) -> String:
	var parent := str(agent.get("parent", ""))
	if parent == "" or not Store.window(parent).is_empty():
		return parent
	var session := str(Store.window(window_id).get("session", ""))
	var found := ""
	for w in Store.agents():
		if str((w["agent"] as Dictionary).get("name", "")) == parent and str(w["id"]) != window_id:
			if str(w.get("session", "")) == session:
				return str(w["id"])
			found = str(w["id"])
	return found if found != "" else "name:" + parent

## Puts on what fits this agent. Cheap when nothing changed. Who has no window any more leaves with what they have on.
func apply(window_id: String, agent: Dictionary) -> void:
	if window_id == "" and _strap.material_override:
		return
	var style := style_of(str(agent.get("harness", "")))
	var paint: Color = style[1]
	var now_team := team_of(window_id, agent)
	var same := harness == str(agent.get("harness", "")) and now_team == team and _strap.material_override != null
	_labels[2].text = _short(str(agent.get("name", "")))
	if same:
		return
	harness = str(agent.get("harness", ""))
	team = now_team
	var edge: Color = team.get("color", paint.darkened(0.72))
	_strap.material_override = WearKit.strap(paint, edge)
	_face.set_shader_parameter("paint", paint)
	_face.set_shader_parameter("team", edge)
	_face.set_shader_parameter("sign", team.get("sign", -1))
	_labels[1].text = style[0]
	_labels[1].pixel_size = minf(0.000385, (CARD.x - 0.014) / FONT.get_string_size(style[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 96).x)
	_labels[2].modulate = Color("#17130E") if team else Palette.BONE
	_labels[2].position.x = 0.010 if team else 0.0
	if _band:
		_band.material_override = WearKit.strap(paint, edge, 1.0, true)
	else:
		if headgear:
			headgear.queue_free()
		headgear = WearHead.make(_avatar, _fit, style[2], paint)
		headgear.transform = Cast.in_head(Cast.entry(_avatar)["gender"], Transform3D.IDENTITY)
		for g: GeometryInstance3D in headgear.find_children("*", "GeometryInstance3D", true, false):
			g.visibility_range_end = REACH * 1.5
		headgear.visible = not _bare
		_crown.add_child(headgear)

## Off with the headgear, for someone who puts something else on, or lays the head down.
func bare_head(on: bool) -> void:
	_bare = on
	if headgear:
		headgear.visible = not on

static func _short(name: String) -> String:
	name = name.strip_escapes().strip_edges()
	return name.left(15) + "\u2026" if name.length() > 16 else name

# ---------------------------------------------------------------- badge

func _make_badge() -> void:
	badge.name = "Badge"
	_sk.add_child(badge)
	if _card == null:
		_card = _rounded(CARD, 0.0055, 0.0014)
	var clip := WearKit.part(WearHead.KIT, "Clip", Color("#17171A"))
	badge.add_child(clip)
	var card := MeshInstance3D.new()
	card.name = "Card"
	card.mesh = _card
	card.position = Vector3(0, -0.0265 - CARD.y * 0.5, 0.0010)
	_face.shader = preload("wear/badge.gdshader")
	_face.set_shader_parameter("aspect", CARD.x / CARD.y)
	card.material_override = _face
	badge.add_child(card)
	for row: Array in [[0.0338, 26, "THE MULTIPLEX", Palette.BONE], [0.0010, 96, "", Color("#120F0C")], [-0.0325, 40, "", Palette.BONE]]:
		var l := Label3D.new()
		l.font = FONT
		l.font_size = row[1]
		l.pixel_size = 0.00033
		l.text = row[2]
		l.modulate = row[3]
		l.outline_size = 0
		l.shaded = true
		l.double_sided = false
		l.position = Vector3(0.010 if row[0] > 0.03 else 0.0, row[0], 0.0011)
		l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		l.visibility_range_end = 6.0 if row[1] != 96 else 14.0
		card.add_child(l)
		_labels.append(l)
	for g: GeometryInstance3D in [clip, card]:
		g.visibility_range_end = REACH

## A flat card with round corners. UV runs over its front from the top left.
static func _rounded(size: Vector2, r: float, thick: float) -> ArrayMesh:
	var rim := PackedVector2Array()
	for q: Array in [[1, 1, 0], [-1, 1, 90], [-1, -1, 180], [1, -1, 270]]:
		for i in 6:
			var a := deg_to_rad(float(q[2]) + 18.0 * i)
			rim.append(Vector2(q[0] * (size.x * 0.5 - r) + cos(a) * r, q[1] * (size.y * 0.5 - r) + sin(a) * r))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var put := func(p: Vector2, z: float, n: Vector3) -> void:
		st.set_normal(n)
		st.set_uv(Vector2(0.5 + p.x / size.x, 0.5 - p.y / size.y))
		st.add_vertex(Vector3(p.x, p.y, z))
	for i in rim.size():
		var a := rim[i]
		var b := rim[(i + 1) % rim.size()]
		for p: Vector2 in [Vector2.ZERO, b, a]:
			put.call(p, thick * 0.5, Vector3.BACK)
		for p: Vector2 in [Vector2.ZERO, a, b]:
			put.call(p, -thick * 0.5, Vector3.FORWARD)
		var n := Vector3((a + b).x, (a + b).y, 0).normalized()
		for c: Array in [[a, 1], [b, 1], [a, -1], [b, 1], [b, -1], [a, -1]]:
			put.call(c[0], thick * 0.5 * c[1], n)
	return st.commit()

## Where the clip is now. The skeleton still has the pose of this frame when it says so.
func _follow() -> void:
	if not _seen:
		return
	_seen = false
	var at := Vector3.ZERO
	var x := Vector3.ZERO
	var y := Vector3.ZERO
	for b in _binds:
		var t: Transform3D = _sk.get_bone_global_pose(b[0]) * (b[2] as Transform3D)
		at += t.origin * float(b[1])
		x += t.basis.x * float(b[1])
		y += t.basis.y * float(b[1])
	x = x.normalized()
	var z := x.cross(y).normalized()
	_hold = Transform3D(Basis(x, z.cross(x), z), at)
	_turn = (_turn + 1) % 3
	if _turn == 0:
		_due = _stand_off()
	_tilt = lerpf(_tilt, _due, 0.45)

## How far the clothes push the card out now, radians. Who sits or bends has the belly, a jacket or the lap close to the clip.
func _stand_off() -> float:
	var out: float = _fit["clip_tilt"]
	var from_clip := _hold.affine_inverse()
	var poses: Array[Transform3D] = []
	for bone in _bones:
		poses.append(from_clip * _sk.get_bone_global_pose(bone))
	var i := 0
	for end in _ends:
		var at := Vector3.ZERO
		while i < end:
			at += poses[_parts[i]] * _places[i] * _shares[i]
			i += 1
		var far := Vector2(at.y, at.z).length_squared()
		if absf(at.x) < CARD.x * 0.5 + 0.012 and at.y < 0.0 and far < (DOWN + 0.012) ** 2 and far > 0.0009:
			out = maxf(out, atan2(at.z + 0.010, -at.y))
	return minf(out, LYING)

## The card hangs like a pendulum that the body holds back: it swings with every step, and stands off when they lean.
func advance(delta: float) -> void:
	_seen = true
	var hold := _sk.global_transform.orthonormalized() * Transform3D(_hold.basis, _hold.origin * _sk.global_basis.get_scale().x)
	var lying := hold.basis * Vector3(0, -cos(_tilt), sin(_tilt))
	if _weight.distance_to(hold.origin) > 0.4 or delta > 0.12:
		_weight = hold.origin + lying * LONG
		_speed = Vector3.ZERO
	var left := minf(delta, 0.1)
	while left > 0.0001:
		var dt := minf(left, 0.017)
		left -= dt
		_speed = (_speed + Vector3.DOWN * 9.8 * dt) * exp(-5.0 * dt)
		var to := _weight + _speed * dt
		var way := hold.basis.transposed() * (to - hold.origin).normalized()
		# Not into the chest, not up before the face, and not further to the side than a strap round the neck allows.
		way.z = clampf(way.z, sin(_tilt), maxf(sin(_tilt), SWING))
		way.x = clampf(way.x * 0.7, -SWING, SWING)
		way.y = -sqrt(maxf(1.0 - way.x * way.x - way.z * way.z, 0.05))
		way = hold.basis * way.normalized()
		to = hold.origin + way * LONG
		_speed = ((to - _weight) / dt).limit_length(3.0)
		_weight = to
	var up := (hold.origin - _weight).normalized()
	var side := (hold.basis.x - up * hold.basis.x.dot(up)).normalized()
	badge.global_transform = Transform3D(Basis(side, up, side.cross(up)), hold.origin)
