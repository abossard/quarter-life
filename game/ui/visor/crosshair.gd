extends "res://ui/visor/mark.gd"
## A dot and a quarter of a ring. The ring closes when there is something to do, takes the colour of the person's
## state, opens with movement, and fills while a key must be held.

var hold := 0.0            ## 0 to 1, how long a hold key has been held
var hold_color := Glass.RED
var mic := -1.0            ## microphone level, or -1 when it is off

var _sweep := 0.25
var _radius := 11.0
var _color := Glass.ORANGE
var _spin := 0.0
var _hit := 0.0

func strike() -> void:
	_hit = 1.0

func _process(delta: float) -> void:
	var t: Dictionary = hud.target
	var on: bool = t["kind"] != ""
	var speed := 0.0
	if hud.player:
		speed = Vector2(hud.player.velocity.x, hud.player.velocity.z).length() / Player.SPRINT
	var k := 1.0 - exp(-14.0 * delta)
	_sweep = lerpf(_sweep, 1.0 if on or mic >= 0.0 else 0.25, k)
	var want := 17.0 if on else 11.0 + 7.0 * clampf(speed, 0.0, 1.0)
	if mic >= 0.0:
		want = 26.0 + mic * 16.0
	_radius = lerpf(_radius, want + _hit * 10.0, 1.0 - exp(-22.0 * delta))
	_hit = move_toward(_hit, 0.0, delta * 5.0)
	var c := Glass.ORANGE
	if on:
		var agent := Words.own(t.get("window", "")) if t.get("window", "") != "" else {}
		if not agent.is_empty() and agent.get("state", "working") != "working":
			c = Glass.state_color(Glass.shown_state(agent))
	if mic >= 0.0:
		c = Glass.RED.lerp(Glass.ORANGE, 0.25)
	_color = _color.lerp(c, k)
	_spin = lerpf(_spin, 0.0 if on else -PI / 2, k)
	queue_redraw()

func _draw() -> void:
	var c := size / 2.0
	var shade := Color(0, 0, 0, 0.62)
	draw_circle(c, 3.6, shade, true, -1.0, true)
	draw_circle(c, 1.9, _color, true, -1.0, true)
	var from := _spin
	draw_arc(c, _radius, from, from + TAU * _sweep, 48, shade, 5.4, true)
	draw_arc(c, _radius, from, from + TAU * _sweep, 48, Glass.fade(_color, 0.92), 2.2, true)
	for i in 3:
		var a := from + TAU * (0.375 + 0.25 * i)
		var d := Vector2.from_angle(a)
		var gone := clampf((_sweep - 0.25) / 0.5, 0.0, 1.0)
		if gone < 1.0:
			draw_line(c + d * (_radius - 2.0), c + d * (_radius + 5.0), Color(shade, shade.a * (1.0 - gone)), 4.6, true)
			draw_line(c + d * (_radius - 1.0), c + d * (_radius + 4.0), Glass.fade(_color, 0.75 * (1.0 - gone)), 2.0, true)
	if hold > 0.0:
		draw_arc(c, _radius + 9.0, -PI / 2, -PI / 2 + TAU * hold, 48, shade, 8.0, true)
		draw_arc(c, _radius + 9.0, -PI / 2, -PI / 2 + TAU * hold, 48, hold_color, 5.0, true)
