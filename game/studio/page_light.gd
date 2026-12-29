extends VBoxContainer
## Page 2: the room's colour, and its light and air. Everything shows in the room while it moves.

const Glass := preload("res://ui/glass.gd")
const Swatches := preload("res://studio/swatches.gd")
const Strip := preload("res://studio/strip.gd")

var studio: Studio
var panel: Node
var _swatches := Swatches.new()
var _hue := Strip.new()
var _strips := {}

func _init() -> void:
	add_theme_constant_override("separation", 14)

func _ready() -> void:
	var points: int = panel.size_of(23)
	_swatches.points = panel.size_of(19)
	_swatches.picked.connect(func(c: String) -> void: studio.change({"accent": c}, "%s it is." % Swatches.name_of(c)))
	add_child(_swatches)
	_hue.title = "Any other colour"
	_hue.points = points
	_hue.high = 360.0
	_hue.step = 1.0
	_hue.big_step = 6.0
	_hue.paint = func(part: float) -> Color: return Color.from_hsv(part, 0.68, 1.0)
	_hue.tell = func(_v: float) -> String: return Swatches.name_of("#" + studio.room.accent.to_html(false).to_upper())
	_hue.changed.connect(func(v: float) -> void: studio.preview("accent", "#" + Color.from_hsv(v / 360.0, 0.68, 1.0).to_html(false).to_upper()))
	_hue.cleared.connect(func() -> void: studio.change({"accent": null}, "Its own colour again."))
	add_child(_hue)
	_strip("brightness", "Brightness", Looks.BRIGHTNESS, 1.0, func(p: float) -> Color: return Color("#FFD9A0") * (0.12 + p * 0.88),
		func(v: float) -> String: return "%d%%" % roundi(v * 100.0), points)
	_strip("warmth", "Warmth", Looks.WARMTH, 0.0, func(p: float) -> Color: return Color("#8CC8FF").lerp(Color("#F6F0E6"), p * 2.0) if p < 0.5 else Color("#F6F0E6").lerp(Color("#FF9A3D"), p * 2.0 - 1.0),
		func(v: float) -> String: return "as it is" if absf(v) < 0.03 else ("%d%% candle" % roundi(v * 100.0) if v > 0.0 else "%d%% moon" % roundi(-v * 100.0)), points)
	_strip("fog", "Haze", Looks.FOG, 1.0, func(p: float) -> Color: return Color("#20262E").lerp(Color("#C9CED2"), p),
		func(v: float) -> String: return "clear air" if v < 0.05 else "%d%%" % roundi(v * 100.0), points)

func _strip(key: String, title: String, limits: Vector2, own: float, paint: Callable, tell: Callable, points: int) -> void:
	var s := Strip.new()
	s.title = title
	s.low = limits.x
	s.high = limits.y
	s.own = own
	s.value = own
	s.big_step = (limits.y - limits.x) / 24.0
	s.paint = paint
	s.tell = tell
	s.points = points
	s.changed.connect(func(v: float) -> void: studio.preview(key, null if is_equal_approx(v, own) else v))
	s.cleared.connect(func() -> void: studio.change({key: null}, title + " as it was."))
	add_child(s)
	_strips[key] = s

func first() -> Control:
	return _swatches

func hints() -> Array:
	return [["← ↑ ↓ →", "choose"], ["BACK", "its own value"]]

func refresh() -> void:
	var look := Looks.tidy(studio.look())
	var accent := Color(look["accent"]) if look["accent"] != "" else Palette.accent_of(studio.room.session)
	_swatches.show_colour("#" + accent.to_html(false).to_upper())
	_hue.own = Palette.accent_of(studio.room.session).h * 360.0
	_hue.show_value(accent.h * 360.0, look["accent"] == "")
	for key: String in _strips:
		(_strips[key] as Strip).show_value(look[key], not studio.look().has(key))
