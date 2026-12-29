class_name DeskThing
extends Node3D
## Something that TUIOS puts on a desk and takes away again: letters, a candle, a rope. Its parts hang below `body`, which does
## the coming and going, so that a station that unfolds can still move the thing as a whole.

## Its parts start to move, or it comes or goes: a mesh made of them is not true any more.
signal stirred()

const AWAY := 0.001

var body := Node3D.new()
var shown := false
var still := true          ## no show: this was so before the person came

var _here := 0.0
var _coming: Tween

func _init() -> void:
	body.visible = false
	add_child(body)

func reveal(on: bool) -> void:
	if on == shown:
		return
	shown = on
	stirred.emit()
	if _coming:
		_coming.kill()
	if not moves():
		_arrive(1.0 if on else 0.0)
		return
	_coming = create_tween()
	var step := _coming.tween_method(_arrive, _here, 1.0 if on else 0.0, 0.45 if on else 0.3)
	step.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT if on else Tween.EASE_IN)

func moves() -> bool:
	return not still and is_inside_tree()

## 0 away … 1 there, a little over 1 on the way.
func _arrive(t: float) -> void:
	_here = t
	body.visible = t > AWAY
	body.scale = Vector3.ONE * maxf(t, AWAY)

func _sound(id: String, db := 0.0) -> void:
	if moves():
		Sfx.play_at(id, self, db)
