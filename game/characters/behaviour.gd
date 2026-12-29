class_name CharacterBehaviour
extends RefCounted
## What a person does when nobody asks anything of them. One routine for each agent state (see docs/DESIGN.md).
##
## Every routine is a coroutine that holds a number. interrupt() and state_changed() take the number away, and the
## routine ends at its next step.

const LOOK_AROUND := 14.0        ## how far a person who needs you can tell where you are

const SMALL_TALK := 45.0         ## seconds between two chats of the same person
const UP_FOR := 60.0             ## at least so long does somebody stay up who was woken, even with nothing to do

static var _taken := {}          ## idle spot (rounded global position) -> Character
static var _loafers := {}        ## Character -> true, for those who stand about and may be talked to

var glances := true              ## may look up at someone who comes close
var c: Character
var _me := 0
var _fresh := true               ## the state is new: do its one-time gesture
var _screen := false             ## eyes on the monitor
var _seek_you := false           ## eyes on the player
var _spot := Vector3.INF
var _last_bench := 0.0
var _last_chat := -SMALL_TALK
var _partner: Character
var _running := false
var _up_until := 0.0
var _newcomer := true            ## nobody has seen them awake: who sleeps already when the game starts just sleeps

func _init(character: Character) -> void:
	c = character

func start() -> void:
	_running = c.is_inside_tree()
	_run()

func state_changed() -> void:
	_fresh = true
	if _running and not c.is_busy():
		_run()

## Someone else leads now.
func interrupt() -> void:
	_me += 1
	_get_going()
	_clear()
	c.halt()

## They are done. Only the last of several to end counts.
func resume() -> void:
	if not _running or c.is_busy():
		return
	_me += 1
	var me := _me
	if await rest(randf_range(0.5, 1.1), me) and not c.is_busy():
		_run()

## Somebody asks for a gesture that takes so many seconds. Who sleeps wakes for it, and then finds something to do.
func rouse(seconds: float) -> void:
	if not c.asleep and not c.sleep.nodding():
		return
	_me += 1
	var me := _me
	_get_going()
	_clear()
	c.desk_pose(&"sit_breathe", 0.5)
	if await rest(seconds + 0.5, me) and not c.is_busy():
		_run()

func look_target(cam: Camera3D) -> Variant:
	if _seek_you and cam and cam.global_position.distance_to(c.global_position) < LOOK_AROUND:
		return cam.global_position
	if is_instance_valid(_partner) and _partner.is_inside_tree():
		return _partner.head_position()
	if _screen and c.station:
		var s := c.station.screen
		return s.global_position if s and s.is_inside_tree() else c.station.to_global(Vector3(0, 1.12, -0.5))
	return null

func rest(seconds: float, me: int) -> bool:
	await c.pause(seconds)
	return me == _me

func _clear() -> void:
	_screen = false
	_seek_you = false
	glances = true
	c.let_go()
	c.mixer.upper_off(0.4)
	c.rig.tap_goal = 0.0
	c.rig.lean_goal = 0.0
	c.rig.slump_goal = 0.0
	c.rig.breath_depth = 1.0
	c.rig.left_hand_goal = 1.0
	c.rig.right_hand_goal = 1.0
	_leave_spot()
	_part()

func _run() -> void:
	if not _running:
		return
	_me += 1
	var slept := c.asleep
	_clear()
	var fresh := _fresh and not People.is_asleep(c.agent)
	_fresh = false
	if c.station and not _sleepy():
		_newcomer = false
	if slept:
		var me := _me
		if not await _wake(me): return
	if c.station == null and c.state in ["working", "limit_reached", "unknown"]:
		_stand_by(_me)
		return
	match c.state:
		"working": _work(_me)
		"needs_input": _call_you(_me)
		"done": _rejoice(_me, fresh)
		"errored": _rage(_me, fresh)
		"limit_reached": _sulk(_me)
		"unknown": _stare(_me)
		_: _idle(_me)

# ---------------------------------------------------------------- routines

func _work(me: int) -> void:
	c.face.mood = "focus"
	if not await _sit(me):
		return
	_last_bench = Time.get_ticks_msec() * 0.001 if _last_bench == 0.0 else _last_bench
	c.rig.typing_goal = 1.0
	while me == _me:
		_screen = true
		c.rig.lean_goal = randf_range(0.03, 0.10)
		c.rig.side_goal = randf_range(-0.03, 0.03)
		c.rig.tap_goal = 1.0
		c.desk_pose([&"sit_a", &"sit_breathe", &"sit_b"].pick_random(), 1.0)
		if not await rest(randf_range(6.0, 15.0), me):
			return
		c.rig.tap_goal = 0.0
		var dice := randf()
		if dice < 0.50:
			if not await rest(randf_range(0.8, 2.6), me): return
		elif dice < 0.62:
			if not await _desk_act(&"sit_scratch", me, 1.0, 0.0): return
		elif dice < 0.72:
			c.face.mood = "doubt"
			if not await _desk_act(&"sit_think", me, 0.0, 0.0, 0.5): return
			c.face.mood = "focus"
		elif dice < 0.80:
			if not await _desk_act(&"sit_touch_face", me, 1.0 if c.gender == "m" else 0.0, 0.0 if c.gender == "m" else 1.0): return
		elif dice < 0.85:
			if not await _desk_act(&"sit_yawn", me, 1.0, 0.0): return
		elif dice < 0.90:
			_screen = false
			if not await _desk_act(&"sit_look", me, 1.0, 1.0): return
		elif _now() - _last_bench > 100.0:
			_last_bench = _now()
			if not await _read_papers(me): return

func _call_you(me: int) -> void:
	c.face.mood = "alert"
	glances = false
	if c.station and not await c.go(c.station.stand.global_transform):
		return
	if me != _me:
		return
	var greeted := false
	while me == _me:
		if _you_are_near():
			_seek_you = true
			c.turn_to(_you().global_position)
			if not await rest(0.7, me): return
			if not greeted or randf() < 0.4:
				greeted = true
				if not await rest(c.play_once([&"wave_a", &"wave_b"].pick_random()), me): return
			_wait_about()
			if not await rest(randf_range(4.0, 7.0), me): return
		else:
			_seek_you = false
			greeted = false
			if not await _look_out(c.play_once([&"look_a", &"look_b"].pick_random()), me): return
			if not await _look_out(c.play_once(&"wave_b"), me): return
			_wait_about()
			if not await _look_out(randf_range(4.0, 7.0), me): return

func _wait_about() -> void:
	c.mixer.play([&"wait_a", &"wait_b", &"nervous"].pick_random(), 0.6, 1.0, randf_range(0.0, 10.0))

## Waits, but not beyond the moment when you come near.
func _look_out(seconds: float, me: int) -> bool:
	while seconds > 0.0 and not _you_are_near():
		if not await rest(minf(seconds, 0.3), me): return false
		seconds -= 0.3
	return me == _me

func _idle(me: int) -> void:
	c.face.mood = "friendly" if c.state == "done" else "calm"
	if c.posture == Character.Posture.SEATED and not _sleepy():
		c.rig.typing_goal = 0.0
		if not await _lounge(me, randf_range(12.0, 30.0)): return
	while me == _me:
		if _sleepy():
			if not await _sleep(me): return
			c.face.mood = "calm"
			if not await _lounge(me, randf_range(12.0, 30.0)): return
		var mate := _free_mate()
		var spot := _free_spot()
		if mate:
			if not await _chat(mate, me): return
		elif not spot.is_empty():
			if not await _visit(spot, me): return
		elif c.station:
			if not await _coffee(c.station.visitor.global_transform, me): return
		else:
			_loafers[c] = true
			c.mixer.play([&"idle_a", &"idle_b", &"idle_c"].pick_random(), 0.8)
			if not await rest(randf_range(8.0, 14.0), me): return
		_leave_spot()
		if c.station and randf() < 0.65:
			if not await _sit(me): return
			if not await _lounge(me, randf_range(20.0, 45.0)): return

func _rejoice(me: int, fresh: bool) -> void:
	c.face.mood = "happy"
	if fresh:
		if c.station and not await c.go(c.station.stand.global_transform): return
		if me != _me: return
		_seek_you = _you_are_near()
		if not await rest(c.play_once([&"cheer_b", &"clap", &"cheer_b"].pick_random()), me): return
		_seek_you = false
		c.mixer.play(&"idle_b", 0.6)
		if not await rest(randf_range(3.0, 6.0), me): return
	await _idle(me)

func _rage(me: int, fresh: bool) -> void:
	c.face.mood = "angry"
	glances = false
	if c.station:
		var s := c.station.stand.global_transform
		var at := s.looking_at(Vector3(c.station.global_position.x, s.origin.y, c.station.global_position.z) + c.station.global_basis * Vector3(0, 0, -0.4))
		if not await c.go(at): return
	if me != _me: return
	_screen = true
	if fresh:
		if not await rest(c.play_once(&"shake_arms"), me): return
	while me == _me:
		c.mixer.play(&"angry", 0.5, 1.0, randf_range(0.0, 8.0))
		if not await rest(randf_range(4.0, 8.0), me): return
		if not await rest(c.play_once([&"shake_arms", &"scratch_head", &"shrug"].pick_random()), me): return

func _sulk(me: int) -> void:
	c.face.mood = "weary"
	if not await _sit(me): return
	c.rig.typing_goal = 0.0
	c.rig.slump_goal = 1.0
	c.hold("headphones")
	while me == _me:
		c.mixer.play([&"chair_relaxed", &"chair_a"].pick_random(), 1.0, 0.8, randf_range(0.0, 10.0))
		if not await rest(randf_range(12.0, 25.0), me): return
		if randf() < 0.35:
			if not await _desk_act(&"sit_yawn", me, 1.0, 1.0): return

func _stare(me: int) -> void:
	c.face.mood = "blank"
	glances = false
	if not await _sit(me): return
	_screen = true
	c.rig.typing_goal = 1.0
	c.rig.breath_depth = 0.5
	c.desk_pose(&"sit_breathe", 1.0)

## For people whose work is at a desk and who have none.
func _stand_by(me: int) -> void:
	c.face.mood = {"working": "focus", "limit_reached": "weary"}.get(c.state, "blank")
	while me == _me:
		if not await rest(c.mixer.play([&"idle_a", &"idle_b", &"idle_c"].pick_random(), 0.8) - 0.8, me): return

# ---------------------------------------------------------------- sleep

func _sleepy() -> bool:
	return c.station != null and People.is_asleep(c.agent) and _now() >= _up_until

## Back to the desk, a yawn, the head sinks once and again, and then to sleep until something comes.
func _sleep(me: int) -> bool:
	var at_once := _newcomer and c.posture == Character.Posture.SEATED
	_newcomer = false
	if not await _sit(me): return false
	glances = false
	c.rig.typing_goal = 0.0
	if not at_once:
		c.face.mood = "weary"
		if not await rest(c.mixer.play(&"sit_yawn", 0.8) - 0.6, me): return false
		c.mixer.play(&"sit_breathe", 1.0, 0.8)
		if not await rest(randf_range(2.0, 4.0), me): return false
		c.sleep.nod_off()
		if not await rest(CharacterSleep.NOD_OFF, me): return false
	if _sleepy():
		c.fall_asleep(at_once)
		c.mixer.play(&"sit_breathe", 1.0, 0.8)
	var read := int(c.agent.get("unread", 0))
	while _sleepy():
		if not await rest(0.5, me): return false
		var mail := int(c.agent.get("unread", 0))
		if mail > read or c.station.phone and c.station.phone.ringing:
			break
		read = mail
	return await _wake(me)

## Up with a start, a look around, and a stretch.
func _wake(me: int) -> bool:
	_get_going()
	if c.posture != Character.Posture.SEATED:
		return me == _me
	c.rig.typing_goal = 0.0
	c.face.mood = "alert"
	c.mixer.play(&"sit_breathe", 0.2)
	if not await rest(0.7, me): return false
	c.face.mood = "blank"
	var rate := 1.0 if c.gender == "f" else 1.5
	if not await rest(minf(c.mixer.play(&"sit_look", 0.5, rate), 3.4), me): return false
	c.face.mood = "weary"
	c.mixer.play(&"sit_breathe", 0.8)
	if not await rest(c.mixer.upper(&"stretch", 0.6, 1.35) - 0.7, me): return false
	c.mixer.upper_off(0.6)
	return await rest(0.4, me)

func _get_going() -> void:
	_newcomer = false
	if c.asleep or c.sleep.nodding():
		_up_until = _now() + randf_range(UP_FOR, 2.0 * UP_FOR)
		c.wake_up()

# ---------------------------------------------------------------- acts

func _sit(me: int) -> bool:
	return await c.sit() and me == _me

## A seated clip that takes one hand or both off the desk.
func _desk_act(clip: StringName, me: int, left: float, right: float, share := 1.0) -> bool:
	c.rig.left_hand_goal = left
	c.rig.right_hand_goal = right
	var seconds := c.mixer.play(clip, 0.6, 1.0) * share
	if not await rest(seconds - 0.5, me): return false
	c.rig.left_hand_goal = 1.0
	c.rig.right_hand_goal = 1.0
	return true

func _lounge(me: int, seconds: float) -> bool:
	c.rig.typing_goal = 0.0
	_screen = false
	c.mixer.play([&"chair_a", &"chair_relaxed"].pick_random(), 1.0, 1.0, randf_range(0.0, 12.0))
	if not await rest(seconds * 0.5, me): return false
	var act: StringName = [&"yawn", &"stretch", &"touch_face"].pick_random()
	if not await rest(c.mixer.upper(act, 0.6) - 0.6, me): return false
	c.mixer.upper_off(0.6)
	return await rest(seconds * 0.5, me)

func _read_papers(me: int) -> bool:
	_screen = false
	if not await c.go(c.station.visitor.global_transform) or me != _me: return false
	var seconds := c.mixer.play(&"read", 0.5)
	if not await rest(1.7 if c.gender == "f" else 1.0, me): return false
	c.hold("papers")
	if not await rest(seconds * 0.84 - 1.4, me): return false
	c.let_go("papers")
	if not await rest(seconds * 0.12, me): return false
	return await _sit(me)

func _coffee(at: Transform3D, me: int) -> bool:
	if not await c.go(at, true) or me != _me: return false
	_loafers[c] = true
	c.mixer.play(&"hold_cup", 0.6, 1.0, randf_range(0.0, 10.0))
	if not await rest(randf_range(4.0, 12.0), me): return false
	if not await rest(c.mixer.play(&"drink", 0.6) - 0.6, me): return false
	c.mixer.play(&"hold_cup", 0.6)
	return true

func _visit(spot: Dictionary, me: int) -> bool:
	var at: Transform3D = spot["transform"]
	_spot = at.origin.snappedf(0.1)
	_taken[_spot] = c
	if spot["anim"] in ["stand", "lean"]:
		return await _coffee(at, me)
	if not await c.go(at) or me != _me: return false
	_loafers[c] = true
	for i in randi_range(2, 4):
		var clip: StringName = [&"look_a", &"look_b", &"think", &"idle_c", &"touch_face"].pick_random()
		if not await rest(minf(c.mixer.play(clip, 0.5), 14.0) - 0.5, me): return false
	return true

## Walks up to someone who stands about, and the two take turns. Nothing is heard: sound is for real messages.
func _chat(mate: Character, me: int) -> bool:
	_last_chat = _now()
	var way := (c.global_position - mate.global_position) * Vector3(1, 0, 1)
	var at := mate.global_position + way.normalized() * 1.15
	if not await c.go(Transform3D(Basis.looking_at(-way.normalized()), at)) or me != _me: return false
	var other := mate.behaviour
	if not _loafers.has(mate) or mate.is_busy(): return true
	other._join(c)
	_partner = mate
	c.face.mood = "friendly"
	for i in randi_range(4, 7):
		_take_turn(i % 2 == 0)
		other._take_turn(i % 2 == 1)
		if not await rest(randf_range(3.5, 7.0), me): return false
		if other._partner != c: break
	_part()
	return true

func _join(guest: Character) -> void:
	_me += 1
	_last_chat = _now()
	_loafers.erase(c)
	_partner = guest
	c.face.mood = "friendly"
	c.turn_to(guest.global_position)

func _take_turn(talks: bool) -> void:
	c.face.murmuring = talks
	if c.posture != Character.Posture.STANDING or c.holds("mug"):
		if not talks: c.rig.nod(true)
		return
	var clips: Array = [&"talk_a", &"talk_b", &"talk_relaxed", &"talk_excited"] if talks else [&"listen_a", &"listen_b", &"listen_relaxed", &"listen_yes_a"]
	c.mixer.play(clips.pick_random(), 0.6, 1.0, randf_range(0.0, 1.5))

## Ends the chat on both sides. The one who was joined goes on with the day.
func _part() -> void:
	var mate := _partner
	_partner = null
	c.face.murmuring = false
	if is_instance_valid(mate) and mate.behaviour._partner == c:
		mate.behaviour._partner = null
		mate.behaviour.resume()

func _free_mate() -> Character:
	if _now() - _last_chat < SMALL_TALK:
		return null
	for other: Variant in _loafers.keys():
		if not is_instance_valid(other):
			_loafers.erase(other)
		elif other != c and not other.is_busy() and other.is_inside_tree() and other.global_position.distance_to(c.global_position) < 9.0 and other.behaviour._room() == _room():
			return other
	return null

func _leave_spot() -> void:
	_loafers.erase(c)
	if _spot != Vector3.INF:
		_taken.erase(_spot)
		_spot = Vector3.INF

## A place of the room where nobody is, in world space, or {}.
func _free_spot() -> Dictionary:
	var room := _room()
	if room == null:
		return {}
	var free: Array[Dictionary] = []
	for s: Dictionary in room.idle_spots():
		if s.get("anim", "stand") == "sit":
			continue
		var at: Transform3D = room.global_transform * (s["transform"] as Transform3D)
		var owner: Variant = _taken.get(at.origin.snappedf(0.1))
		if not is_instance_valid(owner):
			free.append({"transform": at, "anim": s.get("anim", "stand")})
	return free.pick_random() if not free.is_empty() else {}

func _room() -> Room:
	var node: Node = c.station
	while node and not node is Room:
		node = node.get_parent()
	return node as Room

func _you() -> Camera3D:
	return c.get_viewport().get_camera_3d()

func _you_are_near() -> bool:
	var cam := _you()
	return cam != null and cam.global_position.distance_to(c.global_position) < LOOK_AROUND and absf(cam.global_position.y - c.global_position.y) < 3.5

func _now() -> float:
	return Time.get_ticks_msec() * 0.001
