extends "res://ui/visor/mark.gd"
## Top left: the mark, the floor and the room, and the state of the link to TUIOS.

var floor_title := ""
var room := {}             ## the session, or {} on the gallery
var link := true

var _ear := ""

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
	Bus.look_changed.connect(func(_id: String, _look: Dictionary, _by: String) -> void: queue_redraw())
	Bus.connected.connect(func(_h: Dictionary) -> void:
		link = true
		queue_redraw())
	Bus.disconnected.connect(func(_r: String) -> void:
		link = false
		queue_redraw())

func _process(_delta: float) -> void:
	if not link or hud.radio.hands_free_state() != _ear:
		_ear = hud.radio.hands_free_state()
		queue_redraw()

func _draw() -> void:
	var at := Vector2(34, 26)
	var x := at.x + 70
	var most := 300.0
	if tight():
		x = 24.0
		most = 210.0
	else:
		Glass.mark(self, at + Vector2(27, 27), 26, Glass.ORANGE)
	var title: String = Looks.name_of(room) if not room.is_empty() else "GALLERY"
	var accent := Looks.accent_of(room) if not room.is_empty() else Glass.ORANGE
	Glass.text(self, Glass.wide(Glass.RAJ_BOLD, 1), Vector2(x, at.y + 26), Glass.fit(Glass.RAJ_BOLD, title.to_upper(), 32, most), 32, Glass.ORANGE)
	draw_rect(Rect2(x, at.y + 34, 46, 3), accent)
	draw_rect(Rect2(x + 50, at.y + 34, 170, 1), Glass.FAINT)
	var second := floor_title.to_upper() if floor_title != "" else "THE MULTIPLEX"
	if not link:
		var on := Settings.calm or sin(Store.played * 8.0) > -0.3
		second = "LINK TO TUIOS LOST" if on else ""
	Glass.text(self, Glass.RAJ, Vector2(x, at.y + 57), Glass.fit(Glass.RAJ, second, 21, most), 21, Glass.DIM if link else Glass.RED)
	_draw_ear(Vector2(x, at.y + 90))

## The lamp that says whether the microphone is open: a full circle, a ring, or a dash, and always the word.
func _draw_ear(at: Vector2) -> void:
	if _ear == "":
		return
	var word: String = {"listening": "HANDS-FREE: LISTENING", "hearing": "HANDS-FREE: I HEAR YOU", "learning": "HANDS-FREE: A MOMENT", "waiting": "HANDS-FREE: NOT NOW", "broken": "HANDS-FREE: NO MICROPHONE"}[_ear]
	var c := Glass.RED if _ear in ["hearing", "broken"] else (Glass.ORANGE if _ear == "listening" else Glass.DIM)
	var w := Glass.measure(Glass.RAJ_BOLD, word, 19) + 46.0
	Glass.plate(self, Rect2(at.x, at.y - 21, w, 29), 8, Color(0.02, 0.016, 0.012, 0.7), Glass.fade(c, 0.8))
	var lamp := at + Vector2(17, -6)
	match _ear:
		"hearing": draw_circle(lamp, 7.0, c, true, -1.0, true)
		"listening":
			draw_circle(lamp, 3.4, c, true, -1.0, true)
			draw_arc(lamp, 7.5, 0, TAU, 28, c, 1.8, true)
		_: draw_line(lamp - Vector2(7, 0), lamp + Vector2(7, 0), c, 3.0, true)
	draw_string(Glass.RAJ_BOLD, at + Vector2(33, 0), word, Glass.LEFT, -1, 19, c.lerp(Color.WHITE, 0.2))
