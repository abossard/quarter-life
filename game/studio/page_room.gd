extends VBoxContainer
## Page 1: the eight kinds of rooms, as slides on an arc. Left and right turn them; Enter builds.

const Glass := preload("res://ui/glass.gd")
const Arc := preload("res://studio/arc.gd")
const THEMES := {
	"great_hall": ["GREAT HALL", "Fire, banners and a long table. Desks along the walls."],
	"alchemy_lab": ["ALCHEMY LAB", "Copper, glass and things that bubble. Mostly on purpose."],
	"reactor_crypt": ["REACTOR CRYPT", "A blue light under old stone. It has been stable for days."],
	"archive": ["ARCHIVE", "Every book that nobody returned, and a clock behind them."],
	"signals_room": ["SIGNALS ROOM", "Maps, wires and teleprinters. Somebody is always calling."],
	"foundry": ["FOUNDRY", "Molten metal, a crane and tea breaks at fixed times."],
	"observatory": ["OBSERVATORY", "A telescope, brass planets and the night above."],
	"glasshouse": ["GLASSHOUSE", "Palms, warm air and water that runs somewhere."],
}

var studio: Studio
var panel: Node
var _arc := Arc.new()
var _name: Label
var _words: Label
var _build := Button.new()
var _own := Button.new()
var _started := false

func _init() -> void:
	add_theme_constant_override("separation", 12)
	alignment = BoxContainer.ALIGNMENT_BEGIN

func _ready() -> void:
	_arc.pictures = Palette.THEMES
	_arc.custom_minimum_size = Vector2(0, 330)
	_arc.size_flags_vertical = SIZE_EXPAND_FILL
	_arc.moved.connect(_on_moved)
	_arc.chosen.connect(_take)
	add_child(_arc)
	_name = Glass.label("", panel.size_of(40), Glass.ORANGE, Glass.wide(Glass.CINZEL, 2, 700))
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_name)
	_words = Glass.label("", panel.size_of(24), Glass.PALE)
	_words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_words.custom_minimum_size.y = panel.size_of(62)
	add_child(_words)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	add_child(row)
	for b: Button in [_build, _own]:
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", panel.size_of(26))
		row.add_child(b)
	_build.size_flags_stretch_ratio = 1.6
	_build.pressed.connect(_take)
	_own.text = "AS IT WAS"
	_own.pressed.connect(func() -> void: studio.change({"theme": null}, "The room has its own walls again."))

func first() -> Control:
	return _arc

func hints() -> Array:
	return [["← →", "look around"], ["ENTER", "build it"]]

func refresh() -> void:
	_arc.now = studio.room.theme
	_arc.accent = studio.room.accent
	if not _started:
		_started = true
		_arc.show_picture(studio.room.theme)
	_on_moved()

func _on_moved() -> void:
	var t := _arc.picture()
	var saved: String = Looks.of(studio.room.session)["theme"]
	var goal := saved if saved != "" else studio.room.own_theme
	_name.text = THEMES[t][0]
	_words.text = THEMES[t][1]
	_build.disabled = t == goal
	_build.text = ("YOU ARE IN IT" if not studio.room.is_restyling() else "BEING BUILT") if t == goal else "BUILD THIS ROOM"
	_own.disabled = saved == "" or saved == studio.room.own_theme
	_arc.queue_redraw()

func _take() -> void:
	if not _build.disabled:
		Sfx.play("ui_approve")
		studio.change({"theme": _arc.picture()}, "The room is being built around everybody. Please remain seated.")
