extends CanvasLayer
## What the lantern in the hand throws on the air: five pages to change a room with. While a thing looks for its place, the
## panel is gone and a line of keys is left.

const Glass := preload("res://ui/glass.gd")
const Keys := preload("res://studio/keys.gd")
const Kinds := preload("res://studio/kinds.gd")
const PAGES := [["ROOM", preload("res://studio/page_room.gd")], ["LIGHT", preload("res://studio/page_light.gd")], ["NAME", preload("res://studio/page_name.gd")],
	["THINGS", preload("res://studio/page_things.gd")], ["UNDO", preload("res://studio/page_undo.gd")]]
const WIDTH := 700.0
const SAY_FOR := 5.0

var studio: Studio
var page: Control

var _root := Control.new()
var _beam := Control.new()
var _frame := PanelContainer.new()
var _box := VBoxContainer.new()
var _title: Label
var _tabs := HBoxContainer.new()
var _tab_buttons: Array[Button] = []
var _scroll := ScrollContainer.new()
var _keys := Control.new()
var _note := Control.new()
var _line := Control.new()          ## the keys while placing
var _said := ""
var _bad := false
var _said_for := 0.0
var _here := 0.0                    ## 0 folded … 1 open
var _shake := 0.0
var _skin := ShaderMaterial.new()

func _init() -> void:
	layer = 11

func _ready() -> void:
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = Glass.theme()
	add_child(_root)
	_beam.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_beam.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_beam.draw.connect(_draw_beam)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_beam.material = add
	_root.add_child(_beam)
	_skin.shader = preload("res://studio/panel.gdshader")
	_frame.add_theme_stylebox_override("panel", Glass.box(Color(0.035, 0.030, 0.026, 0.86), Glass.fade(Glass.ORANGE, 0.5), 26, 1, 26))
	_frame.material = _skin
	_frame.draw.connect(_draw_scale)
	_frame.anchor_left = 1.0
	_frame.anchor_right = 1.0
	_frame.anchor_bottom = 1.0
	_root.add_child(_frame)
	_box.add_theme_constant_override("separation", 14)
	_frame.add_child(_box)
	_title = Glass.label("", 20, Glass.DIM, Glass.wide(Glass.RAJ_BOLD, 3))
	_title.clip_text = true
	_box.add_child(_title)
	_tabs.add_theme_constant_override("separation", 6)
	_box.add_child(_tabs)
	var group := ButtonGroup.new()
	for i in PAGES.size():
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void: studio.show_page(i))
		_tabs.add_child(b)
		_tab_buttons.append(b)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_box.add_child(_scroll)
	_note.draw.connect(_draw_note)
	_box.add_child(_note)
	_keys.draw.connect(_draw_keys)
	_box.add_child(_keys)
	_line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_line.draw.connect(_draw_line)
	_root.add_child(_line)
	studio.page_changed.connect(func(_i: int) -> void: _turn_page())
	studio.placing_changed.connect(_on_placing)
	studio.said.connect(say)
	Settings.changed.connect(func(key: String) -> void:
		if key == "text_scale" and studio.is_open():
			open())
	_root.hide()

func open() -> void:
	_root.show()
	_measure()
	_turn_page()
	set_process(true)

func close() -> void:
	_said = ""
	if page:
		_scroll.remove_child(page)
		page.queue_free()
		page = null

## The look or something in the room has changed.
func refresh() -> void:
	if page:
		page.call("refresh")
	_name_room()

func is_typing() -> bool:
	return _root.visible and get_viewport().gui_get_focus_owner() is LineEdit

func say(text: String, bad := false) -> void:
	_said = text
	_bad = bad
	_said_for = SAY_FOR
	if bad and not Settings.calm:
		_shake = 1.0

## A size of letters after the person's own scale.
static func size_of(points: float) -> int:
	return roundi(points * clampf(Settings.text_scale, 0.8, 2.0))

## Of the screen, with its margin.
func width() -> float:
	return WIDTH * clampf(lerpf(1.0, clampf(Settings.text_scale, 0.8, 2.0), 0.45), 0.92, 1.32) + 44.0

func _measure() -> void:
	var s := clampf(Settings.text_scale, 0.8, 2.0)
	_frame.offset_left = -width()
	_frame.offset_right = -44
	_frame.offset_top = 44
	_frame.offset_bottom = -44
	_title.add_theme_font_size_override("font_size", size_of(20))
	_note.custom_minimum_size.y = 38 * s
	_keys.custom_minimum_size.y = 34 * s
	for i in _tab_buttons.size():
		var b := _tab_buttons[i]
		b.text = "%s %s" % [Keys.label((KEY_1 + i) as Key), PAGES[i][0]]
		b.add_theme_font_size_override("font_size", size_of(21) if s < 1.35 else size_of(17))
		for state: String in ["normal", "hover", "pressed", "focus"]:
			var box := (Glass.theme().get_stylebox(state, "Button") as StyleBoxFlat).duplicate() as StyleBoxFlat
			box.set_content_margin_all(6)
			b.add_theme_stylebox_override(state, box)

func _name_room() -> void:
	if studio.is_open():
		_title.text = "BUILD MODE   ·   " + Looks.name_of(studio.room.session).to_upper()

func _turn_page() -> void:
	if page:
		_scroll.remove_child(page)
		page.queue_free()
	page = (PAGES[studio.page][1] as GDScript).new()
	page.set("studio", studio)
	page.set("panel", self)
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.add_child(page)
	_scroll.scroll_vertical = 0
	for i in _tab_buttons.size():
		_tab_buttons[i].set_pressed_no_signal(i == studio.page)
	page.call("refresh")
	_name_room()
	_focus_page.call_deferred()

func _focus_page() -> void:
	if page and page.is_inside_tree() and not studio.is_placing():
		var first: Control = page.call("first")
		if first and first.is_inside_tree():
			first.grab_focus()

func _on_placing(on: bool) -> void:
	if on:
		var owner_now := get_viewport().gui_get_focus_owner()
		if owner_now:
			owner_now.release_focus()
	elif studio.is_open():
		refresh()
		_focus_page()

# --- keys ------------------------------------------------------------------------------------------------------------

func _input(e: InputEvent) -> void:
	if not studio.is_open() or studio.is_placing() or not e is InputEventKey or not e.is_pressed():
		return
	var k := e as InputEventKey
	var place := k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode
	if page and page.has_method("key") and page.call("key", k):
		get_viewport().set_input_as_handled()
		return
	if is_typing():
		if place == KEY_ESCAPE:
			_scroll.grab_focus()
			_tab_buttons[studio.page].grab_focus()
			get_viewport().set_input_as_handled()
		return
	if place >= KEY_1 and place < KEY_1 + PAGES.size() and not k.echo:
		studio.show_page(place - KEY_1)
		Sfx.play("ui_move")
		get_viewport().set_input_as_handled()
	elif place in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN] and get_viewport().gui_get_focus_owner() == null:
		_focus_page()
		get_viewport().set_input_as_handled()

# --- drawing ---------------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	var want := 1.0 if studio.is_open() and not studio.is_placing() else 0.0
	_here = want if Settings.calm and want == 0.0 else move_toward(_here, want, delta * 3.4)
	_said_for = maxf(_said_for - delta, 0.0)
	_shake = maxf(_shake - delta * 2.6, 0.0)
	var e := ease(_here, 0.35)
	_frame.visible = _here > 0.0
	_skin.set_shader_parameter("unrolled", e if not Settings.calm else 1.0)
	_skin.set_shader_parameter("still", 1.0 if Settings.calm else 0.0)
	_frame.modulate.a = clampf(_here * 1.6, 0.0, 1.0)
	_frame.position.x = _root.size.x + _frame.offset_left + sin(_shake * 26.0) * _shake * 9.0
	for c: Control in [_beam, _keys, _note, _line]:
		c.queue_redraw()
	if not studio.is_open() and _here <= 0.0:
		_root.hide()
		set_process(false)

## The light goes from the lens of the lantern to the edge of the panel.
func _draw_beam() -> void:
	if studio.tool == null:
		return
	var lens: Vector2 = studio.tool.lens_on_screen(_beam.size)
	if studio.is_placing():
		_draw_throw(lens)
	if _here <= 0.01:
		return
	var r := _frame.get_rect()
	var c := Glass.fade(Glass.ORANGE.lerp(studio.room.accent, 0.25) if studio.is_open() else Glass.ORANGE, 0.26 * _here)
	var out := Glass.fade(c, 0.15)
	var top := r.position + Vector2(0, 4)
	var low := Vector2(r.position.x, r.end.y - 4)
	_beam.draw_polygon(PackedVector2Array([lens, top, low]), PackedColorArray([c, out, out]))
	for i in 5:
		var t := (i + 0.5) / 5.0
		var wave := 0.0 if Settings.calm else sin(Time.get_ticks_msec() * 0.0011 + i * 2.1) * 0.03
		var a := top.lerp(low, clampf(t + wave - 0.03, 0.0, 1.0))
		var b := top.lerp(low, clampf(t + wave + 0.03, 0.0, 1.0))
		_beam.draw_polygon(PackedVector2Array([lens, a, b]), PackedColorArray([Glass.fade(c, 0.8), out, out]))

## The same light on the thing in the hand: a cone from the lens around what one sees of it.
func _draw_throw(lens: Vector2) -> void:
	var g := studio.ghost
	var eye := studio.player.camera
	var box := Props.bounds(g.id)
	var where := g.global_transform * RoomProps.place_of({"pos": g.at, "yaw": g.yaw, "scale": g.scale_by})
	var from := INF
	var to := -INF
	var far := 0.0
	var middle := where * box.get_center()
	if eye.is_position_behind(middle):
		return
	var way := (eye.unproject_position(middle) - lens).angle()
	for i in 8:
		var corner := where * box.get_endpoint(i)
		if eye.is_position_behind(corner):
			return
		var v := eye.unproject_position(corner) - lens
		var turn := angle_difference(way, v.angle())
		from = minf(from, turn)
		to = maxf(to, turn)
		far = maxf(far, v.length())
	var c := Glass.fade(Studio.Ghost.FITS if g.fault == "" else Studio.Ghost.WRONG, 0.20)
	var out := Glass.fade(c, 0.0)
	var edge := PackedVector2Array([lens])
	var light := PackedColorArray([c])
	for i in 9:
		edge.append(lens + Vector2.from_angle(way + lerpf(from, to, i / 8.0)) * far)
		light.append(out)
	_beam.draw_polygon(edge, light)

## Marks of a surveyor's staff down the edge that the light falls on, and crosses in the corners.
func _draw_scale() -> void:
	var size := _frame.size
	var n := 40
	for i in range(1, n):
		var y := lerpf(0.0, size.y, i / float(n))
		var long := 13.0 if i % 10 == 0 else (8.0 if i % 5 == 0 else 5.0)
		_frame.draw_line(Vector2(1, y), Vector2(long, y), Glass.fade(Glass.ORANGE, 0.75 if i % 5 == 0 else 0.4), 1.5)
	for p: Vector2 in [Vector2(size.x - 13, size.y - 13), Vector2(13, size.y - 13), Vector2(13, 13)]:
		_frame.draw_line(p - Vector2(5, 0), p + Vector2(5, 0), Glass.fade(Glass.ORANGE, 0.6), 1.5)
		_frame.draw_line(p - Vector2(0, 5), p + Vector2(0, 5), Glass.fade(Glass.ORANGE, 0.6), 1.5)

func _draw_note() -> void:
	if _said_for <= 0.0 or _said == "":
		return
	var a := clampf(_said_for * 2.0, 0.0, 1.0)
	var c := Glass.RED if _bad else Glass.PALE
	var size := size_of(24)
	var r := Rect2(Vector2.ZERO, _note.size)
	Glass.plate(_note, r, 9, Color(c.r, c.g, c.b, 0.14 * a), Glass.fade(c, a))
	_note.draw_string(Glass.RAJ_BOLD, Vector2(16, r.size.y * 0.5 + size * 0.34), ("NO.  " if _bad else "") + Glass.fit(Glass.RAJ_BOLD, _said, size, r.size.x - (80 if _bad else 32)), Glass.LEFT, -1, size, Glass.fade(c, a))

func _draw_keys() -> void:
	if not studio.is_open() or page == null:
		return
	var list: Array = page.call("hints")
	if not is_typing():
		# Undo is the first to go when they do not all fit: it has a page of its own.
		list = list + [[Keys.label(KEY_ESCAPE), "done"], [Keys.undo(), "undo"]]
	var h := 24.0 * clampf(Settings.text_scale, 0.8, 1.3)
	var x := 0.0
	for k: Array in list:
		var w := Glass.measure(Glass.RAJ, k[1], int(h * 0.8))
		if x + w + 60 > _keys.size.x:
			break
		x += Glass.key_cap(_keys, Vector2(x, 4), k[0], h, Glass.DIM) + 7
		Glass.text(_keys, Glass.RAJ, Vector2(x, 4 + h * 0.78), k[1], int(h * 0.8), Glass.PALE)
		x += w + 18

## Placing: what it is, whether it fits, and the keys.
func _draw_line() -> void:
	if not studio.is_placing():
		return
	var g := studio.ghost
	var s := clampf(Settings.text_scale, 0.8, 2.0)
	var size := _line.size
	var good := g.fault == ""
	var c := Studio.Ghost.FITS if good else Glass.RED
	var title := Kinds.title_of(g.id)
	var words := "It fits." if good else g.fault
	var big := size_of(30)
	var small := size_of(21)
	var w := minf(maxf(Glass.measure(Glass.RAJ_BOLD, words, big) + big * 1.7, Glass.measure(Glass.RAJ, title + Kinds.size_line(g.id, g.scale_by), small) + 60) + 48, size.x - 80)
	# Under the compass: the middle is for the thing, and what people say stands below.
	var r := Rect2((size.x - w) * 0.5, 84, w, (big + small) * 1.32 + 18)
	Glass.plate(_line, r, 14, Color(0.03, 0.026, 0.022, 0.78), Glass.fade(c, 0.8))
	var y := r.position.y + 10 + big * 0.92
	_draw_sign(_line, Vector2(r.position.x + 24 + big * 0.42, y - big * 0.32), big * 0.42, good, c)
	_line.draw_string(Glass.RAJ_BOLD, Vector2(r.position.x + 24 + big * 1.25, y), Glass.fit(Glass.RAJ_BOLD, words, big, w - 48 - big * 1.3), Glass.LEFT, -1, big, c)
	y += small * 1.35
	_line.draw_string(Glass.RAJ, Vector2(r.position.x + 24, y), Glass.fit(Glass.RAJ, "%s   ·   %s" % [title, Kinds.size_line(g.id, g.scale_by)], small, w - 48), Glass.LEFT, -1, small, Glass.PALE)
	if _said_for > 0.0 and _bad and _said != g.fault:
		Glass.text(_line, Glass.RAJ_BOLD, Vector2(0, r.end.y + small * 1.5), _said, small, Glass.RED, Glass.CENTER, size.x)
	var turn := "%s %s" % [Keys.label(KEY_Q), Keys.label(KEY_E)]
	var list := [["ENTER", "put it down"], [turn, "turn"] if g.mount != Kinds.Mount.WALL else [], ["%s %s" % [Keys.label(KEY_R), Keys.label(KEY_F)], "size %d%%" % roundi(g.scale_by * 100.0)], ["← ↑ ↓ →", "move by hand"],
		[Keys.label(KEY_SHIFT) + " + ENTER", "and another"] if g.key == "" else [Keys.label(KEY_DELETE), "take away"], [Keys.label(KEY_ESCAPE), "back"]]
	list = list.filter(func(k: Array) -> bool: return not k.is_empty())
	var h := 27.0 * minf(s, 1.35)
	var total := 0.0
	for k: Array in list:
		total += maxf(Glass.measure(Glass.RAJ_BOLD, k[0], int(h * 0.72)) + h * 0.5, h) + 8 + Glass.measure(Glass.RAJ_BOLD, k[1], int(h * 0.76)) + 24
	var x := (size.x - total + 24) * 0.5
	var at := size.y - 84
	Glass.plate(_line, Rect2(x - 20, at - 10, total + 16, h + 20), 12, Color(0.02, 0.016, 0.012, 0.66), Glass.FAINT)
	for k: Array in list:
		x += Glass.key_cap(_line, Vector2(x, at), k[0], h, Glass.ORANGE) + 8
		Glass.text(_line, Glass.RAJ_BOLD, Vector2(x, at + h * 0.76), k[1], int(h * 0.76), Glass.PALE)
		x += Glass.measure(Glass.RAJ_BOLD, k[1], int(h * 0.76)) + 24

## A tick or a cross. Colour alone would not do for everybody.
static func _draw_sign(ci: CanvasItem, at: Vector2, r: float, good: bool, c: Color) -> void:
	ci.draw_arc(at, r, 0, TAU, 32, c, r * 0.16, true)
	var w := r * 0.26
	if good:
		ci.draw_polyline(PackedVector2Array([at + Vector2(-0.45, 0.02) * r, at + Vector2(-0.12, 0.38) * r, at + Vector2(0.5, -0.36) * r]), c, w, true)
	else:
		ci.draw_line(at + Vector2(-0.38, -0.38) * r, at + Vector2(0.38, 0.38) * r, c, w, true)
		ci.draw_line(at + Vector2(-0.38, 0.38) * r, at + Vector2(0.38, -0.38) * r, c, w, true)
