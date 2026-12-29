extends "res://ui/visor/mark.gd"
## Top left: the mark, the floor and the room, and the state of the link to TUIOS.

var floor_title := ""
var room := {}             ## the session, or {} on the gallery
var link := true

func _ready() -> void:
	Bus.floor_changed.connect(func(index: int, title: String) -> void:
		floor_title = ("FLOOR %d   %s" % [index, title]).strip_edges()
		queue_redraw())
	Bus.room_entered.connect(func(id: String) -> void:
		room = Store.session(id)
		queue_redraw())
	Bus.room_left.connect(func(id: String) -> void:
		if room.get("id", "") == id:
			room = {}
		queue_redraw())
	Bus.connected.connect(func(_h: Dictionary) -> void:
		link = true
		queue_redraw())
	Bus.disconnected.connect(func(_r: String) -> void:
		link = false
		queue_redraw())

func _process(_delta: float) -> void:
	if not link:
		queue_redraw()

func _draw() -> void:
	var at := Vector2(34, 26)
	Glass.mark(self, at + Vector2(27, 27), 26, Glass.ORANGE)
	var x := at.x + 70
	var title: String = str(room.get("label", room.get("name", ""))) if not room.is_empty() else "GALLERY"
	var accent := Palette.accent_of(room) if not room.is_empty() else Glass.ORANGE
	Glass.text(self, Glass.wide(Glass.RAJ_BOLD, 1), Vector2(x, at.y + 26), Glass.fit(Glass.RAJ_BOLD, title.to_upper(), 32, 300), 32, Glass.ORANGE)
	draw_rect(Rect2(x, at.y + 34, 46, 3), accent)
	draw_rect(Rect2(x + 50, at.y + 34, 170, 1), Glass.FAINT)
	var second := floor_title.to_upper() if floor_title != "" else "THE MULTIPLEX"
	if not link:
		var on := sin(Time.get_ticks_msec() * 0.008) > -0.3
		second = "LINK TO TUIOS LOST" if on else ""
	Glass.text(self, Glass.RAJ, Vector2(x, at.y + 57), Glass.fit(Glass.RAJ, second, 21, 300), 21, Glass.DIM if link else Glass.RED)
