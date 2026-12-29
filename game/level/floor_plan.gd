class_name FloorPlan
extends RefCounted
## Which session gets which room. Pure data: no nodes. Once a session has a slot it keeps it as long as it lives.

## The rooms that one sees first when one walks in come first.
const ORDER: Array[String] = ["N1", "S2", "E1", "N2", "S1", "W2", "E2", "W1"]
## The ground floor gives its south side to the gatehouse.
const GROUND: Array[String] = ["N1", "N2", "E1", "W2", "W1", "E2"]
const MIN_STOREYS := 2
const LOOSE := "~"   ## key of the sessions that belong to no space

class Storey:
	var key := ""      ## "" while nobody has claimed it
	var title := ""
	var slots := {}    ## slot -> session id

var storeys: Array[Storey] = []
var _where := {}     ## session id -> [storey, slot]
var _keys := {}      ## session id -> key

static func of(sessions: Array) -> FloorPlan:
	var plan := FloorPlan.new()
	var groups := {}
	var order: Array[String] = []
	var sorted := sessions.duplicate()
	sorted.sort_custom(_before)
	for s: Dictionary in sorted:
		var k := key_of(s)
		if not groups.has(k):
			groups[k] = []
			order.append(k)
		groups[k].append(s)
	for k in order:
		var first := true
		for s: Dictionary in groups[k]:
			if first or not plan._room_on_top(k):
				plan._raise()
				first = false
			plan.add(s)
	while plan.storeys.size() < MIN_STOREYS:
		plan._raise()
	return plan

static func _before(a: Dictionary, b: Dictionary) -> bool:
	var ra := int(a.get("rank", 0))
	var rb := int(b.get("rank", 0))
	return ra < rb if ra != rb else str(a.get("name", "")) < str(b.get("name", ""))

## A linked host comes before a space: its sessions live on another machine.
static func key_of(session: Dictionary) -> String:
	var host: Variant = session.get("host", "")
	var space: Variant = session.get("space", "")
	if host is String and host != "":
		return "@" + host
	if space is String and space != "":
		return "#" + space
	return LOOSE

static func slots_of(storey: int) -> Array[String]:
	return GROUND if storey == 0 else ORDER

func _room_on_top(key: String) -> bool:
	var top := storeys[-1]
	return top.key == key and top.slots.size() < slots_of(storeys.size() - 1).size()

func _raise() -> Storey:
	var s := Storey.new()
	storeys.append(s)
	_name_all()
	return s

## Gives a session its place: on a floor of its own space, else on a floor that nobody uses, else on a new one.
## Returns [storey, slot].
func add(session: Dictionary) -> Array:
	var id: String = session["id"]
	if _where.has(id):
		return _where[id]
	var key := key_of(session)
	var at := -1
	for pass_key: String in [key, ""]:
		for i in storeys.size():
			if at < 0 and storeys[i].key == pass_key and storeys[i].slots.size() < slots_of(i).size():
				at = i
	if at < 0:
		_raise()
		at = storeys.size() - 1
	storeys[at].key = key
	for slot in slots_of(at):
		if not storeys[at].slots.has(slot):
			storeys[at].slots[slot] = id
			_where[id] = [at, slot]
			_keys[id] = key
			break
	_name_all()
	return _where[id]

func remove(id: String) -> void:
	if not _where.has(id):
		return
	var w: Array = _where[id]
	var s := storeys[w[0]]
	s.slots.erase(w[1])
	if s.slots.is_empty():
		s.key = ""
	_where.erase(id)
	_keys.erase(id)
	_name_all()

## [storey, slot], or an empty array.
func place_of(id: String) -> Array:
	return _where.get(id, [])

## True when the session now belongs to another space than the one it was placed by.
func has_moved(session: Dictionary) -> bool:
	return _keys.has(session["id"]) and _keys[session["id"]] != key_of(session)

func _name_all() -> void:
	var count := {}
	var seen := {}
	for s in storeys:
		count[s.key] = count.get(s.key, 0) + 1
	for s in storeys:
		seen[s.key] = seen.get(s.key, 0) + 1
		if s.key == "":
			s.title = "Unallocated"
			continue
		var base := "Common Halls" if s.key == LOOSE else KeepSigns.clean(s.key.substr(1), 22)
		if base == base.to_lower():
			base = base.capitalize()
		s.title = base + (" " + roman(seen[s.key]) if count[s.key] > 1 else "")

static func roman(n: int) -> String:
	var out := ""
	for r: Array in [[10, "X"], [9, "IX"], [5, "V"], [4, "IV"], [1, "I"]]:
		while n >= int(r[0]):
			out += r[1]
			n -= int(r[0])
	return out

func directory() -> Array:
	var out := []
	for i in storeys.size():
		var ids := []
		for slot in slots_of(i):
			if storeys[i].slots.has(slot):
				ids.append(storeys[i].slots[slot])
		out.append({"title": storeys[i].title, "sessions": ids})
	return out
