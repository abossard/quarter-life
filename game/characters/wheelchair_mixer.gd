class_name WheelchairMixer
extends BodyMixer
## Plays the same clips for someone who stays seated: what is made for people who stand goes to the upper half of the body,
## over a quiet sitting pose. The rest of the character module need not know.

const REST := &"sit_breathe"

var _sits := &""

func play(id: StringName, fade := 0.4, rate := 1.0, from := 0.0) -> float:
	var name := String(id)
	if name.begins_with("sit_") or name.begins_with("chair_"):
		upper_off(fade)
		_sits = id
		return super(id, fade, rate, from)
	if _sits != REST:
		_sits = REST
		super(REST, fade, 1.0, randf_range(0.0, 5.0))
	base_clip = id
	if id == &"walk":
		upper_off(fade)
		return length(id)
	return upper(id, fade, rate, from)

## Steps have no rhythm here.
func set_rate(rate: float) -> void:
	if base_clip != &"walk":
		super(rate)
