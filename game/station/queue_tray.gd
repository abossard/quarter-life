class_name QueueTray
extends PaperPile
## The in-tray of an agent: a sheet for each prompt that waits its turn, and the number on the card in front. Empty when nothing waits.
## Origin: underside, middle.

const SHEET := Vector2(0.206, 0.277)
const MOST := 8

var _card: Label3D

func _init() -> void:
	super()
	body.add_child(StationKit.make("queue_tray"))
	var places: Array[Transform3D] = []
	for i in MOST:
		# Not a ruler's edge, but tidy.
		var yaw: float = [0.0, 0.035, -0.02, 0.05, -0.045, 0.015, -0.03, 0.04][i]
		places.append(Transform3D(Basis(Vector3.UP, yaw), Vector3(0.003 * (i % 3 - 1), 0.0095 + 0.0044 * i, 0.003 * ((i + 1) % 3 - 1))))
	lay_out(StationKit.slab(SHEET, 0.0040, StationKit.paper("order")), places)
	_card = StationKit.label(StationKit.SIGN, 40, Color("#2A1A0C"), 0.0125)
	_card.position = Vector3(-0.086, 0.0155, 0.1675)
	body.add_child(_card)

func set_count(n: int) -> void:
	super(n)
	_card.text = "%d WAIT" % count if count > 1 else ("1 WAITS" if count == 1 else "IN")
	StationKit.fit(_card, 0.040, 0.0105)
