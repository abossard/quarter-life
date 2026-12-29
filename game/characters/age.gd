class_name CharacterAge
extends RefCounted
## What the years do to one person: grey hair, lines, spots, posture, pace and reading glasses. See docs/MANAGER.md, "People".
##
## The avatars have no old versions. Hair and skin change in the shaders (person.gdshader, hair.gdshader) by one vector for
## each person; the maps for it come from tools/characters/age. Nothing ever jumps: the years glide to where they should be.

const DIR := "res://characters/age/"
const READ_EVERY := 20.0         ## seconds between two looks at the clock
const DEFAULT_LOOK := 30.0

## How old an avatar looks by itself, and the hair it had before it went grey. Who already looks older is not aged twice,
## and who looks older than they are gets smoother skin and the old colour back.
const LOOKS := {
	"business_female_01": [29.0], "business_female_02": [36.0], "business_female_03": [30.0], "business_male_04": [42.0],
	"business_male_05": [31.0], "business_male_06": [30.0], "business_male_07": [63.0, Color("#7A5E48")], "chef_female_01": [27.0],
	"construction_female_01": [27.0], "construction_male_02": [52.0, Color("#5A4030")], "construction_male_03": [34.0],
	"construction_male_05": [37.0], "delivery_male_01": [34.0], "female_adult_01": [28.0], "female_adult_04": [28.0],
	"female_adult_05": [25.0], "female_adult_06": [32.0], "female_adult_09": [27.0], "female_adult_11": [25.0], "female_adult_12": [23.0],
	"female_adult_13": [27.0], "female_adult_15": [29.0], "male_adult_04": [31.0], "male_adult_09": [27.0], "male_adult_15": [33.0],
	"male_adult_05": [53.0, Color("#3B2C22")], "male_adult_12": [33.0], "male_adult_16": [23.0], "medical_female_01": [27.0],
	"medical_female_02": [26.0], "medical_female_03": [27.0], "medical_male_01": [28.0], "medical_male_02": [23.0],
	"medical_male_03": [47.0], "pilot_female_01": [27.0], "pilot_male_01": [30.0], "security_female_01": [28.0],
	"security_male_01": [59.0, Color("#6B5138")], "wood_male_01": [31.0],
}

## Where glasses sit, seen from the point between the eyes.
const GLASSES := {"m": Vector3(0, 0.001, 0.034), "f": Vector3(0, 0.001, 0.031)}

static var _index := {}          ## avatar -> what the masks say about it
static var _ready_made := {}     ## materials that have their maps

var years := DEFAULT_LOOK        ## as they look now
var pace := 1.0                  ## of gestures and speech
var stride := 1.0                ## of walking, sitting down and getting up
var stoop := 0.0                 ## radians that the upper back is bent

var _c: Character
var _look := DEFAULT_LOOK        ## what the avatar looks like by itself
var _own := 0.0                  ## 0 to 1, for everything that differs from person to person
var _meshes: Array[MeshInstance3D] = []
var _goal := DEFAULT_LOOK
var _drawn := -1.0
var _wait := 0.0
var _held := false
var _glasses: Node3D
var _kind := ""                  ## the glasses they will need one day; "" when they never do
var _from := 0.0                 ## and the age from which they wear them

func _init(c: Character) -> void:
	_c = c
	var hash := Palette.hash_of(c.window_id + "/years")
	_own = (hash % 997) / 997.0
	_look = LOOKS.get(c.avatar, [DEFAULT_LOOK])[0]
	for mi: MeshInstance3D in c.skeleton.find_children("*", "MeshInstance3D", false, false):
		_meshes.append(mi)
		for s in mi.mesh.get_surface_count():
			_give_maps(mi.get_surface_override_material(s) as ShaderMaterial, (mi.mesh as ArrayMesh).surface_get_name(s))
	# Six in ten need glasses to read from some day in their forties or later. Whoever has a pair already keeps it.
	var needs := hash / 997 % 10 < 6
	for mi in _meshes:
		for s in mi.mesh.get_surface_count():
			needs = needs and (mi.mesh as ArrayMesh).surface_get_name(s) != "glasses"
	if needs:
		_kind = AgeGlasses.KINDS[hash / 9973 % AgeGlasses.KINDS.size()]
		_from = 42.0 + hash / 31 % 19
	read()
	show(_goal)
	_match_glasses()

## Looks at the clock. Without a known start, or with ageing switched off, an avatar stays as it is.
func read() -> void:
	_wait = READ_EVERY
	var known := Settings.aging and float(_c.agent.get("since", 0)) > 0.0
	_goal = People.age_of(_c.agent) if known else _look

## seen = false: nobody looks, so they may change at once.
func advance(delta: float, seen: bool) -> void:
	if _held:
		return
	_wait -= delta
	if _wait <= 0.0:
		read()
	if not seen:
		if years != _goal:
			show(_goal)
		_match_glasses()        # nobody sees them put on
	if years == _goal:
		return
	show(move_toward(years, _goal, maxf(0.3, absf(_goal - years) * 0.25) * delta))

## Dev scenes and tests stop the clock.
func hold(on: bool) -> void:
	_held = on

func show(at: float) -> void:
	years = at
	pace = People.pace_at(at)
	stride = lerpf(1.0, 0.78, smoothstep(40.0, People.OLDEST, at))
	stoop = 0.26 * smoothstep(46.0, People.OLDEST, at)
	_c.face.hooded = 0.13 * smoothstep(50.0, 80.0, at) * (0.6 + 0.4 * _own)
	if absf(at - _drawn) < 0.05:
		return
	_drawn = at
	var life := life_at(at)
	for mi in _meshes:
		mi.set_instance_shader_parameter(&"life", life)

func _match_glasses() -> void:
	var on := _kind != "" and years >= _from
	if on != (_glasses != null):
		wear(_kind if on else "", Palette.hash_of(_c.window_id) / 7)

## Puts glasses on, or takes them off with "".
func wear(kind: String, color := 0) -> void:
	if _glasses:
		_glasses.queue_free()
		_glasses = null
	if kind == "":
		return
	_glasses = AgeGlasses.make(kind, color)
	_glasses.transform = Cast.in_head(_c.gender, Transform3D(Basis.IDENTITY, Cast.EYES[_c.gender] + GLASSES[_c.gender] + (Vector3(0, -0.012, 0.005) if kind == "half_moon" else Vector3.ZERO)))
	_c.on_head(_glasses)

func glasses() -> Node3D:
	return _glasses

## The vector `life` of the shaders for somebody of that age.
func life_at(at: float) -> Vector4:
	return Vector4(_grey(at), _more(smoothstep(29.0, 58.0, at), smoothstep(29.0, 58.0, _look)) if at >= _look else -clampf((_look - at) / 24.0, 0.0, 1.0),
		_more(smoothstep(44.0, 80.0, at), smoothstep(44.0, 80.0, _look)), _own)

## Some go grey at thirty-five, others keep their colour past fifty.
func _grey(at: float) -> float:
	var share := func(y: float) -> float:
		var x := clampf((y - lerpf(34.0, 45.0, _own)) / lerpf(34.0, 38.0, _own), 0.0, 1.0)
		return lerpf(pow(x, 0.65), x, x)      # the first ones show soon, at the temples
	if LOOKS.get(_c.avatar, [0.0]).size() < 2:
		return share.call(at)
	if at < _look:
		return -smoothstep(0.0, 1.0, (_look - at) / (_look - 30.0))
	return _more(share.call(at), share.call(_look))

## What is still to come on top of what the avatar shows by itself.
static func _more(now: float, already: float) -> float:
	return maxf(now - already, 0.0)

static func _give_maps(m: ShaderMaterial, part: String) -> void:
	if m == null or _ready_made.has(m) or not part in ["head", "body", "opacity"]:
		return
	_ready_made[m] = true
	var id := (m.get_shader_parameter("col") as Texture2D).resource_path.get_base_dir().get_file()
	if _index.is_empty():
		_index = JSON.parse_string(FileAccess.get_file_as_string(DIR + "index.json"))
	var file: String = DIR + {"head": "masks/%s.webp", "body": "hands/%s.webp", "opacity": "masks/%s_opacity.webp"}[part] % id
	if not ResourceLoader.exists(file):
		return
	m.set_shader_parameter("mask", load(file))
	m.set_shader_parameter("grain", load(DIR + "grain.webp"))
	if part == "head":
		m.set_shader_parameter("lines_fine", load(DIR + "lines_fine.webp"))
		m.set_shader_parameter("lines_deep", load(DIR + "lines_deep.webp"))
		m.set_shader_parameter("shape", load(DIR + "shape.webp"))
	elif part == "body":
		var r: Array = _index[id]["hands"]
		m.set_shader_parameter("hands", Vector4(r[0], r[1], r[2], r[3]))
	var look: Array = LOOKS.get(id, [])
	if look.size() > 1:
		m.set_shader_parameter("own_hair", look[1])
	m.set_shader_parameter("ages", 2 if part == "body" else 1)
