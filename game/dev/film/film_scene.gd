extends Node
## One scene of a film. A scene says which rooms it needs, sets the stage while nobody looks, plays, and ends by itself.
## It has two kinds of picture: a camera of its own, with nothing over it but the words that are spoken, and the eyes of the
## visitor, with the visor and all that the game shows on it.

const FilmCamera := preload("res://dev/film/film_camera.gd")
const EndCard := preload("res://dev/film/end_card.gd")

const TURN := 5.0               ## how quickly the head of the visitor follows their eyes
const BRAKE := 2.2

var film: Node                  ## game/dev/film/film.gd
var cam: FilmCamera: get = _get_cam
var level: Level: get = _get_level
var player: Player: get = _get_player
var hud: Hud: get = _get_hud
var director: Director: get = _get_director
var tape: RefCounted: get = _get_tape

var _look: Variant = null       ## what the visitor looks at
var _spin := Vector2.ZERO
var _captions: CanvasLayer

func _init() -> void:
	name = (get_script() as Script).resource_path.get_file().get_basename()

func _get_cam() -> FilmCamera: return film.cam
func _get_level() -> Level: return film.main.level
func _get_player() -> Player: return film.main.player
func _get_hud() -> Hud: return film.main.hud
func _get_director() -> Director: return film.main.director
func _get_tape() -> RefCounted: return Net.tape()

# --- what a scene says --------------------------------------------------------------------------------------------------

## Ids of the sessions that have to be there; all when it is empty.
func rooms() -> Array:
	return []

func set_stage() -> void:
	pass

func play() -> void:
	pass

## This picture is the poster of the film, and here begins the short animation.
func poster() -> void:
	print("FILM poster ", Engine.get_process_frames())

func loop_from_here() -> void:
	print("FILM loop ", Engine.get_process_frames())

# --- time -----------------------------------------------------------------------------------------------------------------

func wait(seconds: float) -> void:
	while seconds > 0.0:
		await get_tree().process_frame
		seconds -= get_process_delta_time()

## Waits for something, but not for ever. True when it came.
func until(check: Callable, limit := 20.0) -> bool:
	while not check.call():
		if limit <= 0.0:
			printerr("FILM ", name, ": waited in vain")
			return false
		await get_tree().process_frame
		limit -= get_process_delta_time()
	return true

## Waits until this person speaks, by mouth or on the telephone.
func speaks(window: String, limit := 12.0) -> void:
	await until(func() -> bool: return person(window) != null and person(window).face.talking(), limit)

## Waits until nobody has spoken for a moment.
func silence(moment := 0.3, limit := 20.0) -> void:
	await until(func() -> bool: return director.clock > director.heard_until + moment, limit)

# --- who and where ----------------------------------------------------------------------------------------------------------

func person(window: String) -> Character:
	return director.person(window)

func desk(window: String) -> Workstation:
	return level.station(window)

## A place in the space of a desk: the sitter is at +Z and looks to -Z.
func by_desk(window: String, at: Vector3) -> Vector3:
	return desk(window).global_transform * at

## A place in the space of a room: the door is at the origin, and the room goes to -Z.
func in_room(session: String, at: Vector3) -> Vector3:
	return level.room(session).global_transform * at

# --- pictures ---------------------------------------------------------------------------------------------------------------

## The film's own camera. Only what people say is written on the picture.
func use_camera() -> void:
	cam.body = player
	player.frozen = true
	cam.make_current()
	if _captions == null:
		_captions = CanvasLayer.new()
		_captions.layer = 20
		_captions.offset.y = 118.0
		add_child(_captions)
	if hud.subtitles.get_parent() != _captions:
		hud.subtitles.reparent(_captions, false)
	hud.visible = false

## The name of the game over the picture, with its address or, in the first scene, without.
func show_card(opening: bool) -> void:
	var card := EndCard.new()
	card.opening = opening
	var layer := CanvasLayer.new()
	layer.layer = 15         # below what is said
	add_child(layer)
	layer.add_child(card)
	card.appear()

## A cut: the camera stands somewhere else, and the keep knows it in the same frame.
func cut(at: Vector3, look: Variant, angle := 50.0, focus: Variant = null) -> void:
	cam.focus = focus
	cam.cut(at, look, angle)
	level.look_again()

## The next dice of the director show this: for a line that has to be the one that was written into the script.
func roll(want: int, of: int) -> void:
	var dice := RandomNumberGenerator.new()
	for i in 1000:
		dice.seed = i
		if dice.randi() % of == want:
			director.dice.seed = i
			return

## The eyes of the visitor.
func use_eyes() -> void:
	cam.body = null
	player.frozen = false
	player.camera.make_current()
	if hud.subtitles.get_parent() != hud:
		hud.subtitles.reparent(hud, false)
		hud.move_child(hud.subtitles, hud.visor.get_index() + 1)
	hud.visible = true

# --- the visitor --------------------------------------------------------------------------------------------------------------

func stand(at: Vector3, look: Variant) -> void:
	player.place(Transform3D(Basis.IDENTITY, at))
	player.look_toward(FilmCamera.spot(look))
	_spin = Vector2.ZERO
	_look = look

func look_at(what: Variant) -> void:
	_look = what

## Walks with the same keys as everybody. pace: a share of the usual speed. Await it.
func walk(points: Array, pace := 0.5) -> void:
	var speed := 0.0
	for i in points.size():
		var goal: Vector3 = points[i]
		var last := i == points.size() - 1
		var limit := 12.0
		while limit > 0.0:
			var delta := get_process_delta_time()
			limit -= delta
			var to := goal - player.global_position
			to.y = 0.0
			if to.length() < (0.12 if last else 0.5):
				break
			speed = move_toward(speed, minf(pace, sqrt(2.0 * BRAKE * to.length()) / Player.WALK) if last else pace, delta * 1.1)
			var way := Basis(Vector3.UP, -player.yaw) * to.normalized()
			_push(Vector2(way.x, way.z) * maxf(speed, 0.08))
			await get_tree().process_frame
	_push(Vector2.ZERO)

func _push(way: Vector2) -> void:
	var dead := 0.2
	var strong := way.normalized() * (dead + (1.0 - dead) * way.length()) if way.length() > 0.001 else Vector2.ZERO
	for pair: Array in [["move_left", -strong.x], ["move_right", strong.x], ["move_forward", -strong.y], ["move_back", strong.y]]:
		if pair[1] > 0.0:
			Input.action_press(pair[0], pair[1])
		else:
			Input.action_release(pair[0])

func key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)

func tap(code: Key) -> void:
	key(code, true)
	await wait(0.12)
	key(code, false)

## The visitor holds a key and says something. Await it.
func ask(text: String, code := KEY_V) -> void:
	tape.dictate(text)
	var found: Dictionary = tape.recording(film.VISITOR, text)
	if found.is_empty():
		tape.note_missing(film.VISITOR, text)
	film.recorder.line = found.get("stream", _hiss())
	key(code, true)
	await wait(film.recorder.LEAD)
	print("FILM says %d %.2f VISITOR: %s" % [Engine.get_process_frames(), film.recorder.line.get_length(), text])
	await wait(film.recorder.line.get_length() + 0.35)
	key(code, false)

static func _hiss() -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 16000
	var data := PackedByteArray()
	data.resize(16000 * 4)
	for i in data.size() / 2:
		data.encode_s16(i * 2, randi_range(-300, 300))
	wav.data = data
	return wav

func _process(delta: float) -> void:
	if _look == null or film.main.player == null or not player.camera.current:
		return
	var to := FilmCamera.spot(_look) - player.eye_position()
	if to.length() < 0.05:
		return
	var goal := Vector2(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
	var off := Vector2(wrapf(goal.x - player.yaw, -PI, PI), goal.y - player.pitch)
	_spin += (off * TURN * TURN - _spin * 2.0 * TURN) * minf(delta, 0.05)
	player.yaw = wrapf(player.yaw + _spin.x * delta, -PI, PI)
	player.pitch = clampf(player.pitch + _spin.y * delta, -1.5, 1.5)
