extends Node3D
## The director's scenes, one picture each, in the keep of the fixture: a call, a visit, a notice, a talk with you, an
## answer, somebody who arrives, somebody who leaves. Run it with tools/shot.sh and --fixture=res://dev/fixtures/keep.json

const Main := preload("res://boot/main.tscn")
const CALLER := "w-builder"
const CALLED := "w-reviewer"
const QUESTION := "The retry branch is ready. Can you look at the backoff in client.go before I merge it?"

var main: Node
var _d: Director
var _watching := false     ## drawing is slow without a GPU, and nobody watches the parts in between

func _process(_delta: float) -> void:
	# Not never: what goes to the GPU is sent with a frame.
	RenderingServer.render_loop_enabled = _watching or Engine.get_process_frames() % 10 == 0

func _ready() -> void:
	main = Main.instantiate()
	main.greets = false
	add_child(main)
	_d = main.director

func ready_for_shot() -> bool:
	return main.playing

## --shots=tour|rooms|desks: the pictures of boot/main.gd, which start sooner here. --shots=film: what the tour sees,
## every four seconds.
func shots() -> Array[Dictionary]:
	if Net.user_arg("shots") == "film":
		return _film()
	if Net.user_arg("shots") != "":
		_watching = true
		return main.shots()
	Net.hold_tape(true)      # only what happens here
	Settings.announcer = false
	main.hud.visible = false
	var list: Array[Dictionary] = []
	for act: Array in [["ring", _ring], ["call", _call], ["noted", _noted], ["visit", _visit], ["notice", _notice],
			["talk", _talk], ["answer", _answer], ["radio", _radio], ["arrive", _arrive], ["leave", _leave]]:
		var shot := {"name": act[0], "fov": 62.0, "wait": 4}
		shot["do"] = _play.bind(act[1], shot)
		list.append(shot)
	return list

## Runs an act without drawing, up to the moment of the picture.
func _play(act: Callable, shot: Dictionary) -> void:
	_watching = false
	get_viewport().disable_3d = true
	main.hud.visible = false
	await _calm()
	await act.call(shot)
	main.player.frozen = true
	main.player.place(Transform3D(Basis.IDENTITY, (shot["from"] as Vector3) - Vector3(0, 1.66, 0)))
	get_viewport().disable_3d = false
	_watching = true

func _film() -> Array[Dictionary]:
	main._start_tour()
	var out: Array[Dictionary] = []
	for i in 56:
		var shot := {"name": "film_%03d" % (i * 4), "wait": 3}
		shot["do"] = func() -> void:
			_watching = false
			get_viewport().disable_3d = true
			main.tour._cam.make_current()
			await _d.pause(4.0)
			var cam: Camera3D = main.tour._cam
			shot.merge({"from": cam.global_position, "look": cam.global_position - cam.global_basis.z, "fov": cam.fov}, true)
			get_viewport().disable_3d = false
			_watching = true
		out.append(shot)
	return out

func _calm() -> void:
	for c: Dictionary in [{"window": CALLER}, {"window": CALLED}]:
		_d.calls.release(c["window"])
	Bus.talk_ended.emit(_d.talk.partner)
	await _until(func() -> bool: return _d.calls.plan.running.is_empty() and not _d.talk.has(CALLER), 12.0)
	await _d.pause(2.5)

func _until(check: Callable, limit := 40.0) -> void:
	var end := _d.clock + limit
	while _d.clock < end and not check.call():
		await get_tree().process_frame

func _stand_by(window: String) -> void:
	main.player.place(_d.station(window).visitor.global_transform.orthonormalized())

func _mail(from: String, to: String, text: String) -> void:
	Bus.mail_received.emit({"kind": "message" if to != "" else "notice", "session": "s-api", "from": {"kind": "agent", "window": from, "name": Store.real_name_of(from)},
		"to": {"kind": "agent", "window": to, "name": Store.real_name_of(to)} if to != "" else null, "text": text, "subject": ""})

## Waits until somebody says something, and a little longer.
func _line(more := 1.4) -> void:
	await Bus.subtitle
	await _d.pause(more)

## A place at eye height from which nothing hides these heads, not behind their backs, and not too far away.
func _see(shot: Dictionary, windows: Array, height := 1.55, near := 1.9) -> void:
	var heads: Array[Vector3] = []
	var mid := Vector3.ZERO
	var front := Vector3.ZERO
	for w: String in windows:
		var c := _d.person(w)
		heads.append(c.head_position())
		mid += c.head_position() / windows.size()
		front -= c.global_basis.z
	var home := main.level.room_at(mid) as Room
	var best := -INF
	var space := get_world_3d().direct_space_state
	for i in 36:
		for step in 5:
			var dir := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 36.0)
			var at := Vector3(mid.x, 0, mid.z) + dir * (near + step * 0.55)
			at.y = mid.y - 1.3 + height if heads.size() > 1 else mid.y + 0.25
			if main.level.room_at(at) != home:
				continue
			var score := dir.dot(front.normalized()) * 0.8 - absf(absf(dir.dot(front.normalized())) - 0.6) - step * 0.25
			for h in heads:
				if not space.intersect_ray(PhysicsRayQueryParameters3D.create(at, h - (h - at).normalized() * 0.45, 1)).is_empty():
					score -= 5.0
				if at.distance_to(h) < 1.4:
					score -= 3.0
			if score > best:
				best = score
				shot["from"] = at
	shot["look"] = mid - Vector3(0, 0.22, 0)

func _ring(shot: Dictionary) -> void:
	_stand_by(CALLED)
	_d.walk_over = {}
	_mail(CALLER, CALLED, QUESTION)
	await _d.calls.call_started
	await _until(func() -> bool: return _d.person(CALLER).is_busy() if _d.person(CALLER).has_method("is_busy") else true, 6.0)
	await _d.pause(2.4)
	_see(shot, [CALLER, CALLED])

func _call(shot: Dictionary) -> void:
	_stand_by(CALLED)
	_mail(CALLER, CALLED, QUESTION)
	await _line()
	_see(shot, [CALLER])

func _noted(shot: Dictionary) -> void:
	_stand_by(CALLED)
	_mail(CALLER, CALLED, "Ship it?")
	await _line(0.4)
	await _line(0.3)
	_see(shot, [CALLED])

func _visit(shot: Dictionary) -> void:
	_stand_by(CALLED)
	_d.walk_over = {"working": 1.0, "idle": 1.0, "done": 1.0}
	_mail(CALLER, CALLED, QUESTION)
	await _line(1.8)
	_see(shot, [CALLER, CALLED])

func _notice(shot: Dictionary) -> void:
	_stand_by(CALLED)
	_mail(CALLER, "", "Merging the retry branch in five minutes. Rebase if you touch the client.")
	await _line(2.0)
	var room: Room = main.level.room("s-api")
	shot["from"] = room.global_transform * Vector3(0.4, 1.9, -1.6)
	shot["look"] = room.global_transform * Vector3(-0.3, 1.9, -12.0)
	shot["fov"] = 84.0
	main.hud.visible = true

func _talk(shot: Dictionary) -> void:
	_stand_by(CALLER)
	Bus.talk_started.emit(CALLER)
	await _d.pause(2.6)
	_eyes(shot, CALLER)

func _answer(shot: Dictionary) -> void:
	_stand_by(CALLER)
	Bus.answer_ready.emit(CALLER, {"text": "**All tests pass.** I raised the limit to thirty seconds, and wrote a test for the jitter.\n\n- `client.go`: backoff with jitter\n- `client_test.go`: 3 new tests",
		"spoken": "All tests pass. I raised the limit to thirty seconds, and wrote a test for the jitter."})
	await _line(1.6)
	_eyes(shot, CALLER)
	main.hud.visible = true

## What you see when you stand beside a desk and talk.
func _eyes(shot: Dictionary, window: String) -> void:
	var at := _d.station(window).visitor.global_position
	var head := _d.person(window).head_position()
	shot["from"] = Vector3(at.x, at.y + 1.66, at.z)
	shot["look"] = head - Vector3(0, 0.2, 0)

func _radio(shot: Dictionary) -> void:
	main.player.place(main.level.spawn_transform())
	Bus.answer_ready.emit(CALLED, {"text": "I looked at it. The backoff is right now.", "spoken": "I looked at it. The backoff is right now."})
	await _line(1.4)
	shot["from"] = Vector3(0.8, 1.7, 29.0) if main.level.spawn_transform().origin.z > 40.0 else Vector3(0, 1.7, 3)
	shot["look"] = Vector3(-0.4, 2.7, 0)
	shot["fov"] = 78.0
	main.hud.visible = true

func _arrive(shot: Dictionary) -> void:
	_stand_by(CALLED)
	var agent: Dictionary = Store.agent(CALLER).duplicate(true)
	Store.apply_agent(CALLER, null)
	await _until(func() -> bool: return _d.person(CALLER) == null, 3.0)
	await _d.pause(16.0)
	Store.apply_agent(CALLER, agent)
	await _until(func() -> bool: return _d.person(CALLER) != null)
	await _until(func() -> bool: return main.level.room_at(_d.person(CALLER).global_position) != null)
	await _d.pause(0.7)
	_see(shot, [CALLER], 1.55, 2.6)

func _leave(shot: Dictionary) -> void:
	_stand_by(CALLED)
	await _d.pause(14.0)
	var c := _d.person(CALLER)
	Store.apply_agent(CALLER, null)
	await _until(func() -> bool: return _d.person(CALLER) == null, 3.0)
	await _until(func() -> bool: return c.station == null, 12.0)
	await _d.pause(0.9)
	_d.characters[CALLER] = c      # for the camera only
	_see(shot, [CALLER], 1.55, 2.4)
	_d.characters.erase(CALLER)
