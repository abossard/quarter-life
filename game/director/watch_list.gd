extends Node
## Tells the bridge which screens to send: those that the person can see, nearest first.

const PER_SECOND := 3.0
const FAR := 26.0           ## the glass is a few pixels wide from there
const DOORSTEP := 9.0       ## before a door opens its screens are on their way

var _d: Director
var _wait := 0.0
var _terminal := ""
var _focus := ""

func setup(director: Director) -> void:
	_d = director
	Bus.terminal_opened.connect(func(window: String) -> void:
		_terminal = window
		_wait = 0.0)
	Bus.terminal_closed.connect(func(_window: String) -> void: _terminal = "")
	Bus.focus_changed.connect(func(target: Dictionary) -> void: _focus = str(target.get("window", "")))

func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or _d == null or not _d.started:
		return
	_wait = 1.0 / PER_SECOND
	Net.watch(visible_windows())

func visible_windows() -> Array:
	var ranked: Array = []      ## [rank, window]
	var here := _d.ears.room()
	var me := _d.ears.position()
	for r: Room in _d.level.rooms():
		var door := me.distance_to(r.global_position)
		if r != here and not (r.is_visible_in_tree() and door < 45.0) and door > DOORSTEP:
			continue
		for ws: Workstation in r.stations():
			var at := ws.global_position + Vector3.UP
			var far := me.distance_to(at)
			if far < FAR and absf(at.y - me.y) < 4.5:
				ranked.append([_d.ears.rank(at), ws.window_id])
	ranked.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var out: Array = []
	# The manager's pane is in no room and in no session.
	var office := _d.level.station("manager")
	if office and Store.manager.get("mode", "") == "agent" and me.distance_to(office.global_position) < FAR and absf(office.global_position.y - me.y) < 4.5:
		ranked.push_front([0.0, "manager"])
	for w: String in [_terminal, _focus, _d.talk.partner]:
		if w != "" and Store.windows.has(w):
			out.append(w)
	out.append_array(ranked.map(func(e: Array) -> String: return e[1]))
	return out
