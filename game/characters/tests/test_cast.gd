extends Node
## Who there is, what they wear, and how someone gets about in a wheelchair.

const TONE_APART := 0.25         ## how much darker than the lightest of four neighbours the darkest is, at least

func _run(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += get_process_delta_time()

func _person(id: String, agent: Dictionary, at := Vector3.ZERO, seated := false) -> Character:
	Character.always_animate = true
	var c := CharacterFactory.create({"id": id, "agent": {"name": id, "state": "idle", "avatar": "business_female_01", "harness": "claude-code"}.merged(agent, true)})
	add_child(c)
	c.global_position = at
	if seated:
		var ws := Workstation.new()
		add_child(ws)
		ws.global_position = at
		ws.setup({"id": id}, Color.ORANGE)
		c.assign(ws)
	return c

func _done(c: Character) -> void:
	if c.station:
		c.station.queue_free()
	c.queue_free()
	await get_tree().process_frame

## A bone as the modifiers leave it, in the world. The first time it takes a moment to follow.
func _bone(c: Character, bone: String) -> Node3D:
	var id := "Probe " + bone
	if not c.skeleton.has_node(id):
		var b := BoneAttachment3D.new()
		b.name = id
		b.bone_name = "Bip01 " + bone
		c.skeleton.add_child(b)
	return c.skeleton.get_node(id)

## A window whose person uses a wheelchair.
func _roller(n := 0) -> String:
	var i := 0
	while true:
		if Cast.uses_wheelchair("r%d" % i):
			if n == 0:
				break
			n -= 1
		i += 1
	return "r%d" % i

# ---------------------------------------------------------------- the deck

func test_roster_is_complete() -> String:
	var seen := {}
	for e: Dictionary in Cast.roster():
		if not ResourceLoader.exists(Cast.scene_path(e["id"])):
			return "no avatar " + e["id"]
		if seen.has(e["id"]):
			return "twice: " + e["id"]
		seen[e["id"]] = true
		if not e["gender"] in ["m", "f"] or str(e.get("role", "")) == "" or float(e["height"]) < 1.5 or float(e["height"]) > 1.95:
			return "odd card " + str(e)
		if e.has("harness"):
			return "the harness still chooses the person: " + e["id"]
	return "" if seen.size() >= 30 else "only %d people" % seen.size()

func test_the_deck_is_mixed() -> String:
	var deck := Cast.roster()
	var women := deck.filter(func(e: Dictionary) -> bool: return e["gender"] == "f").size()
	if women * 2 < deck.size():
		return "%d women of %d" % [women, deck.size()]
	for i in deck.size():
		var hand: Array = []
		for j in 4:
			hand.append(deck[(i + j) % deck.size()])
		var f := hand.filter(func(e: Dictionary) -> bool: return e["gender"] == "f").size()
		if f < 2 or f > 3:
			return "%d women among the four from %s" % [f, hand[0]["id"]]
		if hand[0]["gender"] == "m" and hand[1]["gender"] == "m":
			return "two men in a row from " + hand[0]["id"]
		var dress := {}
		for e: Dictionary in hand:
			dress[e["role"]] = true
		if dress.size() < 4:
			return "the same clothes among the four from " + hand[0]["id"]
		var tones := hand.map(func(e: Dictionary) -> float: return _tone(e["id"]))
		if tones.min() > tones.max() * (1.0 - TONE_APART):
			return "one complexion among the four from %s: %s" % [hand[0]["id"], tones]
	return ""

func test_complexions_cover_a_wide_range() -> String:
	var tones := Cast.roster().map(func(e: Dictionary) -> float: return _tone(e["id"]))
	tones.sort()
	var dark := tones.filter(func(t: float) -> bool: return t < 0.42).size()
	var light := tones.filter(func(t: float) -> bool: return t > 0.62).size()
	return "" if dark >= tones.size() / 5 and light <= tones.size() * 2 / 3 else "%d dark and %d light of %d: %s" % [dark, light, tones.size(), tones]

var _tones := {}

## How light the skin of a face is, 0..1.
func _tone(id: String) -> float:
	if not _tones.has(id):
		var base := Cast.DIR + "avatars/%s/head_" % id
		var col := (load(base + "col.webp") as Texture2D).get_image()
		var srm := (load(base + "srm.webp") as Texture2D).get_image()
		for im: Image in [col, srm]:
			if im.is_compressed():
				im.decompress()
			im.resize(64, 64, Image.INTERPOLATE_BILINEAR)
		var sum := 0.0
		var share := 0.0
		for y in 64:
			for x in 64:
				var w := srm.get_pixel(x, y).b
				if w > 0.7:
					sum += col.get_pixel(x, y).get_luminance() * w
					share += w
		_tones[id] = sum / maxf(share, 0.001)
	return _tones[id]

func test_avatar_choice_is_stable_and_open_to_all() -> String:
	var w := {"id": "w1", "agent": {"harness": "something-new"}}
	if Cast.avatar_for(w) != Cast.avatar_for(w):
		return "changes"
	var met := {}
	for i in 1500:
		met[Cast.avatar_for({"id": "w%d" % i, "agent": {"harness": "codex"}})] = true
	return "" if met.size() == Cast.roster().size() else "with one harness only %d of %d turn up" % [met.size(), Cast.roster().size()]

# ---------------------------------------------------------------- badge and headgear

func test_everybody_has_what_the_tailor_measured() -> String:
	for e: Dictionary in Cast.roster():
		var sk := Cast.instantiate(e["id"])
		var fit: Dictionary = sk.get_meta("wear", {})
		var bad := ""
		if not fit.has_all(["strap", "band", "clip", "clip_skin", "clip_tilt", "below", "head", "ears", "eyes"]):
			bad = "not measured"
		elif (fit["clip"] as Vector3).z < 0.05 or (fit["clip"] as Vector3).z > 0.25:
			bad = "the badge hangs at %s" % fit["clip"]
		elif float(fit["clip_tilt"]) > 0.3:
			bad = "the badge sticks out"
		sk.free()
		if bad != "":
			return "%s: %s" % [e["id"], bad]
	return ""

func test_badge_shows_harness_and_name() -> String:
	var c := _person("b1", {"harness": "gemini-cli", "name": "reviewer"}, Vector3(0, 0, 90))
	await _run(0.3)
	var texts := c.wear.badge.find_children("*", "Label3D", true, false).map(func(l: Label3D) -> String: return l.text)
	var out := ""
	if not "GEMINI" in texts or not "reviewer" in texts:
		out = "it says %s" % [texts]
	elif c.wear.headgear == null or c.wear.headgear.get_child_count() == 0:
		out = "no headgear"
	c.apply({"name": "reviewer", "state": "working", "harness": "codex"})
	texts = c.wear.badge.find_children("*", "Label3D", true, false).map(func(l: Label3D) -> String: return l.text)
	if out == "" and not "CODEX" in texts:
		out = "still says %s" % [texts]
	c.hold("headphones")
	if out == "" and c.wear.headgear.visible:
		out = "headphones over the headgear"
	c.let_go()
	if out == "" and not c.wear.headgear.visible:
		out = "the headgear is lost"
	await _done(c)
	return out

func test_a_hat_or_scarf_stays_on() -> String:
	for id: String in ["female_adult_06", "construction_male_03"]:
		var c := _person("b2", {"avatar": id})
		await _run(0.1)
		var bad: String = "" if c.wear.headgear == null and c.skeleton.has_node("Armband") else id + " wears something over it"
		await _done(c)
		if bad != "":
			return bad
	return ""

func test_badge_hangs_before_the_chest() -> String:
	var c := _person("b3", {}, Vector3(4, 0, 90), true)
	var worst := 0.0
	c.apply({"name": "b3", "state": "working", "harness": "codex"})
	for i in 30:
		await _run(0.1)
		var seen: Vector3 = c.skeleton.global_transform.affine_inverse() * c.wear.badge.global_position
		var chest := c.skeleton.get_bone_global_pose(c.skeleton.find_bone("Bip01 Spine2")).origin
		worst = maxf(worst, seen.distance_to(chest))
		if seen.z < chest.z + 0.03:
			await _done(c)
			return "it is inside: %s, chest %s" % [seen, chest]
	c.behaviour.interrupt()
	for i in 6:
		c.global_rotation.y += 2.6
		await _run(0.15)
	await _run(1.0)
	var upright := c.wear.badge.global_basis.y.normalized().y
	await _done(c)
	if upright < 0.75:
		return "after a few quick turns it does not hang any more: %.2f" % upright
	return "" if worst < 0.35 else "it is %.2f m away" % worst

func test_family_shares_a_team_colour() -> String:
	var agents := {"p": {"name": "lead", "harness": "codex"}, "k": {"name": "helper", "harness": "goose", "parent": "p"}, "g": {"name": "third", "harness": "amp", "parent": "helper"}, "z": {"name": "other", "harness": "amp"}}
	var was: Dictionary = Store.windows.duplicate()
	for id: String in agents:
		Store.windows[id] = {"id": id, "session": "s", "agent": agents[id]}
	var teams := {}
	for id: String in agents:
		teams[id] = CharacterWear.team_of(id, agents[id])
	var leaving := CharacterWear.team_of("", agents["z"])
	Store.windows = was
	if not leaving.is_empty():
		return "someone who leaves joins a team"
	if teams["p"].is_empty() or teams["p"] != teams["k"] or teams["p"] != teams["g"]:
		return "the family is split: %s" % teams
	return "" if teams["z"].is_empty() else "someone alone has a team"

func test_every_harness_has_its_own_badge() -> String:
	var seen := {}
	for id: String in CharacterWear.STYLE:
		var s := CharacterWear.style_of(id)
		if seen.has(s[0]) or not s[2] in CharacterWear.HEADGEAR:
			return "style of " + id
		seen[s[0]] = true
	var odd := CharacterWear.style_of("my-own-agent")
	return "" if odd[0] == "MY" and odd == CharacterWear.style_of("my-own-agent") and odd[2] in CharacterWear.HEADGEAR else "unknown harness: %s" % [odd]

# ---------------------------------------------------------------- wheelchair

func test_one_in_ten_uses_a_wheelchair() -> String:
	var n := 0
	for i in 5000:
		if Cast.uses_wheelchair("window-%d" % i):
			n += 1
	return "" if n > 400 and n < 600 else "%d of 5000" % n

func test_wheelchair_rolls_and_wheels_turn_by_the_way() -> String:
	var c := _person(_roller(), {}, Vector3(0, 0, 60))
	await _run(0.3)
	if c.chair == null:
		await _done(c)
		return "no chair"
	var hits := [0]
	c.arrived.connect(func() -> void: hits[0] += 1)
	var before := {-1: c.chair.turned[-1], 1: c.chair.turned[1]}
	c.walk_to(Transform3D(Basis.IDENTITY, Vector3(0, 0, 57)))
	await _run(1.6)
	var out := ""
	var rim := INF
	for i in 20:
		await _run(0.05)
		for s: String in ["L", "R"]:
			var at := c.to_local(_bone(c, s + " Finger2").global_position)
			rim = minf(rim, absf(Vector2(at.y - Wheelchair.HUB.y, at.z).length() - Wheelchair.RIM))
	await _run(4.0)
	for side: int in before:
		var way: float = c.chair.turned[side] - before[side]
		if absf(way - 3.0) > 0.02:
			out = "a wheel turned by %.2f m on a way of 3 m" % way
	if hits[0] != 1:
		out = "arrived %d times" % hits[0]
	elif rim > 0.05:
		out = "the hands stay %.2f m off the rims" % rim
	# On the spot the wheels turn against each other.
	before = {-1: c.chair.turned[-1], 1: c.chair.turned[1]}
	c.behaviour.interrupt()
	c.turn_to(c.global_position + Vector3(-1, 0, 0))
	await _run(2.5)
	if out == "" and (c.chair.turned[1] - before[1] < 0.3 or c.chair.turned[-1] - before[-1] > -0.3):
		out = "turns on the spot with the wheels at %s" % c.chair.turned
	if out == "" and absf(wrapf(c.global_rotation.y - PI * 0.5, -PI, PI)) > 0.05:
		out = "heading %.2f" % c.global_rotation.y
	await _done(c)
	return out

## Who leans into the rims has the lap close to the clip: the card has to lie on it and not go into it.
func test_badge_lies_on_the_lap() -> String:
	for avatar: String in ["chef_female_01", "business_female_03", "construction_female_01", "male_adult_09"]:
		var c := _person(_roller(), {"avatar": avatar}, Vector3(0, 0, 40))
		var pose := {}
		c.skeleton.skeleton_updated.connect(func() -> void:
			for bone in c.skeleton.get_bone_count():
				pose[bone] = c.skeleton.get_bone_global_pose(bone))
		await _run(0.3)
		var clothes := _clothes(c)
		c.walk_to(Transform3D(Basis.IDENTITY, Vector3(0, 0, 34)))
		await _run(0.8)
		var lost := 0.0
		for i in 10:
			await _run(0.1)
			lost = maxf(lost, _covered(c, clothes, pose))
		await _done(c)
		if lost > 0.015:
			return "%s: the clothes go through the card up to %.3f m from its lower edge" % [avatar, lost]
	return ""

## The triangles over trunk and thighs, each corner a list of [bone, share, place that the bone sees].
func _clothes(c: Character) -> Array[Array]:
	var out: Array[Array] = []
	for mi: MeshInstance3D in c.skeleton.find_children("*", "MeshInstance3D", false, false):
		if mi.skin == null or mi == c.wear._strap or mi == c.wear._band:
			continue
		for s in mi.mesh.get_surface_count():
			var data := mi.mesh.surface_get_arrays(s)
			var at: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
			var binds: PackedInt32Array = data[Mesh.ARRAY_BONES]
			var shares: PackedFloat32Array = data[Mesh.ARRAY_WEIGHTS]
			var each := binds.size() / at.size()
			var corners := {}
			for v in at.size():
				var parts := []
				var trunk := 0.0
				for k in range(v * each, (v + 1) * each):
					if shares[k] > 0.0:
						var bone := c.wear._bone_of(mi.skin, binds[k])
						var called := c.skeleton.get_bone_name(bone)
						trunk += shares[k] if "Spine" in called or "Pelvis" in called or "Thigh" in called else 0.0
						parts.append([bone, shares[k], mi.skin.get_bind_pose(binds[k]) * at[v]])
				if trunk > 0.5:
					corners[v] = parts
			var index: PackedInt32Array = data[Mesh.ARRAY_INDEX]
			for t in range(0, index.size(), 3):
				if corners.has(index[t]) and corners.has(index[t + 1]) and corners.has(index[t + 2]):
					out.append([corners[index[t]], corners[index[t + 1]], corners[index[t + 2]]])
	return out

## How far from the lower edge of the card clothes come through it.
func _covered(c: Character, clothes: Array[Array], pose: Dictionary) -> float:
	var out := 0.0
	var low := 0.0265 + CharacterWear.CARD.y
	var to_card := c.wear.badge.global_transform.affine_inverse() * c.skeleton.global_transform
	for triangle in clothes:
		var p: Array[Vector3] = []
		for corner: Array in triangle:
			var at := Vector3.ZERO
			for part: Array in corner:
				at += (pose[part[0]] as Transform3D) * (part[2] as Vector3) * float(part[1])
			p.append(to_card * at)
		for i in 3:
			var a := p[i]
			var b := p[(i + 1) % 3]
			if (a.z > 0.001) != (b.z > 0.001):
				var cut := a.lerp(b, (0.001 - a.z) / (b.z - a.z))
				if absf(cut.x) < CharacterWear.CARD.x * 0.5 and cut.y < -0.0265 and cut.y > -low:
					out = maxf(out, minf(cut.y + low, maxf(a.z, b.z)))
	return out

func test_wheelchair_user_never_stands() -> String:
	var c := _person(_roller(1), {"avatar": "medical_male_03"}, Vector3(12, 0, 60), true)
	await _run(0.5)
	var out := ""
	var top := 0.0
	for state: String in ["working", "needs_input", "done", "errored", "limit_reached", "idle"]:
		c.apply({"name": "x", "state": state, "harness": "codex"})
		for i in 30:
			await _run(0.1)
			top = maxf(top, c.head_position().y)
	for g: String in ["wave", "clap", "stretch", "dance", "cheer"]:
		c.gesture(g)
		await _run(0.8)
		top = maxf(top, c.head_position().y)
	if top > 1.55:
		out = "the head was at %.2f m" % top
	var chair := c.station.find_child("Chair", true, false).get_parent() as Node3D
	if out == "" and chair.get_children().any(func(n: Node) -> bool: return n is MeshInstance3D and (n as Node3D).visible):
		out = "the desk chair is in the way"
	await _done(c)
	return out

func test_wheelchair_user_rolls_out_to_you_and_back() -> String:
	var c := _person(_roller(2), {"state": "working"}, Vector3(24, 0, 60), true)
	await _run(0.5)
	c.apply({"name": "x", "state": "needs_input", "harness": "codex"})
	await _run(8.0)
	var out := ""
	var local := c.station.to_local(c.global_position)
	if c.posture != Character.Posture.STANDING or local.z < 1.1:
		out = "posture %d at %s" % [c.posture, local]
	elif absf(wrapf(c.global_rotation.y - c.station.stand.global_rotation.y, -PI, PI)) > 0.1:
		out = "does not face the room: %.2f" % c.global_rotation.y
	if not await c.take_seat() or c.posture != Character.Posture.SEATED or c.global_position.distance_to(c.station.seat.global_position) > 0.03:
		out = "does not come back to the desk" if out == "" else out
	await _done(c)
	return out

func test_the_mug_rides_in_its_holder() -> String:
	var c := _person(_roller(), {}, Vector3(0, 0, 40))
	await _run(0.2)
	c.behaviour.interrupt()
	var there := [false]
	(func() -> void: there[0] = await c.go(Transform3D(Basis.IDENTITY, Vector3(0, 0, 38)), true)).call()
	await _run(1.0)
	var out := "" if c.holds("mug") and (c._held["mug"] as Node3D).get_parent() == c.chair else "the mug is not in its holder"
	await _run(3.5)
	if out == "" and (not there[0] or not c.holds("mug") or (c._held["mug"] as Node3D).get_parent() != c._hand):
		out = "does not take the mug on arrival"
	await _done(c)
	return out

func test_wheelchair_user_types_and_takes_the_phone() -> String:
	var c := _person(_roller(3), {"state": "working"}, Vector3(36, 0, 60), true)
	_bone(c, "L Finger22")
	await _run(2.5)
	var out := ""
	var tip := _bone(c, "L Finger22").global_position
	var keys := c.station.hands.global_position
	if absf(tip.y - keys.y) > 0.05 or absf(tip.z - keys.z) > 0.12:
		out = "fingers at %s, keys at %s" % [tip, keys]
	await c.pick_up_phone()
	await _run(0.8)
	var ear: Vector3 = c._crown.global_transform * Cast.handset_in_head(c.gender) * Vector3(0, 0.08, 0)
	if out == "" and (c._handset == null or ear.distance_to(c._handset.global_transform * Vector3(0, 0.08, 0)) > 0.04):
		out = "the handset is not at the ear"
	await c.hang_up_phone()
	await _run(0.5)
	if out == "" and (c.on_phone or c._handset != null):
		out = "does not hang up"
	await _done(c)
	return out

func test_feet_stay_on_the_footplate() -> String:
	for avatar: String in ["female_adult_12", "business_male_07", "male_adult_16"]:
		var c := _person(_roller(), {"avatar": avatar}, Vector3(48, 0, 60))
		for s: String in ["L Foot", "R Foot"]:
			_bone(c, s)
		await _run(1.0)
		var out := ""
		for s: String in ["L Foot", "R Foot"]:
			var at := c.to_local(_bone(c, s).global_position)
			var sole := at.y - c.skeleton.get_bone_global_rest(c.skeleton.find_bone("Bip01 " + s)).origin.y * c.size
			if absf(sole - Wheelchair.PLATE.y) > 0.02 or absf(at.z - Wheelchair.PLATE.z) > 0.09:
				out = "%s: %s at %s, sole at %.3f" % [avatar, s, at, sole]
		await _done(c)
		if out != "":
			return out
	return ""
