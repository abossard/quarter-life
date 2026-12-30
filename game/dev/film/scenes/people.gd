extends "res://dev/film/film_scene.gd"
## Faces. Then one person whose session goes on for a week, and one who has nothing to do.

const FilmCounter := preload("res://dev/film/film_counter.gd")
const OLD := "w-mix"
const TIRED := "w-till"
const WEEK := 190.0          ## hours
const LAPSE := 5.0           ## seconds that they take

var _nods := 0.0             ## when the head of the tired one began to sink

func rooms() -> Array:
	return ["s-kitchen", "s-checkout"]

func set_stage() -> void:
	use_camera()
	_face("w-menu", 1.0, 38.0)
	await wait(3.0)
	tape.cue("asleep")      # first comes a yawn, while nobody looks
	_watch()

func play() -> void:
	loop_from_here()
	for f: String in ["w-menu", "w-plants"]:
		_face(f, 1.0 if f == "w-menu" else -1.0, 38.0)
		cam.glide(2.4, [by_desk(f, Vector3(0.8 if f == "w-menu" else -0.8, 1.45, -0.45))], [person(f)], 36.0, 0.0, 0.0)
		await wait(2.0)
	# One of them only came for a minute.
	_face(OLD, 1.0, 36.0)
	cam.glide(13.0, [by_desk(OLD, Vector3(0.7, 1.4, -0.4))], [person(OLD)], 31.0, 0.0, 0.2)
	var counter := FilmCounter.new()
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	layer.add_child(counter)
	counter.window = OLD
	tape.cue("young")
	await speaks(OLD)
	await silence(0.2)
	var began: float = film.clock
	var from: float = film.hours
	await until(func() -> bool:
		var t := clampf((film.clock - began) / LAPSE, 0.0, 1.0)
		film.hours = from + (exp(t * log(1.0 + WEEK)) - 1.0)      # the first hours count most
		# The game looks at the clock now and then, and nobody ages before your eyes. Here they have to keep up with it.
		person(OLD).age.read()
		person(OLD).age.show(People.age_of(person(OLD).agent))
		return t >= 1.0, LAPSE + 2.0)
	poster()
	tape.cue("old")
	await speaks(OLD)
	await silence(0.5)
	await until(func() -> bool: return _nods > 0.0 and film.clock > _nods + CharacterSleep.NOD_OFF - 2.2, 8.0)
	layer.queue_free()
	var desk_top := by_desk(TIRED, Vector3(0, 1.1, 0.25))
	cut(by_desk(TIRED, Vector3(-1.5, 1.5, -1.0)), desk_top, 34.0, person(TIRED))
	cam.glide(6.0, [by_desk(TIRED, Vector3(-1.2, 1.35, -0.85))], [desk_top, desk_top], 29.0, 0.0, 0.3)
	await until(func() -> bool: return person(TIRED).asleep, 5.0)
	await wait(1.8)

func _watch() -> void:
	await until(func() -> bool: return person(TIRED).sleep.nodding(), 30.0)
	_nods = film.clock

func _face(window: String, side: float, angle: float) -> void:
	cut(by_desk(window, Vector3(side, 1.5, -0.5)), person(window), angle, person(window))
	cam.blur = 0.5
