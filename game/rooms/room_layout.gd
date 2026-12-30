class_name RoomLayout
extends RefCounted
## Decides how big a room is and where its stations go. Pure arithmetic: no nodes, so it is easy to test.
##
## Two styles. "nave": desks along both side walls, sitters face the wall, the middle stays open.
## "rows": rows on both sides of an aisle, turned a little to the door so that the screens can be seen.
##
## In both, some desks are open: whoever sits there has the wall behind them and the room before them. They are spread so that
## one sees a face or two from the door, and the screens of the others. Which side begins with one differs from room to room.

const LIMIT := Vector3(13.0, 5.8, 20.0)
const WALL := 0.3        ## thickness of the shell
const PILASTER := 0.15   ## how far pilasters stand out from the wall
const STRIP := 1.0       ## depth of the theme's zone along the side walls
const FOCAL := 5.0       ## depth of the theme's zone at the back
const ENTRY := 1.5       ## the side strips start here
const DESK := 0.97       ## a workstation reaches this far behind its origin
const CHAIR := 1.05      ## and so far before it, with its chair

const MOST := 20          ## desks in the largest room
const NAVE_MOST := 10

const NAVE_PITCH := 2.35
const BEHIND_OPEN := 2.45    ## from an open desk to the next one in the nave
const PASSAGE := 3.1         ## to an open desk in the nave: its chair stands at the wall, and this is the way there
const BAY_GAP := 0.45        ## extra room between two workspaces along a wall
const OPEN_ROOM := 1.6       ## from an open desk to the strip: the chair, and a wheelchair that rolls back
const PAST_SCREEN := 46.0    ## degrees off the middle of a screen, at which one sees all of the face of who sits before it
const TO_DOOR := 12.0        ## degrees that a desk at the wall is turned to the door, which shows a profile

var style := "rows"
var size := LIMIT                     ## outside of the shell
var inner_x := 6.2                    ## half the clear width between the walls
var slots: Array[Dictionary] = []     ## {pos, yaw, side: -1|1, window: "", n: workspace, open: bool, hand: -1|1}, hand: from where a visitor comes, as the sitter has it
var bays: Array[Dictionary] = []      ## {n, side, slots: Array[int]}: a workspace, or the part of it on one side
var left_over: Array = []             ## windows that found no place

var _first := -1                      ## the side that begins with an open desk, and that the first window gets

## windows: the session's list. wanted: "nave", "rows" or "" for either. mirrored: the first open desk is on the right.
static func plan(windows: Array, wanted := "", height := 5.0, mirrored := false) -> RoomLayout:
	var l := RoomLayout.new()
	var n := windows.size()
	l._first = 1 if mirrored else -1
	l.style = "nave" if wanted == "nave" and n <= NAVE_MOST else "rows"
	var sides: Array = l._nave(n) if l.style == "nave" else l._rows(n)
	l.size.y = height + 0.2
	for side: Array in sides:
		l.slots.append_array(side)
	l._seat(windows, sides[0].size())
	return l

func capacity() -> int:
	return slots.size()

func aabb_focal() -> AABB:
	return AABB(Vector3(-inner_x, 0, WALL - size.z), Vector3(inner_x * 2.0, size.y - 0.2, FOCAL))

func aabb_strips() -> Array[AABB]:
	var from := WALL - size.z + FOCAL
	var box := Vector3(STRIP, size.y - 0.2, -ENTRY - from)
	return [AABB(Vector3(-inner_x + PILASTER, 0, from), box), AABB(Vector3(inner_x - PILASTER - STRIP, 0, from), box)]

## The free place that suits a window best: next to its own workspace, else the first one. -1 when the room is full.
func free_slot(workspace: int) -> int:
	var best := -1
	var best_d := INF
	for i in slots.size():
		if slots[i]["window"] != "":
			continue
		var d := 1000.0 + i
		for bay in bays:
			if bay["n"] == workspace:
				for j: int in bay["slots"]:
					d = minf(d, (slots[i]["pos"] as Vector3).distance_to(slots[j]["pos"]))
		if d < best_d:
			best_d = d
			best = i
	return best

func take(slot: int, window: Dictionary) -> void:
	slots[slot]["window"] = window["id"]
	_join(int(window.get("workspace", 1)), slot)

func release(window_id: String) -> int:
	for i in slots.size():
		if slots[i]["window"] == window_id:
			slots[i]["window"] = ""
			for bay in bays:
				(bay["slots"] as Array).erase(i)
			bays = bays.filter(func(b: Dictionary) -> bool: return not (b["slots"] as Array).is_empty())
			return i
	return -1

## Where a bay's sign hangs: over the middle of the bay, or in rows over the edge that is nearest to the door.
func sign_place(bay: Dictionary) -> Vector3:
	var x := 0.0
	var middle := 0.0
	var z := -INF
	for i: int in bay["slots"]:
		var p: Vector3 = slots[i]["pos"]
		x += p.x / (bay["slots"] as Array).size()
		middle += p.z / (bay["slots"] as Array).size()
		z = maxf(z, p.z)
	if style == "nave":
		return Vector3(x - signf(x) * 0.95, 0, middle)
	return Vector3(x, 0, z + 0.75)

## Both return the desks of the side that begins with an open one, then those of the other.
func _nave(n: int) -> Array:
	var each := 2 if n <= 3 else (3 if n <= 5 else (4 if n <= 7 else 5))
	inner_x = [5.0, 5.4, 6.0, 6.2][each - 2]
	size.x = (inner_x + WALL) * 2.0
	var first: float = [4.0, 4.0, 3.9, 2.85][each - 2]
	var strip := inner_x - PILASTER - STRIP
	var out := [[], []]
	var last := 0.0
	for s in 2:
		var side := _first if s == 0 else -_first
		var z := first
		for i in each:
			# Every other one, but in the longest nave there is only room for one on each side.
			var open := i % 2 == s and (each < 5 or i < 2)
			if i > 0:
				z += PASSAGE if open else (BEHIND_OPEN if ((out[s] as Array)[i - 1] as Dictionary)["open"] else NAVE_PITCH)
			var x := strip - (OPEN_ROOM if open else DESK + 0.15)
			(out[s] as Array).append(_slot(Vector3(x * side, 0, -z), (_over_the_aisle(x, z) if open else deg_to_rad(-90.0 - TO_DOOR)) * side, side, open, Vector3.BACK))
		last = maxf(last, z)
	size.z = last + BAY_GAP + 1.15 + FOCAL + WALL
	return out

func _rows(n: int) -> Array:
	var cols := 1 if n <= 3 else 2
	var rows := 1
	if n >= 2:
		rows = 2 if n <= 7 else (3 if n <= 11 else (4 if n <= 16 else 5))
	var pitch := 2.9 if rows < 5 else 2.4
	var first := 4.3 if rows < 5 else 4.0
	inner_x = 4.9 if cols == 1 else 6.2
	size.x = (inner_x + WALL) * 2.0
	size.z = first + (rows - 1) * pitch + DESK + (0.55 if rows < 5 else 0.05) + FOCAL + WALL
	var strip := inner_x - PILASTER - STRIP
	var out := [[], []]
	for s in 2:
		var side := _first if s == 0 else -_first
		for r in rows:
			var z := -first - r * pitch
			var open := r % 2 == s and r < 4
			for c in cols:
				var slot: Dictionary
				if open and cols == 1:
					slot = _slot(Vector3((strip - OPEN_ROOM) * side, 0, z), _over_the_aisle(strip - OPEN_ROOM, -z) * side, side, true, Vector3.BACK)
				elif open and c == 0:
					slot = _slot(Vector3(1.93 * side, 0, z), PI / 2 * side, side, true, Vector3.BACK)
				elif open:
					# Back to back with the open desk, so one comes to the two of them from two sides.
					slot = _slot(Vector3((strip - DESK) * side, 0, z), -PI / 2 * side, side, false, Vector3.FORWARD)
				else:
					var x := 2.55 if cols == 1 else [1.93, 4.0][c] as float
					var yaw := deg_to_rad(9.0 if c == 0 else 5.0) if rows < 5 else 0.0
					slot = _slot(Vector3(x * side, 0, z), -yaw * side, side, false, Vector3.LEFT * side)
				(out[s] as Array).append(slot)
		# The places at the aisle fill first, two rows at a time.
		if cols == 2:
			var by_row: Array = out[s]
			out[s] = []
			for r in range(0, rows, 2):
				for i: int in [r * 2, r * 2 + 2, r * 2 + 1, r * 2 + 3]:
					if i < by_row.size():
						(out[s] as Array).append(by_row[i])
	return out

## How far an open desk is turned: the person looks over the aisle, and as far past the door that whoever stands inside it sees
## the face beside the screen and not behind it.
static func _over_the_aisle(x: float, z: float) -> float:
	var to_door := atan2(z - ENTRY, x + 0.4)
	return PI / 2 + clampf(to_door - deg_to_rad(PAST_SCREEN), deg_to_rad(-4.0), deg_to_rad(8.0))

## from: the direction from which one comes to this desk.
static func _slot(pos: Vector3, yaw: float, side: int, open: bool, from: Vector3) -> Dictionary:
	var hand := 1 if Basis(Vector3.UP, yaw).x.dot(from) > 0.0 else -1
	return {"pos": pos, "yaw": yaw, "side": side, "window": "", "n": 0, "open": open, "hand": hand}

## Gives every window a slot: whole workspaces on one side where they fit, both sides about equally full.
func _seat(windows: Array, left_size: int) -> void:
	var order := windows.duplicate()
	var rank := {"agent": 0, "process": 1, "shell": 2}
	if order.size() > slots.size():
		# Too many to seat. People first, then machines, then empty shells.
		order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return rank.get(a.get("kind"), 2) < rank.get(b.get("kind"), 2))
		left_over = order.slice(slots.size())
		order = order.slice(0, slots.size())
	var groups := {}
	for w: Dictionary in order:
		var n := int(w.get("workspace", 1))
		if not groups.has(n):
			groups[n] = []
		(groups[n] as Array).append(w)
	var keys := groups.keys()
	keys.sort()
	var free: Array = [range(left_size), range(left_size, slots.size())]
	for n: int in keys:
		var group: Array = groups[n]
		if keys.size() == 1:
			# Across the aisle, then on, then back across it: the first and the third get the open desks.
			for i in group.size():
				_put(group[i], (free[0] if (i % 4 in [0, 3] and not (free[0] as Array).is_empty()) or (free[1] as Array).is_empty() else free[1]) as Array)
			continue
		var s := 0 if (free[0] as Array).size() >= (free[1] as Array).size() else 1
		for w: Dictionary in group:
			_put(w, (free[s] if not (free[s] as Array).is_empty() else free[1 - s]) as Array)
	_show_faces(order)
	if style == "nave":
		_spread()

## The open desks are for people. Who has one gives it to somebody of the same workspace when they are no agent.
func _show_faces(windows: Array) -> void:
	var people := {}
	for w: Dictionary in windows:
		people[w["id"]] = w.get("kind") == "agent"
	for to in slots:
		if not to["open"] or to["window"] == "" or people[to["window"]]:
			continue
		for from in slots:
			if not from["open"] and from["n"] == to["n"] and people.get(from["window"], false):
				var other: String = to["window"]
				to["window"] = from["window"]
				from["window"] = other
				break

func _put(window: Dictionary, free: Array) -> void:
	take(free.pop_front(), window)

func _join(n: int, slot: int) -> void:
	var side: int = slots[slot]["side"]
	slots[slot]["n"] = n
	for i in bays.size():
		if bays[i]["n"] == n and bays[i]["side"] == side:
			(bays[i]["slots"] as Array).append(slot)
			return
	bays.append({"n": n, "side": side, "slots": [slot]})

## Opens a small gap along the wall where one workspace ends and the next one starts.
func _spread() -> void:
	for side: int in [-1, 1]:
		var shift := 0.0
		var last := 0
		for slot in slots:
			if slot["side"] != side:
				continue
			if slot["window"] != "":
				if last > 0 and slot["n"] != last:
					shift = BAY_GAP
				last = slot["n"]
			slot["pos"] -= Vector3(0, 0, shift)
