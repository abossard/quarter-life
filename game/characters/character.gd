class_name Character
extends CharacterBody3D
## One agent. Owner: characters module. Origin between the feet, faces -Z.
##
## What a person does of their own accord follows from `state` and lives in CharacterBehaviour. The methods below take
## over for as long as they last: a phone call, a talk, an errand. Afterwards the person goes back to what their state asks.

signal arrived()
signal speech_finished()
signal fell_asleep()             ## the head is down and the eyes are shut; also right after setup
signal woke_up()
signal _stepped()                ## every frame that this person lives through: none in a pause

enum Posture { SEATED, STANDING, WALKING, CHANGING }

const LAYER := 4                 ## physics layer 3, "characters"
const WALK := {"m": 1.30, "f": 1.22}
const NEAR := 7.0                ## closer than this everything moves on every frame
const TURN_SEATED := 1.25        ## radians that head and shoulders cover on a chair
const TURN_STANDING := 0.6
const SEATED_SINK := -0.02       ## the clips were made for a seat a little higher than 0.46
const ROLL := 1.15               ## metres a second in a wheelchair
const ROOM := 0.85               ## how far a wheelchair rolls back from the desk
const ARM_REACH := 1.25          ## a desk phone further away than this from the chest is left alone

## Props in the right hand, in the frame of CharacterRig.in_palm. The mug stands upright in the fist of someone who holds
## it before the chest; the clipboard lies between both hands, turned to the eyes.
const MUG := Transform3D(Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0.10, 0.045, 0.0))
const MUG_RIM := Vector3(0.018, 0.047, -0.032)      ## in its own frame: the side that is low when they drink
const PAPERS := Transform3D(Vector3(0, -1, 0), Vector3(-0.69, 0, 0.72), Vector3(-0.72, 0, -0.69), Vector3(0.11, 0.16, 0.0))

## How a handset lies on a desk phone (DeskPhone.CRADLE).
const CRADLE := Transform3D(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0.146, -0.058))

## Tests and film set this, so that people move although no camera sees them.
static var always_animate := false

var window_id := ""
var state := "idle"
var station: Workstation

var agent := {}
var avatar := ""
var gender := "m"
var posture := Posture.STANDING
var skeleton: Skeleton3D
var age: CharacterAge
var sleep: CharacterSleep
var asleep := false
var mixer: BodyMixer
var rig: CharacterRig
var face: CharacterFace
var behaviour: CharacterBehaviour
var tag: CharacterTag
var wear: CharacterWear          ## lanyard, badge and headgear
var chair: Wheelchair            ## null for people on foot. Who has one is SEATED at the desk and STANDING away from it
var size := 1.0                  ## of the figure
var on_phone := false
var listening := false

var _figure := Node3D.new()
var _shape := CollisionShape3D.new()
var _mouth := Marker3D.new()
var _hand := Node3D.new()        ## follows the right hand
var _crown := Node3D.new()       ## follows the head
var _agent_nav: NavigationAgent3D
var _seen: VisibleOnScreenNotifier3D
var _voice: AudioStreamPlayer3D
var _own_voice := false
var _held := {}                  ## prop id -> Node3D
var _handset: Node3D
var _handset_mine := false
var _handset_of: DeskPhone       ## where it goes back to, also when the person has no station any more
var _handset_from := Transform3D.IDENTITY
var _handset_fly := 1.0
var _errand := false             ## sent somewhere by walk_to, until return_to_station
var _look_node: Node3D
var _glance := 0.0
var _glance_rest := randf_range(2.0, 6.0)
var _move := 0                   ## the current movement; an older one gives up when it sees another number
var _speech := 0
var _call := 0
var _root := {}                  ## clip whose horizontal motion moves the node
var _due := 0.0
var _check := 0.0
var _shadow := true
var _sink := 0.0
var _wheel_way := Vector2.ZERO
var _wheel_rest := 1.0
var _cup := false                ## reaches for the mug in the holder of the chair
var _glide := 0                  ## the current short way in the chair, as _move is for longer ones

func setup(window: Dictionary) -> void:
	window_id = window.get("id", "")
	avatar = Cast.avatar_for(window)
	gender = Cast.entry(avatar)["gender"]
	size = Cast.size_of(avatar)
	name = "Character_" + window_id.validate_node_name()
	collision_layer = LAYER
	collision_mask = 0
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.27
	capsule.height = 1.74
	_shape.shape = capsule
	_shape.position.y = 0.87
	add_child(_shape)
	_figure.name = "Figure"
	_figure.rotation.y = PI      # the clips face +Z
	_figure.scale = Vector3.ONE * size
	add_child(_figure)
	Contact.under(self, Vector2(1.0, 1.0), true, 0.5)
	skeleton = Cast.instantiate(avatar)
	skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	_figure.add_child(skeleton)
	if Cast.uses_wheelchair(window_id):
		chair = Wheelchair.new(window_id)
		add_child(chair)
		capsule.radius = 0.36
		_resize(1.34)
	mixer = WheelchairMixer.new(_figure, skeleton, Cast.clips(gender)) if chair else BodyMixer.new(_figure, skeleton, Cast.clips(gender))
	rig = WheelchairRig.new() if chair else CharacterRig.new()
	rig.name = "Rig"
	skeleton.add_child(rig)
	rig.setup(skeleton)
	rig.hold_handset(Cast.handset_in_head(gender))
	rig.upright = 0.27 if gender == "f" else 0.0
	if chair:
		(rig as WheelchairRig).mount(chair, gender)
	rig.breath_rate = randf_range(0.21, 0.31)
	sleep = CharacterSleep.new()
	skeleton.add_child(sleep)
	sleep.setup(skeleton, rig, gender, Palette.hash_of(window_id + "/sleep"))
	face = CharacterFace.new(skeleton.get_node("Face"))
	_attach("Bip01 R Hand", _hand)
	_attach("Bip01 Head", _crown)
	_mouth.name = "Mouth"
	_mouth.transform = Cast.lips(gender)
	_crown.add_child(_mouth)
	wear = CharacterWear.new(skeleton, _crown, avatar)
	_seen = VisibleOnScreenNotifier3D.new()
	_seen.aabb = AABB(Vector3(-0.9, 0, -0.9), Vector3(1.8, 2.2, 1.8))
	add_child(_seen)
	tag = CharacterTag.new()
	tag.setup(self)
	add_child(tag)
	behaviour = CharacterBehaviour.new(self)
	agent = window["agent"] if window.get("agent") is Dictionary else {}
	age = CharacterAge.new(self)
	_due = randf() * 0.1
	mixer.play([&"idle_a", &"idle_b", &"idle_c"].pick_random(), 0.0, randf_range(0.92, 1.08), randf_range(0.0, 8.0))
	apply(window.get("agent") if window.get("agent") is Dictionary else {})

func _attach(bone: String, node: Node3D) -> void:
	var a := BoneAttachment3D.new()
	a.bone_name = bone
	skeleton.add_child(a)
	a.add_child(node)

func _ready() -> void:
	if skeleton:
		behaviour.start()

# ---------------------------------------------------------------- what the rest of the game calls

func apply(new_agent: Dictionary) -> void:
	agent = new_agent
	var before := state
	state = new_agent.get("state", "idle")
	if skeleton == null:
		return
	tag.refresh()
	wear.apply(window_id, agent)
	if state != before:
		behaviour.state_changed()

func assign(ws: Workstation) -> void:
	station = ws
	if is_inside_tree() and ws.is_inside_tree():
		global_transform = ws.seat.global_transform.orthonormalized()
	else:
		transform = ws.transform * ws.seat.transform
	if skeleton:
		_move += 1
		_glide += 1
		_root = {}
		_roll_chair(true, 0.0)
		_be_seated_now()
		behaviour.start()

## Speaks with lip sync. visemes as in docs/PROTOCOL.md. style: "face" | "phone"
func speak(stream: AudioStream, visemes: Array, style := "face") -> void:
	if skeleton == null:
		_finish_speech.call_deferred()
		return
	if face.talking():
		stop_speaking()
	_speech += 1
	var me := _speech
	behaviour.interrupt()
	var seconds := stream.get_length() if stream else 0.0
	if not visemes.is_empty():
		seconds = maxf(seconds, float(visemes[-1][0]) * 0.001 + 0.05)
	_voice = Sfx.speak_at(stream, _mouth, "face") if stream else null
	_own_voice = _voice == null
	if _own_voice and stream:
		_voice = AudioStreamPlayer3D.new()
		_voice.stream = stream
		_voice.bus = &"Voice"
		_voice.unit_size = 4.0
		_mouth.add_child(_voice)
		_voice.play()
	face.start(visemes, _voice)
	face.mood = _talking_mood()
	_talk_pose(style)
	_face_partner()
	await pause(seconds + 0.1)
	if me == _speech:
		stop_speaking()

func stop_speaking() -> void:
	if skeleton == null or not face.talking():
		return
	_speech += 1
	face.stop()
	if is_instance_valid(_voice):
		_voice.stop()
		if _own_voice:
			_voice.queue_free()
	_voice = null
	mixer.upper_off(0.6)
	if on_phone:
		_phone_pose()
	elif listening:
		_listen_pose("neutral")
	elif posture == Posture.STANDING:
		mixer.play(&"idle_a", 0.6)
	_finish_speech.call_deferred()
	behaviour.resume()

func _finish_speech() -> void:
	speech_finished.emit()

## Await these two.
func pick_up_phone() -> void:
	if skeleton == null or on_phone:
		return
	on_phone = true
	_call += 1
	var me := _call
	behaviour.interrupt()
	while posture == Posture.CHANGING or (posture == Posture.WALKING and not _errand):
		await _stepped
	if me != _call:
		return
	var phone := _phone_in_reach()
	mixer.upper_off(0.3)
	rig.tap_goal = 0.0
	rig.right_hand_goal = 0.0
	if posture == Posture.SEATED:
		desk_pose(&"sit_breathe", 0.5)
		rig.typing_goal = 1.0
	elif posture == Posture.STANDING:
		mixer.play(&"idle_a", 0.4)
	if phone:
		rig.reach_goal = 1.0
		await pause(0.66)
		if me != _call:
			return
		_take_handset(phone.lift())
	else:
		await pause(0.15)
		_take_handset(null)
	rig.reach_goal = 0.0
	rig.ear_goal = 1.0
	rig.lean_goal = 0.05
	mixer.phone(true)
	await pause(0.6)
	if me == _call:
		_phone_pose()

func hang_up_phone() -> void:
	if skeleton == null or not on_phone:
		return
	_call += 1
	var me := _call
	var phone := _phone_in_reach() if not _handset_mine else null
	mixer.phone(false, false, 0.6)
	rig.ear_goal = 0.0
	if phone:
		rig.reach_goal = 1.0
		await pause(0.6)
	else:
		await pause(0.45)
	if me != _call:
		return
	_drop_handset()
	rig.reach_goal = 0.0
	rig.lean_goal = 0.0
	await pause(0.35)
	if me != _call:
		return
	on_phone = false
	rig.right_hand_goal = 1.0
	behaviour.resume()

## mood: "neutral" | "accept" | "deny" | "excited"
func listen(on: bool, mood := "neutral") -> void:
	if skeleton == null:
		return
	if on:
		behaviour.interrupt()
	if on != listening:
		listening = on
		if not on:
			mixer.upper_off(0.5)
			if posture == Posture.STANDING and not on_phone and not face.talking():
				mixer.play(&"idle_a", 0.6)
			behaviour.resume()
	if on or mood != "neutral":
		_listen_pose(mood)
	if on:
		_face_partner()

func look_at_node(node: Node3D) -> void:
	_look_node = node
	if listening or (face and face.talking()):
		_face_partner()

## Turns on the spot. Someone who sits turns the head and the shoulders only.
func turn_to(point: Vector3) -> void:
	if skeleton == null:
		return
	if posture != Posture.STANDING:
		return
	_move += 1
	_turn_in_place(_heading(point - global_position), _move)

func walk_to(target: Transform3D) -> void:
	if skeleton == null:
		global_transform = target
		arrived.emit.call_deferred()
		return
	_errand = true
	behaviour.interrupt()
	if await go(target):
		await _stepped
		arrived.emit()

func return_to_station() -> void:
	if skeleton == null:
		return
	_errand = false
	behaviour.resume()

## Calls someone back to the desk, whatever they were up to. Await it; false when something else came first.
func take_seat() -> bool:
	if skeleton == null:
		return false
	behaviour.interrupt()
	var seated := await sit()
	behaviour.resume()
	return seated

## In a talk one turns to the other. From a chair the head does it, up to the point where one has to get up.
func _face_partner() -> void:
	if on_phone or _errand or not is_instance_valid(_look_node) or posture == Posture.WALKING:
		return
	var off := func() -> float: return absf(wrapf(_heading(_look_node.global_position - global_position) - global_rotation.y, -PI, PI))
	if off.call() < (TURN_SEATED if posture == Posture.SEATED else TURN_STANDING):
		return
	_move += 1
	var me := _move
	if not await _get_up(me) or not is_instance_valid(_look_node):
		return
	if await _turn_in_place(_heading(_look_node.global_position - global_position), me):
		if face.talking(): _talk_pose("face")
		elif listening: _listen_pose("neutral")

## id: wave nod shake shrug cheer clap laugh point angry think yawn stretch dance
func gesture(id: String) -> void:
	if skeleton == null:
		return
	match id:
		"nod", "shake":
			behaviour.rouse(1.5)
			rig.nod(id == "nod")
		_:
			var clips: Array = {"wave": [&"wave_a", &"wave_b"], "shrug": [&"shrug"], "cheer": [&"cheer_b"], "clap": [&"clap"], "laugh": [&"laugh"],
				"point": [&"present"], "angry": [&"shake_arms"], "think": [&"think"], "yawn": [&"yawn"], "stretch": [&"stretch"], "dance": [&"dance"]}.get(id, [])
			if not clips.is_empty():
				play_once(clips.pick_random())

## Lays the head down, at once for somebody whom nobody saw awake. When to sleep is up to CharacterBehaviour.
func fall_asleep(at_once := false) -> void:
	if skeleton == null or posture != Posture.SEATED or asleep:
		return
	asleep = true
	sleep.lie_down(self, at_once)
	People.note_sleep(window_id, true)
	tag.refresh()
	fell_asleep.emit()

## With a start. What comes next is up to whoever calls.
func wake_up() -> void:
	if skeleton == null:
		return
	sleep.rise()
	if not asleep:
		return
	asleep = false
	People.note_sleep(window_id, false)
	tag.refresh()
	woke_up.emit()

## Something to wear: it moves with the head from now on.
func on_head(thing: Node3D) -> void:
	_crown.add_child(thing)

func head_position() -> Vector3:
	return _crown.global_position + Vector3(0, 0.05, 0) if skeleton else global_position + Vector3(0, 1.62, 0)

## Where a handset sits on the head and in the hand; also for tests.
func hand_socket() -> Node3D:
	return _hand

## True while someone else leads: a call, a talk, an errand.
func is_busy() -> bool:
	return on_phone or listening or _errand or (face != null and face.talking())

# ---------------------------------------------------------------- poses

## A one-shot over whatever the body does. Standing people use all of it, others the upper half.
func play_once(clip: StringName, rate := 1.0) -> float:
	var fade := 0.35
	var seconds := mixer.length(clip) / (rate * mixer.pace)
	behaviour.rouse(seconds)
	if posture == Posture.STANDING and not on_phone:
		mixer.play(clip, fade, rate)
	else:
		rig.left_hand_goal = 0.0
		rig.right_hand_goal = 0.0
		mixer.upper(clip, fade, rate)
	_end_gesture(clip, seconds - fade)
	return seconds

func _end_gesture(clip: StringName, seconds: float) -> void:
	await pause(seconds)
	if mixer.upper_clip == clip:
		mixer.upper_off()
		rig.left_hand_goal = 1.0
		rig.right_hand_goal = 0.0 if on_phone else 1.0
	elif mixer.base_clip == clip and posture == Posture.STANDING:
		mixer.play(&"idle_a", 0.5)

## Base pose for someone at the desk. The hands stay where the rig puts them.
func desk_pose(clip: StringName, fade := 0.6) -> void:
	if mixer.base_clip != clip:
		mixer.play(clip, fade, randf_range(0.9, 1.1), randf_range(0.0, mixer.length(clip) * 0.6))

func _talking_mood() -> String:
	return {"errored": "angry", "limit_reached": "weary", "needs_input": "alert", "done": "happy"}.get(state, "friendly")

func _talk_pose(style: String) -> void:
	if style == "phone" or on_phone:
		_phone_pose()
		return
	var clips: Array = {"errored": [&"talk_nervous", &"talk_angry"], "done": [&"talk_excited", &"talk_relaxed"]}.get(state, [&"talk_a", &"talk_b", &"talk_c", &"talk_relaxed"])
	var clip: StringName = clips.pick_random()
	if posture == Posture.SEATED:
		desk_pose(&"sit_breathe")
		rig.typing_goal = 1.0
		rig.tap_goal = 0.0
		rig.left_hand_goal = 1.0
		rig.right_hand_goal = 0.0
		mixer.upper(clip, 0.5, 1.0, randf_range(0.0, 6.0), 0.8)
	elif posture == Posture.STANDING:
		mixer.play(clip, 0.5, 1.0, randf_range(0.0, 6.0))

func _phone_pose() -> void:
	if posture == Posture.SEATED:
		desk_pose(&"sit_b" if face.talking() else &"sit_breathe")
	elif posture == Posture.STANDING:
		mixer.play(&"phone_talk_a" if face.talking() else &"phone_listen", 0.7, 1.0, randf_range(2.0, 14.0))

func _listen_pose(mood: String) -> void:
	face.mood = {"accept": "friendly", "excited": "happy", "deny": "doubt"}.get(mood, "calm")
	var full := posture == Posture.STANDING and not on_phone and not face.talking()
	match mood:
		"accept":
			if full: play_once([&"listen_yes_a", &"listen_yes_b"].pick_random())
			else: rig.nod(true)
		"deny":
			if full: play_once(&"listen_no")
			else: rig.nod(false)
		"excited":
			if full: play_once(&"laugh")
			else: rig.nod(true)
		_:
			if full:
				mixer.play([&"listen_a", &"listen_b", &"listen_relaxed"].pick_random(), 0.6, 1.0, randf_range(0.0, 6.0))
			elif posture == Posture.SEATED:
				desk_pose(&"sit_breathe")
				rig.typing_goal = 1.0
				rig.tap_goal = 0.0

# ---------------------------------------------------------------- props

## Takes "mug" or "papers" in the right hand, or puts "headphones" on.
func hold(id: String) -> void:
	if _held.has(id):
		return
	var prop := HandProps.make(id)
	match id:
		"headphones":
			prop.transform = Cast.between_ears(gender)
			_crown.add_child(prop)
			wear.bare_head(true)
		"mug" when chair and posture == Posture.WALKING:
			prop.position = Wheelchair.CUP
			chair.add_child(prop)
		_:
			prop.transform = rig.in_palm("R", MUG if id == "mug" else PAPERS)
			_hand.add_child(prop)
			if id == "mug":
				rig.sip(rig.in_palm("R", MUG) * MUG_RIM, Cast.lips(gender).origin)
	_held[id] = prop

func holds(id: String) -> bool:
	return _held.has(id)

func let_go(id := "") -> void:
	for key: String in _held.keys():
		if id == "" or key == id:
			(_held[key] as Node3D).queue_free()
			_held.erase(key)
			if key == "mug":
				rig.sips = false
			elif key == "headphones":
				wear.bare_head(false)

func _phone_in_reach() -> DeskPhone:
	if station == null or station.phone == null or not station.phone.is_inside_tree():
		return null
	if posture == Posture.WALKING:
		return null
	var chest := global_position + Vector3(0, 1.0 if posture == Posture.SEATED else 1.2, 0)
	return station.phone if chest.distance_to(station.phone.global_position) < ARM_REACH else null

## The handset jumps from the cradle to the hand in a few frames, wherever the fingers have got to.
func _take_handset(real: Node3D) -> void:
	_drop_handset()
	_handset_mine = real == null
	_handset_of = null if _handset_mine else station.phone
	_handset = HandProps.make("handset") if real == null else real
	var from := _handset.global_transform if _handset.is_inside_tree() else Transform3D.IDENTITY
	if real and not _handset.is_inside_tree():
		from = station.phone.global_transform * CRADLE
	if _handset.get_parent():
		_handset.get_parent().remove_child(_handset)
	_hand.add_child(_handset)
	_handset_fly = 1.0 if _handset_mine else 0.0
	_handset_from = _hand.global_transform.affine_inverse() * from
	_place_handset(0.0)

func _place_handset(delta: float) -> void:
	_handset_fly = minf(_handset_fly + delta / 0.22, 1.0)
	_handset.transform = _handset_from.interpolate_with(rig.handset_grip, smoothstep(0.0, 1.0, _handset_fly))

func _drop_handset() -> void:
	if _handset == null:
		return
	if not _handset_mine and is_instance_valid(_handset_of):
		_handset_of.hang_up()        # it takes the handset out of the hand itself
	elif is_instance_valid(_handset):
		_handset.queue_free()
	_handset = null
	_handset_of = null

func _exit_tree() -> void:
	People.note_sleep(window_id, false)
	_move += 1
	_call += 1
	_root = {}
	if _handset and not _handset_mine:
		_drop_handset()
	if chair:
		chair.replace_desk_chair(null, false)

# ---------------------------------------------------------------- moving about

## Gets up if need be, walks there and takes its heading. False when something else came first.
func go(target: Transform3D, with_mug := false) -> bool:
	_move += 1
	var me := _move
	if not await _get_up(me):
		return false
	if with_mug and not chair:
		hold("mug")
		mixer.upper(&"hold_cup", 0.3, 1.0, 3.0)
	var there := await _walk(_room_for_chair(target) if chair else target, me, with_mug)
	if there and with_mug:
		mixer.upper_off(0.5)
		if chair:
			return await _take_mug(me)
	return there

## Goes to the station and sits down. For the person's own routine; everybody else calls take_seat().
func sit() -> bool:
	if station == null:
		return posture == Posture.SEATED
	_move += 1
	var me := _move
	while posture == Posture.CHANGING:
		await _stepped
		if me != _move:
			return false
	if posture == Posture.SEATED:
		return true
	var seat := station.seat.global_transform.orthonormalized()
	if chair:
		return await _roll_in(seat, me)
	var side := &"sit_down_left" if (seat.affine_inverse() * station.stand.global_position).x > 0.0 else &"sit_down_right"
	var curve: PackedVector3Array = mixer.clip(side).get_meta("root")
	if not await _walk(seat * _root_at(curve, curve.size() - 1.0).affine_inverse(), me):
		return false
	posture = Posture.CHANGING
	let_go()
	mixer.upper_off(0.3)
	_roll_chair(true, 0.5)
	_play_root(side, 1.3, seat)
	while not _root.is_empty():
		await _stepped
	_be_seated_now(0.45)
	return me == _move

func _get_up(me: int) -> bool:
	while posture == Posture.CHANGING:
		await _stepped
		if me != _move:
			return false
	if posture != Posture.SEATED:
		return true
	while not sleep.is_up():
		await _stepped
		if me != _move:
			return false
	posture = Posture.CHANGING
	rig.typing_goal = 0.0
	rig.lean_goal = 0.0
	rig.slump_goal = 0.0
	mixer.upper_off(0.3)
	if chair:
		if not await _slide(global_transform.orthonormalized().translated_local(Vector3(0, 0, ROOM)), 0.62):
			return false
		posture = Posture.STANDING
		mixer.play(&"idle_a", 0.4)
		return me == _move
	var right := station == null or (global_transform.affine_inverse() * station.stand.global_position).x > 0.0
	_play_root(&"stand_up_right" if right else &"stand_up_left", 1.35)
	while not _root.is_empty():
		await _stepped
	_roll_chair(false, 0.7)
	posture = Posture.STANDING
	_resize(1.74)
	mixer.play(&"idle_a", 0.4)
	return me == _move

## Stations that can move their chair make room for someone who comes or goes.
func _roll_chair(under: bool, seconds: float) -> void:
	if chair:
		chair.replace_desk_chair(station, true)
	elif station and station.has_method(&"set_occupied"):
		station.call(&"set_occupied", under, seconds)

func _be_seated_now(fade := 0.0) -> void:
	posture = Posture.SEATED
	if station and station.get(&"hands") is Node3D:
		var home := station.seat.transform.affine_inverse() * (station.get(&"hands") as Node3D).position
		rig.keys = Vector3(-home.x, home.y - _seat_sink(), -home.z) / size
	_resize(1.32)
	mixer.play(&"sit_breathe", fade, randf_range(0.9, 1.1), randf_range(0.0, 5.0))

## A small person sits as high as a tall one; the feet share the difference.
func _seat_sink() -> float:
	return 0.0 if chair else SEATED_SINK + (1.0 - size) * 0.35

func _resize(height: float) -> void:
	if chair:
		height = minf(height, 1.34)
	(_shape.shape as CapsuleShape3D).height = height
	_shape.position.y = height * 0.5

## Plays a clip whose own motion carries the node. With `end` the node lands exactly there.
func _play_root(clip: StringName, rate: float, end: Variant = null) -> void:
	rate *= age.stride
	mixer.play(clip, 0.3, rate / mixer.pace)
	_root = {"id": _move, "curve": mixer.clip(clip).get_meta("root"), "time": 0.0, "rate": rate, "from": global_transform.orthonormalized(), "end": end, "turn": 0.0}

static func _root_at(curve: PackedVector3Array, frame: float) -> Transform3D:
	var i := clampi(int(frame), 0, curve.size() - 1)
	var j := mini(i + 1, curve.size() - 1)
	var v := curve[i].lerp(curve[j], clampf(frame - i, 0.0, 1.0))
	return Transform3D(Basis(Vector3.UP, v.z), Vector3(-v.x, 0, -v.y))

func _follow_root(delta: float) -> void:
	_root["time"] += delta * _root["rate"]
	var curve: PackedVector3Array = _root["curve"]
	var last := curve.size() - 1.0
	var frame := minf(float(_root["time"]) * 30.0, last)
	var t: Transform3D = _root["from"] * _root_at(curve, frame)
	if _root["turn"] != 0.0:
		# A turn of any angle: the clip gives the rhythm.
		var share := _root_at(curve, frame).basis.get_euler().y / maxf(absf(_root_at(curve, last).basis.get_euler().y), 0.01)
		t = _root["from"] * Transform3D(Basis(Vector3.UP, absf(share) * float(_root["turn"])), Vector3.ZERO)
	if _root["end"] != null:
		var landed: Transform3D = _root["from"] * _root_at(curve, last)
		var miss: Transform3D = landed.affine_inverse() * (_root["end"] as Transform3D)
		t = t.interpolate_with(t * miss, smoothstep(0.4, 1.0, frame / last))
	global_transform = t
	if frame >= last - 0.30 * 30.0 * float(_root["rate"]) and _root["end"] == null or frame >= last:
		_root = {}

func _turn_in_place(yaw: float, me: int) -> bool:
	var by := wrapf(yaw - global_rotation.y, -PI, PI)
	if chair:
		return await _spin(yaw, me)
	if absf(by) > 0.7:
		_play_root(&"turn_left" if by > 0.0 else &"turn_right", 1.7)
		_root["turn"] = by
		while _root.get("id", -1) == me:
			await _stepped
			if me != _move:
				if _root.get("id", -1) == me:
					_root = {}
				return false
		if not is_busy() or _errand:
			mixer.play(&"idle_a", 0.35)
		by = wrapf(yaw - global_rotation.y, -PI, PI)
	while absf(by) > 0.01:
		global_rotation.y += by * (1.0 - exp(-6.0 * get_process_delta_time()))
		await _stepped
		if me != _move:
			return false
		by = wrapf(yaw - global_rotation.y, -PI, PI)
	return true

func _path_to(point: Vector3) -> PackedVector3Array:
	var map := get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) > 0 and not NavigationServer3D.map_get_regions(map).is_empty():
		if _agent_nav == null:
			_agent_nav = NavigationAgent3D.new()
			_agent_nav.radius = 0.32
			_agent_nav.height = 1.7
			_agent_nav.path_desired_distance = 0.3
			_agent_nav.target_desired_distance = 0.2
			add_child(_agent_nav)
		var start := NavigationServer3D.map_get_closest_point(map, global_position)
		if start.distance_to(global_position) < 1.5:
			var path := NavigationServer3D.map_get_path(map, global_position, point, true, _agent_nav.navigation_layers)
			if path.size() >= 2 and path[path.size() - 1].distance_to(point) < 1.5:
				path[0] = global_position
				path.append(point)
				return path
	return PackedVector3Array([global_position, point])

func _walk(target: Transform3D, me: int, with_mug := false) -> bool:
	posture = Posture.STANDING
	var goal := target.origin
	if Vector2(goal.x - global_position.x, goal.z - global_position.z).length() > 0.12:
		var path := _path_to(goal)
		var first := path[1] - path[0]
		for i in range(1, path.size()):
			first = path[i] - path[0]
			if Vector2(first.x, first.z).length() > 0.4:
				break
		if absf(wrapf(_heading(first) - global_rotation.y, -PI, PI)) > 1.0:
			if not await _turn_in_place(_heading(first), me):
				return false
		posture = Posture.WALKING
		if chair and with_mug:
			hold("mug")
		if not await _follow(path, me):
			return false
		posture = Posture.STANDING
		mixer.play(&"hold_cup" if _held.has("mug") else &"idle_a", 0.4)
	return await _turn_in_place(target.basis.get_euler().y, me)

## Follows a point that runs half a metre ahead on the path, which rounds the corners.
func _follow(path: PackedVector3Array, me: int) -> bool:
	var curve := Curve3D.new()
	curve.bake_interval = 0.1
	for p in path:
		if curve.point_count == 0 or curve.get_point_position(curve.point_count - 1).distance_to(p) > 0.05:
			curve.add_point(p)
	var total := curve.get_baked_length()
	var own: float = mixer.clip(&"walk").get_meta("speed")
	var top: float = (ROLL if chair else WALK[gender]) * randf_range(0.94, 1.08)
	var speed := 0.0
	var gone := 0.0
	mixer.play(&"walk", 0.3, 0.7)
	if chair == null:
		top *= age.stride
	while gone < total - 0.02:
		await _stepped
		if me != _move:
			return false
		var dt := get_process_delta_time()
		var left := total - gone
		speed = move_toward(speed, clampf(left * 2.2, 0.35, top), dt * 3.2)
		gone = minf(gone + speed * dt, total)
		var ahead := curve.sample_baked(minf(gone + 0.45, total))
		var here := curve.sample_baked(gone)
		var next := here.lerp(global_position + (ahead - global_position).limit_length(speed * dt), 0.7 if left > 0.6 else 0.0)
		next.y = here.y
		global_position = next
		if left > 0.35:
			var yaw := _heading(ahead - global_position)
			global_rotation.y = lerp_angle(global_rotation.y, yaw, 1.0 - exp(-7.0 * dt))
		mixer.set_rate(maxf(speed / own / size, 0.55))
	global_position = path[path.size() - 1]
	return true

# --- in a wheelchair ---

## Turns on the spot, one wheel against the other.
func _spin(yaw: float, me: int) -> bool:
	var speed := 0.0
	var by := wrapf(yaw - global_rotation.y, -PI, PI)
	while absf(by) > 0.008:
		await _stepped
		if me != _move:
			return false
		var dt := get_process_delta_time()
		by = wrapf(yaw - global_rotation.y, -PI, PI)
		speed = move_toward(speed, clampf(absf(by) * 3.0, 0.12, 1.9), dt * 5.0)
		global_rotation.y += clampf(by, -speed * dt, speed * dt)
	return true

## Out of the holder on the chair, which has it on the way.
func _take_mug(me: int) -> bool:
	var call := _call
	_cup = true
	rig.reach_goal = 1.0
	await pause(0.45)
	_cup = false
	if call == _call:
		rig.reach_goal = 0.0
	if me != _move or call != _call or not holds("mug"):
		return false
	let_go("mug")
	hold("mug")
	return true

## A short way straight to `end`, forward or back. Only a new desk breaks it off: nobody stops halfway under one.
func _slide(end: Transform3D, speed: float) -> bool:
	_glide += 1
	var me := _glide
	var from := global_transform.orthonormalized()
	var seconds := maxf(from.origin.distance_to(end.origin) / speed * 1.5, 0.2)
	var t := 0.0
	while t < 1.0:
		await _stepped
		if me != _glide:
			return false
		t = minf(t + get_process_delta_time() / seconds, 1.0)
		global_transform = from.interpolate_with(end, smoothstep(0.0, 1.0, t))
	return true

func _roll_in(seat: Transform3D, me: int) -> bool:
	_roll_chair(true, 0.0)
	if not await _walk(seat.translated_local(Vector3(0, 0, ROOM)), me):
		return false
	posture = Posture.CHANGING
	let_go()
	mixer.upper_off(0.3)
	if not await _slide(seat, 0.62):
		return false
	_be_seated_now(0.45)
	return me == _move

## Next to the desk there is no room for a chair and its owner side by side: they stay in line with the seat.
func _room_for_chair(target: Transform3D) -> Transform3D:
	if station == null or Vector2(target.origin.x - station.stand.global_position.x, target.origin.z - station.stand.global_position.z).length() > 0.1:
		return target
	var seat := station.seat.global_transform.orthonormalized()
	var there := seat.translated_local(Vector3(0, 0, ROOM))
	var to_desk := absf(angle_difference(target.basis.get_euler().y, seat.basis.get_euler().y)) < 0.8
	return Transform3D(seat.basis if to_desk else target.basis.orthonormalized(), there.origin)

static func _heading(d: Vector3) -> float:
	return atan2(-d.x, -d.z)

func halt() -> void:
	_move += 1
	if posture == Posture.WALKING:
		posture = Posture.STANDING
		mixer.play(&"idle_a", 0.35)

# ---------------------------------------------------------------- every frame

func _process(delta: float) -> void:
	if skeleton == null:
		return
	_stepped.emit()
	if not _root.is_empty():
		_follow_root(delta)
	var cam := get_viewport().get_camera_3d()
	var far := cam.global_position.distance_to(global_position) if cam else 0.0
	var seen := always_animate or (is_visible_in_tree() and _seen.is_on_screen())
	_due += delta
	var every := 0.0
	if not always_animate:
		if not seen: every = 0.4
		elif far > 30.0: every = 0.125
		elif far > 16.0: every = 0.066
		elif far > NEAR: every = 0.033
	if _due + 0.001 < every:
		return
	var step := _due
	_due = 0.0
	if chair:
		chair.advance()
		(rig as WheelchairRig).rolling = 1.0 if _rolls(step) else 0.0
		(rig as WheelchairRig).at_ease = String(mixer.base_clip).begins_with("idle")
	_look(step, cam, far)
	_check -= step
	if _check <= 0.0:
		_check = 0.8
		wear.apply(window_id, agent)      # someone may have joined the team
		if posture == Posture.STANDING and _root.is_empty() and (listening or face.talking()):
			_face_partner()
	mixer.advance(step)
	sleep.step(step)
	age.advance(step, seen)
	mixer.pace = age.pace
	rig.stoop = age.stoop
	if not seen:
		return
	face.sleep = sleep.lids()
	face.jaw = sleep.mouth
	rig.detail = far < NEAR or always_animate
	var low := _seat_sink() if posture == Posture.SEATED else 0.0
	_sink = move_toward(_sink, low, step * 0.1)
	_figure.position.y = _sink
	if _cup:
		rig.reach_point = skeleton.to_local(chair.to_global(Wheelchair.CUP + Vector3(0, 0.03, 0)))
	elif rig.reach_goal > 0.0 and station and station.phone:
		rig.reach_point = skeleton.to_local(station.phone.global_transform * CRADLE.origin)
	skeleton.advance(step)
	if far < CharacterWear.REACH or always_animate:
		wear.advance(step)
	if far < 18.0 or face.talking() or always_animate:
		face.advance(step, rig.eye_pitch, far < 10.0 or always_animate)
	if _handset:
		_place_handset(step)
	tag.fade(cam, far)
	var shadow := far < (13.0 if _shadow else 11.0)
	if shadow != _shadow:
		_shadow = shadow
		for mi: MeshInstance3D in skeleton.find_children("*", "MeshInstance3D", false, false):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Hands on the rims: on the way, and in every turn on the spot.
func _rolls(delta: float) -> bool:
	var way: float = absf(chair.turned[1] - _wheel_way.x) + absf(chair.turned[-1] - _wheel_way.y)
	_wheel_way = Vector2(chair.turned[1], chair.turned[-1])
	_wheel_rest = 0.0 if way > 0.0004 else _wheel_rest + delta
	return _wheel_rest < 0.18

## In order: the phone one reaches for, who a caller named, the person who just came close, what the behaviour wants.
func _look(delta: float, cam: Camera3D, far: float) -> void:
	_glance_rest -= delta
	if _glance > 0.0:
		_glance -= delta
	elif _glance_rest <= 0.0 and cam and far < 3.4 and behaviour.glances and not is_busy():
		_glance = randf_range(1.2, 2.6)
		_glance_rest = randf_range(8.0, 20.0)
	var at: Variant = null
	if _cup:
		at = chair.to_global(Wheelchair.CUP)
	elif rig.reach_goal > 0.0 and station and station.phone:
		at = station.phone.global_position
	elif is_instance_valid(_look_node) and _look_node.is_inside_tree():
		at = (_look_node as Character).head_position() if _look_node is Character else _look_node.global_position
	elif _glance > 0.0 and cam:
		at = cam.global_position
	else:
		at = behaviour.look_target(cam)
	rig.look_goal = 1.0 if at != null else 0.0
	if at != null:
		rig.look_point = skeleton.to_local(at)

## Game time, so that a film render and a pause behave.
func pause(t: float) -> void:
	if t > 0.0 and is_inside_tree():
		await get_tree().create_timer(t, false).timeout
