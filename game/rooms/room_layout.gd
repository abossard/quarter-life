class_name RoomLayout
extends RefCounted
## Decides how big a room is and where its stations go. Pure arithmetic: no nodes, so it is easy to test.
##
## Two styles. "nave": desks along both side walls, sitters face the wall, the middle stays open.
## "rows": rows on both sides of an aisle, turned a little to the door so that the screens can be seen.

const LIMIT := Vector3(13.0, 5.8, 20.0)
const WALL := 0.3        ## thickness of the shell
const PILASTER := 0.15   ## how far pilasters stand out from the wall
const STRIP := 1.0       ## depth of the theme's zone along the side walls
const FOCAL := 5.0       ## depth of the theme's zone at the back
const ENTRY := 1.5       ## the side strips start here
const DESK := 0.97       ## a workstation reaches this far behind its origin

const MOST := 20          ## desks in the largest room
const NAVE_MOST := 10

const NAVE_PITCH := 2.35
const BAY_GAP := 0.45    ## extra room between two workspaces along a wall

var style := "rows"
var size := LIMIT                     ## outside of the shell
var inner_x := 6.2                    ## half the clear width between the walls
var slots: Array[Dictionary] = []     ## {pos, yaw, side: -1|1, window: "", n: workspace}
var bays: Array[Dictionary] = []      ## {n, side, slots: Array[int]}: a workspace, or the part of it on one side
var left_over: Array = []             ## windows that found no place

## windows: the session's list. wanted: "nave", "rows" or "" for either.
static func plan(windows: Array, wanted := "", height := 5.0) -> RoomLayout:
	var l := RoomLayout.new()
	var n := windows.size()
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

func _nave(n: int) -> Array:
	var each := 2 if n <= 3 else (3 if n <= 5 else (4 if n <= 7 else 5))
	inner_x = [5.0, 5.4, 6.0, 6.2][each - 2]
	size.x = (inner_x + WALL) * 2.0
	var first := 2.9 if each == 2 else 2.7
	size.z = first + (each - 1) * NAVE_PITCH + BAY_GAP + 1.15 + FOCAL + WALL
	var x := inner_x - PILASTER - STRIP - DESK
	var out := [[], []]
	for s in 2:
		var side := -1 if s == 0 else 1
		for i in each:
			(out[s] as Array).append({"pos": Vector3(x * side, 0, -first - i * NAVE_PITCH), "yaw": -PI / 2 * side, "side": side, "window": "", "n": 0})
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
	var out := [[], []]
	for s in 2:
		var side := -1 if s == 0 else 1
		for r in rows:
			for c in cols:
				var x := 2.55 if cols == 1 else [1.93, 4.0][c] as float
				# A turned desk needs more depth, so the outer column goes a little to the back.
				var yaw := deg_to_rad(9.0 if c == 0 else 5.0) if rows < 5 else 0.0
				(out[s] as Array).append({"pos": Vector3(x * side, 0, -first - r * pitch - (c * 0.12 if rows < 5 else 0.0)), "yaw": -yaw * side, "side": side, "window": "", "n": 0})
	return out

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
			for i in group.size():
				_put(group[i], (free[0] if (i % 2 == 0 and not (free[0] as Array).is_empty()) or (free[1] as Array).is_empty() else free[1]) as Array)
			continue
		var s := 0 if (free[0] as Array).size() >= (free[1] as Array).size() else 1
		for w: Dictionary in group:
			_put(w, (free[s] if not (free[s] as Array).is_empty() else free[1 - s]) as Array)
	if style == "nave":
		_spread()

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
