extends Control
## What an agent answered, beside your view. You can go on walking while you read. The wheel and Page Up/Down scroll it.

signal closed()

const Glass := preload("res://ui/glass.gd")
const Words := preload("res://ui/words.gd")
const KeyButton := preload("res://ui/panels/key_button.gd")

const WIDTH := 640.0

var window := ""
var most_y := INF            ## what lies below it starts here
var aside := false           ## something else has the stage; it comes back afterwards

var _panel: PanelContainer
var _title: Label
var _question: Label
var _body := RichTextLabel.new()
var _keys := HFlowContainer.new()
var _slide := 0.0
var _floor := 0.0
var _open := false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = Glass.theme()
	_panel = Glass.panel(22)
	add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_panel.add_child(box)
	_title = Glass.label("", 30, Glass.ORANGE, Glass.RAJ_BOLD)
	_title.clip_text = true
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	box.add_child(_title)
	_question = Glass.label("", 21, Glass.DIM)
	_question.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_question.max_lines_visible = 2
	_question.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	box.add_child(_question)
	_body.bbcode_enabled = false
	_body.selection_enabled = false
	_body.focus_mode = Control.FOCUS_NONE
	_body.fit_content = false
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_font_size_override("normal_font_size", 24)
	box.add_child(_body)
	_keys.add_theme_constant_override("h_separation", 14)
	box.add_child(_keys)
	visible = false

func is_open() -> bool:
	return _open

func show_answer(from: String, answer: Dictionary) -> void:
	window = from
	_open = true
	visible = true
	_title.text = "%s ANSWERS" % Words.both_names(from).to_upper()
	var q := Glass.one_line(str(answer.get("question", "")))
	_question.text = "You: " + q
	_question.visible = q != "" and not _short()
	write(_body, str(answer.get("text", "")))
	_body.scroll_to_line(0)
	for c in _keys.get_children():
		c.queue_free()
	_keys.add_child(KeyButton.create(Glass.key_name("listen"), "HEAR AGAIN", Callable()))
	_keys.add_child(KeyButton.create(Glass.key_name("type"), "REPLY", Callable()))
	if not _short():
		_keys.add_child(KeyButton.create("WHEEL", "SCROLL", Callable(), Glass.DIM))
	_keys.add_child(KeyButton.create("ESC", "CLOSE", close, Glass.DIM))

func close() -> void:
	if _open:
		_open = false
		Sfx.play("ui_close")
		closed.emit()

## With large text there is only room for what matters most.
func _short() -> bool:
	return size.y < 620.0

func scroll(steps: float) -> void:
	var bar := _body.get_v_scroll_bar()
	bar.value = clampf(bar.value + steps * 64.0, bar.min_value, bar.max_value)

func page(direction: float) -> void:
	scroll(direction * _body.size.y / 64.0 * 0.85)

func _process(delta: float) -> void:
	var low := minf(most_y, size.y * 0.77)
	_floor = low if _slide <= 0.0 else lerpf(_floor, low, 1.0 - exp(-14.0 * delta))
	_slide = move_toward(_slide, 1.0 if _open and not aside else 0.0, delta * 4.5)
	visible = _slide > 0.0
	if not visible:
		return
	# At least three lines of the answer show, however little room there is.
	_body.custom_minimum_size.y = minf(_body.get_content_height(), 100.0)
	var others := _panel.get_combined_minimum_size().y - _body.custom_minimum_size.y
	var most := maxf(_floor - (8.0 if _short() else size.y * 0.17), 190.0)
	var h := clampf(_body.get_content_height() + others, 150.0, most)
	_panel.size = Vector2(minf(WIDTH, size.x - 60.0), h)
	var w := _panel.size.x   # the keys may need more
	var off := (1.0 - smoothstep(0.0, 1.0, _slide)) * (w + 60.0)
	_panel.position = Vector2(size.x - w - 40.0 + off, maxf(minf(size.y * 0.17, _floor - _panel.size.y), 8.0)).round()

## Puts text into a label with a light touch of its markdown: headings, bold, code. Built from plain pieces:
## the text is never parsed as BBCode, and links stay text.
static func write(to: RichTextLabel, s: String) -> void:
	to.clear()
	var code := false
	var first := true
	for raw in s.replace("\r", "").split("\n"):
		var line := raw
		if line.strip_edges().begins_with("```"):
			code = not code
			continue
		if not first:
			to.add_text("\n")
		first = false
		if code:
			to.push_font(Glass.MONO, 18)
			to.push_color(Color("#FFD08A"))
			to.add_text("  " + line)
			to.pop()
			to.pop()
			continue
		var head := line.lstrip("#")
		if head != line and head.begins_with(" ") and line.length() - head.length() <= 6:
			to.push_font(Glass.RAJ_BOLD, 28)
			to.push_color(Glass.ORANGE)
			to.add_text(head.strip_edges())
			to.pop()
			to.pop()
			continue
		var bare := line.strip_edges(true, false)
		if bare.begins_with("- ") or bare.begins_with("* "):
			to.push_color(Glass.ORANGE)
			to.add_text(line.left(line.length() - bare.length()) + "•  ")
			to.pop()
			line = bare.substr(2)
		_spans(to, line)

static func _spans(to: RichTextLabel, line: String) -> void:
	var parts := line.split("`")
	for i in parts.size():
		# An odd piece is code, unless its closing mark is missing.
		if i % 2 == 1 and i < parts.size() - 1:
			to.push_font(Glass.MONO, 19)
			to.push_color(Color("#FFD08A"))
			to.add_text(parts[i])
			to.pop()
			to.pop()
			continue
		var bits := ("`" + parts[i] if i % 2 == 1 else parts[i]).split("**")
		for k in bits.size():
			if k % 2 == 1 and k < bits.size() - 1:
				to.push_font(Glass.RAJ_BOLD, 24)
				to.add_text(bits[k])
				to.pop()
			else:
				to.add_text(("**" if k % 2 == 1 else "") + bits[k])
