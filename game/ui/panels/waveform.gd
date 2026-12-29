extends Control
## The voice as it is recorded: bars that run to the left, and a level meter.

const Glass := preload("res://ui/glass.gd")
const Recorder := preload("res://player/voice_recorder.gd")

var recorder: Recorder
var frozen := false       ## the recording is over; the bars wait for the transcript

var _time := 0.0

func _process(delta: float) -> void:
	_time += delta
	queue_redraw()

func _draw() -> void:
	draw_style_box(Glass.box(Glass.WELL, Glass.FAINT, 9, 1), Rect2(Vector2.ZERO, size))
	if recorder == null:
		return
	var meter := 26.0
	var area := Rect2(14, 10, size.x - 28 - meter - 14, size.y - 20)
	var mid := area.get_center().y
	draw_line(Vector2(area.position.x, mid), Vector2(area.end.x, mid), Glass.FAINT, 1.0)
	var bars := recorder.bars
	var step := area.size.x / bars.size()
	for i in bars.size():
		var x := area.position.x + (i + 0.5) * step
		var h := maxf(bars[i] * area.size.y * 0.5, 1.0)
		var c := Glass.ORANGE.lerp(Glass.RED, clampf((bars[i] - 0.82) * 5.0, 0.0, 1.0))
		var a := 0.35 + 0.65 * float(i) / bars.size()
		if frozen:
			# A light runs over the bars while the engine listens to them.
			var run := fposmod(_time * 1.3, 1.4) - 0.2
			a = 0.28 + 0.72 * exp(-pow((float(i) / bars.size() - run) / 0.09, 2.0))
		draw_rect(Rect2(x - step * 0.33, mid - h, maxf(step * 0.66, 1.0), h * 2.0), Glass.fade(c, a))
	var m := Rect2(size.x - 14 - meter, 10, meter, area.size.y)
	const CELLS := 12
	for i in CELLS:
		var on := recorder.level * CELLS > i and not frozen
		var c := Glass.RED if i >= CELLS - 2 else Glass.ORANGE
		var ch := m.size.y / CELLS
		draw_rect(Rect2(m.position.x, m.end.y - (i + 1) * ch + 2, m.size.x, ch - 3), c if on else Glass.fade(c, 0.16))
