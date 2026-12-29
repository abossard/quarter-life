extends Workstation
## Desk, tray with a keyboard, chair, tube and telephone, with the measures of the real station.

var hands := Marker3D.new()

var _chair: Node3D

func set_occupied(on: bool, seconds := 0.45) -> void:
	var to := Transform3D(Basis(Vector3.UP, PI if on else PI - 0.8), seat.position + Vector3(0, 0, 0.03) if on else Vector3(-0.1, 0, 1.02))
	create_tween().tween_property(_chair, "transform", to, seconds)

func setup(window: Dictionary, room_accent: Color) -> void:
	window_id = window.get("id", "")
	accent = room_accent
	seat.position = Vector3(0, 0, 0.44)
	hands.position = Vector3(0, 0.76, 0.09)
	add_child(hands)
	phone = preload("mock_phone.gd").new()
	screen = TerminalScreen.new()
	add_child(phone)
	add_child(screen)
	phone.transform = Transform3D(Basis(Vector3.UP, -0.42), Vector3(0.67, 0.78, -0.27))
	screen.position = Vector3(0, 1.08, -0.38)
	var desk := Props.make("metal_office_desk")
	desk.position = Vector3(0, 0, -0.478)
	desk.scale.y = 0.99
	add_child(desk)
	_chair = Props.make("greenchair_01")
	_chair.position = seat.position + Vector3(0, 0, 0.03)
	_chair.rotation.y = PI
	add_child(_chair)
	var tube := Props.make("television_01")
	tube.position = Vector3(0, 0.785, -0.52)
	add_child(tube)
	_box(Vector3(0.52, 0.02, 0.24), Vector3(0, 0.723, 0.08), Mats.plain(Color("#4A3524"), 0.6))
	_box(Vector3(0.44, 0.022, 0.15), Vector3(0, 0.743, 0.09), Mats.plain(Color("#B9B09A"), 0.5))
	for row in 4:
		for k in 12:
			_box(Vector3(0.028, 0.008, 0.028), Vector3((k - 5.5) * 0.034, 0.756, 0.039 + row * 0.034), Mats.plain(Color("#E3DCC8") if k % 11 else Color("#8A8478"), 0.5))
	var glow := OmniLight3D.new()
	glow.light_color = Color("#8CF0A8")
	glow.light_energy = 0.5
	glow.omni_range = 1.8
	glow.position = Vector3(0, 1.05, -0.1)
	add_child(glow)

func _box(size: Vector3, at: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = m
	mi.position = at
	add_child(mi)
