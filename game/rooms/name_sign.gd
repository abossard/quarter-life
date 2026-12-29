class_name NameSign
extends Node3D
## The name of a room over its focal piece, readable from both sides: glass tube on a board, or gold on heavy cloth.
## Under it hangs a tag with the session's real name when the room goes by another one.

const TUBE := 2.2
const TAG := 0.22   ## how tall the real name is: it has to be read from the door

var width := 3.4
var _tube := StandardMaterial3D.new()
var _cloth: ShaderMaterial
var _halos: Array[StandardMaterial3D] = []
var _accent := Color.WHITE

func _init() -> void:
	name = "NameSign"

## What a room writes: {title, small, tag}. small is the motto, or what the theme has to say for itself.
static func words_of(session: Dictionary, look: Dictionary, caption := "") -> Dictionary:
	var real := Looks.real_name_of(session)
	var title: String = look["name"] if look["name"] != "" else real
	return {"title": title, "small": look["motto"] if look["motto"] != "" else caption, "tag": real if title != real else ""}

## Glass tube on a dark board, hung on chains. The node is its middle, `up` the way from there to the ceiling.
func neon(words: Dictionary, accent: Color, up: float) -> void:
	var text: String = (words["title"] as String).to_upper()
	var small: String = words["small"]
	_tube.emission_enabled = true
	var probe := RoomKit.letters(self, text, Vector3.ZERO, 0.4, _tube, RoomKit.RAJDHANI, width - 0.5)
	var w := maxf(1.7, probe.mesh.get_aabb().size.x * probe.scale.x + 0.55)
	probe.free()
	var h := 0.74 if small == "" else 0.96
	var b := MeshBatch.new()
	var iron := RoomKit.iron()
	b.box(Mats.plain(Color("#0D1013"), 0.5, 0.4), Vector3.ZERO, Vector3(w, h, 0.05), 0.012)
	for s: float in [-1.0, 1.0]:
		b.box(iron, Vector3(0, s * h * 0.5, 0), Vector3(w + 0.08, 0.05, 0.09), 0.012)
		b.box(iron, Vector3(s * w * 0.5, 0, 0), Vector3(0.05, h, 0.09), 0.012)
		RoomKit.chain(b, iron, Vector3(s * w * 0.38, h * 0.5, 0), Vector3(s * w * 0.38, up, 0), 0.08)
		b.box(RoomKit.metal(Color("#4A4E52"), 0.5), Vector3(s * w * 0.3, h * 0.5 + 0.05, 0), Vector3(0.22, 0.09, 0.08), 0.01)
	_tag(b, words["tag"], -h * 0.5)
	b.commit(self, "Board", true)
	for face in 2:
		var side := _side(face)
		RoomKit.letters(side, text, Vector3(0, 0.0 if small == "" else 0.12, 0.055), 0.4, _tube, RoomKit.RAJDHANI, width - 0.5, 0.022)
		var halo := RoomKit.halo(side, Vector3(0, 0.05, 0.03), Vector2(w * 1.05, h * 1.25), Color.WHITE, false)
		_halos.append(halo.material_override as StandardMaterial3D)
		if small != "":
			RoomKit.letters(side, small, Vector3(0, -0.3, 0.03), 0.155, Mats.glow(Color("#E8DCC0"), 0.75), RoomKit.RAJDHANI, w - 0.24, 0.006)
	set_accent(accent)

## Heavy cloth with the name in gold, on a pole. The node is the middle of the pole.
func banner(words: Dictionary, accent: Color, up: float) -> void:
	var size := Vector2(4.4, 1.25)
	var title: String = words["title"]
	var small: String = words["small"]
	var face: Texture2D = await RoomSigns.paint(self, "name|%s|%s" % [title, small], Vector2i(1408, 400), RoomSigns.draw_name.bind(title, small))
	_cloth = RoomSigns.cloth(self, face, size, 0.03)
	var b := MeshBatch.new()
	RoomSigns.pole(b, size.x)
	for s: float in [-1.0, 1.0]:
		RoomKit.chain(b, RoomKit.iron(), Vector3(s * size.x * 0.42, 0.03, 0), Vector3(s * size.x * 0.42, up, 0), 0.1)
	_tag(b, words["tag"], -size.y)
	b.commit(self, "Pole")
	set_accent(accent)

func set_accent(c: Color) -> void:
	_accent = c
	_tube.albedo_color = c
	_tube.emission = c
	if _cloth:
		_cloth.set_shader_parameter("dye", RoomSigns.dye(c))
	set_power(1.0)

## 0 dark … 1 lit.
func set_power(level: float) -> void:
	_tube.emission_energy_multiplier = Mats.energy(TUBE * level + 0.03)
	for h in _halos:
		h.albedo_color = Color(_accent, 1.0) * 0.32 * level

## A zinc tag on two rods, as on a machine that has got a pet name.
func _tag(b: MeshBatch, text: String, below: float) -> void:
	if text == "":
		return
	var y := below - 0.27
	var probe := RoomKit.letters(self, text, Vector3.ZERO, TAG, _tube, RoomKit.VT323, 2.8)
	var w := maxf(0.7, probe.mesh.get_aabb().size.x * probe.scale.x + 0.3)
	probe.free()
	b.box(RoomKit.metal(Color("#3C4043"), 0.5), Vector3(0, y, 0), Vector3(w, 0.31, 0.02), 0.012)
	for s: float in [-1.0, 1.0]:
		b.beam(RoomKit.iron(), Vector3(s * w * 0.4, y + 0.14, 0), Vector3(s * w * 0.4, below + 0.02, 0), 0.012, 0.012)
	for face in 2:
		RoomKit.letters(_side(face), text, Vector3(0, y, 0.0115), TAG, Mats.glow(Palette.AMBER, 2.0), RoomKit.VT323, 2.8, 0.004)

func _side(face: int) -> Node3D:
	var side := Node3D.new()
	add_child(side)
	side.rotation.y = PI * face
	return side
