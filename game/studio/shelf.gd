extends Control
## A shelf of things that turn in the light, drawn by one small camera of its own. One focus; the arrow keys walk over it.

signal moved()
signal chosen(id: String)

const Glass := preload("res://ui/glass.gd")
const Kinds := preload("res://studio/kinds.gd")
const COLUMNS := 4
const ROWS := 3
const CELL := 1.0            ## of the little stage, for one thing
const TURNS := 0.5           ## radians in a second

var ids: Array = []
var first_row := 0
var points := 17
var _at := 0
var _view := SubViewport.new()
var _camera := Camera3D.new()
var _stage := {}             ## id -> Node3D on the stage
var _coming := {}            ## id -> path that is being loaded
var _time := 0.0
var _hover := -1

func _init() -> void:
	focus_mode = FOCUS_ALL
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	mouse_exited.connect(func() -> void:
		_hover = -1
		queue_redraw())

func _ready() -> void:
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_2X
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_view)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = ROWS * CELL
	_camera.position = Vector3(0, 0, 10)
	_view.add_child(_camera)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#FFE6C8")
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_camera.environment = env
	for l: Array in [[Vector3(-35, -35, 0), Color("#FFE2B8"), 2.2], [Vector3(-10, 140, 0), Color("#8FC7FF"), 1.4]]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = l[0]
		sun.light_color = l[1]
		sun.light_energy = l[2]
		_view.add_child(sun)
	resized.connect(_fit)
	_fit()

func _fit() -> void:
	_view.size = Vector2i(maxi(int(size.x), 16), maxi(int(_cell_size().y * ROWS), 16))

func show_shelf(list: Array, keep := false) -> void:
	ids = list
	if not keep:
		_at = 0
		first_row = 0
	_at = clampi(_at, 0, maxi(ids.size() - 1, 0))
	_restock()

func current() -> String:
	return ids[_at] if _at < ids.size() else ""

func select(id: String) -> void:
	_at = maxi(ids.find(id), 0)
	_scroll_there()

func rows() -> int:
	return ceili(ids.size() / float(COLUMNS))

func _cell_size() -> Vector2:
	return Vector2(size.x / COLUMNS, size.y / ROWS)

func _cell(i: int) -> Rect2:
	var c := _cell_size()
	return Rect2(Vector2(i % COLUMNS, i / COLUMNS - first_row) * c, c)

func _gui_input(e: InputEvent) -> void:
	var b := e as InputEventMouseButton
	if b and b.pressed and b.button_index == MOUSE_BUTTON_LEFT:
		var i := _index_at(b.position)
		if i >= 0:
			grab_focus()
			_go_to(i)
			chosen.emit(ids[i])
	elif b and b.pressed and b.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var to := clampi(first_row + (-1 if b.button_index == MOUSE_BUTTON_WHEEL_UP else 1), 0, maxi(rows() - ROWS, 0))
		if to == first_row:
			return
		first_row = to
		_restock()
	elif e is InputEventMouseMotion:
		var i := _index_at((e as InputEventMouseMotion).position)
		if i != _hover:
			_hover = i
			if i >= 0:
				_at = i
				moved.emit()
			queue_redraw()
	elif e.is_action_pressed("ui_accept") and current() != "":
		chosen.emit(current())
	elif e.is_action_pressed("ui_left", true) and _at > 0:
		_go_to(_at - 1)
	elif e.is_action_pressed("ui_right", true) and _at < ids.size() - 1:
		_go_to(_at + 1)
	elif e.is_action_pressed("ui_up", true) and _at >= COLUMNS:
		_go_to(_at - COLUMNS)
	elif e.is_action_pressed("ui_down", true) and _at / COLUMNS < rows() - 1:
		_go_to(mini(_at + COLUMNS, ids.size() - 1))
	else:
		return
	accept_event()

func _index_at(p: Vector2) -> int:
	for i in ids.size():
		if i / COLUMNS >= first_row and i / COLUMNS < first_row + ROWS and _cell(i).has_point(p):
			return i
	return -1

func _go_to(i: int) -> void:
	_at = i
	Sfx.play("ui_move")
	_scroll_there()
	moved.emit()

func _scroll_there() -> void:
	var row := _at / COLUMNS
	var was := first_row
	first_row = clampi(first_row, row - ROWS + 1, row)
	if was != first_row or _stage.is_empty():
		_restock()
	queue_redraw()

## Brings what is on view, and takes away the rest. Models come from the disk while the picture goes on.
func _restock() -> void:
	var shown := ids.slice(first_row * COLUMNS, (first_row + ROWS) * COLUMNS)
	for id: String in _stage.keys():
		if not id in shown:
			(_stage[id] as Node3D).queue_free()
			_stage.erase(id)
	for id: String in shown:
		if not _stage.has(id) and not _coming.has(id):
			_coming[id] = "res://assets/props/%s/%s.gltf" % [id, id]
			ResourceLoader.load_threaded_request(_coming[id])
	for id: String in _stage:
		_put(id)
	queue_redraw()

func _put(id: String) -> void:
	var i := ids.find(id) - first_row * COLUMNS
	var wide := size.x / _view.size.y * ROWS * CELL if _view.size.y > 0 else 4.0
	(_stage[id] as Node3D).position = Vector3(((i % COLUMNS + 0.5) / COLUMNS - 0.5) * wide, (1.0 - (i / COLUMNS)) * CELL + 0.09, 0)

func _process(delta: float) -> void:
	_time += delta * (0.35 if Settings.calm else 1.0)
	for id: String in _coming.keys():
		var how := ResourceLoader.load_threaded_get_status(_coming[id])
		if how == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		if how == ResourceLoader.THREAD_LOAD_LOADED:
			ResourceLoader.load_threaded_get(_coming[id])
			if id in ids.slice(first_row * COLUMNS, (first_row + ROWS) * COLUMNS):
				_arrive(id)
		_coming.erase(id)
		queue_redraw()
	for id: String in _stage:
		var here := id == current()
		(_stage[id].get_child(0) as Node3D).rotation = Vector3(0.0, _time * TURNS * (2.0 if here else 1.0) + ids.find(id) * 0.7, 0)
		(_stage[id] as Node3D).scale = Vector3.ONE * lerpf((_stage[id] as Node3D).scale.x, 1.14 if here else 1.0, minf(delta * 10.0, 1.0))

func _arrive(id: String) -> void:
	var holder := Node3D.new()
	var spin := Node3D.new()
	holder.add_child(spin)
	var model := Props.make(id)
	var b := Props.bounds(id)
	# Everything as large as its cell allows, whichever way it is turned.
	var round := Vector2(b.size.x, b.size.z).length()
	var fit := minf(0.94 * (size.x / COLUMNS) / (size.y / ROWS) / round, 0.74 / (b.size.y + round * 0.33))
	model.scale = Vector3.ONE * fit
	model.position = -b.get_center() * fit
	spin.add_child(model)
	holder.rotation.x = 0.34
	_view.add_child(holder)
	_stage[id] = holder
	_put(id)

func _draw() -> void:
	for i in ids.size():
		var row := i / COLUMNS - first_row
		if row < 0 or row >= ROWS:
			continue
		var r := _cell(i).grow(-3)
		var here := i == _at and (has_focus() or i == _hover)
		Glass.plate(self, r, 9, Color(1, 0.72, 0.4, 0.13 if here else 0.045), Glass.ORANGE if here else Glass.fade(Glass.FAINT, 0.6), 2.0 if here else 1.0)
		if _coming.has(ids[i]):
			draw_string(Glass.RAJ, Vector2(r.position.x, r.get_center().y), "coming …", Glass.CENTER, r.size.x, points, Glass.DIM)
	draw_texture_rect(_view.get_texture(), Rect2(Vector2.ZERO, Vector2(size.x, _cell_size().y * ROWS)), false)
	for i in ids.size():
		var row := i / COLUMNS - first_row
		if row < 0 or row >= ROWS:
			continue
		var r := _cell(i).grow(-3)
		var here := i == _at
		var name := Glass.fit(Glass.RAJ_BOLD, Kinds.title_of(ids[i]), points, r.size.x - 10)
		Glass.text(self, Glass.RAJ_BOLD, Vector2(r.position.x, r.end.y - 7), name, points, Glass.ORANGE if here else Glass.PALE, Glass.CENTER, r.size.x)
	if rows() > ROWS:
		var bar := Rect2(size.x - 4, 6, 3, size.y - 12)
		draw_rect(bar, Glass.fade(Glass.FAINT, 0.6))
		draw_rect(Rect2(bar.position.x, bar.position.y + bar.size.y * first_row / rows(), 3, bar.size.y * ROWS / rows()), Glass.ORANGE)
