extends Control
## The sheet on the clipboard: the room from above in brown ink, drawn after what stands there now, with the person on it.

const Kinds := preload("res://studio/kinds.gd")
const PAPER := Color("#C9B384")
const INK := Color("#2E1A0C")
const SEPIA := Color("#6B4726")

var studio: Studio
var _was := ""

func _process(_delta: float) -> void:
	# A sheet that has not changed is not painted again.
	var now := _state()
	if now != _was:
		_was = now
		queue_redraw()
		(get_parent() as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE

func _state() -> String:
	if not studio.is_open() or not is_instance_valid(studio.room) or studio.room.layout == null:
		return ""
	var you := _you()
	return "%s|%s|%s|%s|%s" % [studio.room.ground.things, studio.room.ground.desks, you.snapped(Vector3.ONE * 0.1), studio.room.accent, [studio.ghost.at, studio.ghost.yaw, studio.ghost.fault] if studio.is_placing() else ""]

## Place and direction of the person, in the room: (x, angle, z).
func _you() -> Vector3:
	if studio.player == null:
		return Vector3.ZERO
	var p := studio.room.to_local(studio.player.global_position)
	return Vector3(p.x, studio.player.yaw - studio.room.global_rotation.y, p.z)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), PAPER)
	for i in 26:
		var h := hash(i * 77)
		draw_circle(Vector2(h % 1000 / 1000.0 * size.x, (h / 1000) % 1000 / 1000.0 * size.y), 8.0 + h % 60, Color(0.62, 0.44, 0.2, 0.035))
	if not studio.is_open() or studio.room.layout == null:
		return
	var room := studio.room
	var wide := room.layout.inner_x
	var deep := room.layout.size.z - RoomLayout.WALL
	var k := minf((size.x - 44) / (wide * 2.0), (size.y - 120) / deep)
	# The door is at the bottom, where the person came in.
	var o := Vector2(size.x * 0.5, 74 + deep * k)
	var at := func(p: Vector2) -> Vector2: return o + p * k
	var title := Looks.name_of(room.session)
	var big := 34
	while big > 16 and _font().get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x > size.x - 40:
		big -= 1
	draw_string(_font(), Vector2(0, 46), title, HORIZONTAL_ALIGNMENT_CENTER, size.x, big, INK)
	var hall := Rect2(at.call(Vector2(-wide, -deep)), Vector2(wide * 2.0, deep - RoomLayout.WALL) * k)
	draw_rect(hall.grow(5), INK, false, 9.0)
	draw_rect(hall.grow(-3), SEPIA, false, 1.5)
	var gap := RoomShell.DOOR.x * 0.5 * k
	draw_line(Vector2(o.x - gap, hall.end.y + 5), Vector2(o.x + gap, hall.end.y + 5), PAPER, 10.0)
	draw_arc(Vector2(o.x - gap, hall.end.y + 5), gap * 2.0, -PI / 2, 0, 16, SEPIA, 1.5, true)
	for f in room.ground.furniture:
		_shape(f, at, Color(SEPIA, 0.34), SEPIA, 2.5)
	for d in room.ground.desks:
		_shape(d, at, Color(INK, 0.45), INK, 3.0)
	for key: String in room.ground.things:
		if key != studio.ghost.key or not studio.is_placing():
			_shape(room.ground.things[key], at, Color(room.accent.darkened(0.25), 0.75), INK)
	if studio.is_placing():
		var c := Color("#157A53") if studio.ghost.fault == "" else Color("#C2281A")
		_shape(RoomGround.outline(studio.ghost.id, studio.ghost.at, studio.ghost.yaw, studio.ghost.scale_by), at, Color(c, 0.7), c, 4.0)
	var you := _you()
	var here: Vector2 = at.call(Vector2(you.x, you.z))
	var way := Vector2(-sin(you.y), -cos(you.y))
	var side := way.orthogonal()
	draw_colored_polygon(PackedVector2Array([here + way * 19, here - way * 11 + side * 11, here - way * 5, here - way * 11 - side * 11]), Color("#C2281A"))
	draw_string(_font(), Vector2(20, size.y - 16), "%.1f × %.1f m" % [wide * 2.0, deep - RoomLayout.WALL], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, SEPIA)

static func _font() -> Font:
	return preload("res://assets/fonts/Cinzel.ttf")

func _shape(foot: PackedVector2Array, at: Callable, fill: Color, line: Color, width := 2.0) -> void:
	var p := PackedVector2Array()
	for q in foot:
		p.append(at.call(q))
	if absf(RoomGround._area(p)) > 2.0:
		draw_colored_polygon(p, fill)
	p.append(p[0])
	draw_polyline(p, line, width, true)
