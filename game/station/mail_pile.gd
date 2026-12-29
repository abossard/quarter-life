class_name MailPile
extends PaperPile
## Letters that nobody has read yet. Origin: on the desk, middle of the pile.

const LETTER := Vector2(0.152, 0.104)

func _init() -> void:
	super()
	var places: Array[Transform3D] = []
	for i in 6:
		var yaw: float = [0.10, -0.16, 0.24, -0.04, -0.30, 0.14][i]
		places.append(Transform3D(Basis(Vector3.UP, yaw), Vector3([0.0, 0.010, -0.008, 0.012, -0.004, 0.006][i], 0.0004 + 0.0046 * i, [0.0, -0.006, 0.005, 0.004, -0.004, 0.002][i])))
	lay_out(StationKit.slab(LETTER, 0.0040, StationKit.paper("envelope")), places)
	reveal(true)
