class_name KeepLift
extends Node3D
## The lift in the well: an open platform on two racks at the west side, a gate at every storey, a panel with one button each.

signal arrived(storey: int)

const S := KeepParts.STOREY
const X := -6.62                 ## middle of the platform
const HALF := 1.28
const SPEED := 3.2
const ACCEL := 1.8
const DWELL := 2.5               ## seconds that the gate stays open when somebody else waits

var storey := 0                  ## where it stands, or where it goes
var moving := false

var _count := 0
var _cab := AnimatableBody3D.new()
var _y := 0.0
var _speed := 0.0
var _queue: Array[int] = []
var _wait := 0.0
var _gates: Array[Node3D] = []       ## at the storeys
var _gate_shapes: Array[CollisionShape3D] = []
var _gate_open: Array[float] = []
var _cab_gate := Node3D.new()
var _cab_shape: CollisionShape3D
var _buttons := Node3D.new()
var _lamps: Array[StandardMaterial3D] = []
var _call_lamps: Array[StandardMaterial3D] = []
var _dial: Label3D
var _rails := MeshInstance3D.new()
var _cables := MeshInstance3D.new()
var _weight := MeshInstance3D.new()
var _sheaves: Array[Node3D] = []
var _hum: AudioStreamPlayer3D
var _spin := 0.0

## A thing to press. The person's crosshair finds it by interact_info().
class PressButton extends StaticBody3D:
	var action: Callable
	var title := ""
	func _init() -> void:
		collision_layer = 8
		collision_mask = 0
	func interact_info() -> Dictionary:
		return {"kind": "lift", "title": title, "label": "PRESS", "reach": 2.4}
	func interact(_player: Node) -> void:
		Sfx.play_at("button", self)
		action.call()

func build(count: int, titles: Array) -> void:
	name = "Lift"
	_build_cab()
	add_child(_rails)
	add_child(_cables)
	var w := MeshKit.new()
	w.box(LevelMats.iron(true), Vector3.ZERO, Vector3(0.22, 1.5, 1.0), 0.03)
	for y: float in [-0.5, 0.0, 0.5]:
		w.box(LevelMats.hazard(0.12, true), Vector3(0, y, 0), Vector3(0.23, 0.12, 1.01), 0.0)
	_weight.mesh = w.bake()
	var c := MeshKit.new()
	for z: float in [-0.35, 0.35]:
		c.cylinder(LevelMats.rubber(), Vector3(0, 0, z), 0.018, 1.0, 5)
	_cables.mesh = c.bake()
	add_child(_weight)
	set_storeys(count, titles)
	_place()

func set_storeys(count: int, titles: Array) -> void:
	while _count < count:
		_add_stop(_count)
		_count += 1
	_build_rails()
	_label_buttons(titles)

# --- parts --------------------------------------------------------------------------------------------------------------

func _build_cab() -> void:
	_cab.name = "Cab"
	_cab.sync_to_physics = true
	_cab.collision_layer = 1
	_cab.collision_mask = 0
	_cab.set_meta("surface", "metal")
	_cab.position = Vector3(X, 0, 0)
	add_child(_cab)
	var k := MeshKit.new()
	var steel := LevelMats.steel(true)
	var iron := LevelMats.iron(true)
	var plate := LevelMats.stone("metal_plate", 0.9, Color(0.55, 0.52, 0.5), {"recolor": 0.7, "metallic_add": 0.7, "rough": 0.7, "local_space": true})
	k.block(plate, Vector3(-HALF, -0.05, -HALF), Vector3(HALF, 0.0, HALF), 0.0)
	for s: float in [-1.0, 1.0]:
		k.box(iron, Vector3(0, -0.14, s * (HALF - 0.06)), Vector3(HALF * 2.0, 0.18, 0.12), 0.02)
		k.box(iron, Vector3(s * (HALF - 0.06), -0.14, 0), Vector3(0.12, 0.18, HALF * 2.0), 0.02)
		k.box(LevelMats.hazard(0.13, true), Vector3(0, 0.002, s * (HALF - 0.07)), Vector3(HALF * 2.0, 0.006, 0.14), 0.0)
	k.box(LevelMats.hazard(0.13, true), Vector3(-HALF + 0.07, 0.003, 0), Vector3(0.14, 0.006, HALF * 2.0), 0.0)
	# Rails on three sides: posts, two bars, mesh of thin wires.
	for side: Array in [[Vector3(0, 0, -HALF + 0.04), 0.0], [Vector3(0, 0, HALF - 0.04), 0.0], [Vector3(HALF - 0.04, 0, 0), PI * 0.5]]:
		k.push(Transform3D(Basis(Vector3.UP, side[1]), side[0]))
		for x: float in [-1.2, -0.4, 0.4, 1.2]:
			k.box(steel, Vector3(x, 0.55, 0), Vector3(0.05, 1.1, 0.05), 0.008)
		k.box(LevelMats.painted(Color(0.95, 0.42, 0.08), true), Vector3(0, 1.1, 0), Vector3(2.5, 0.06, 0.07), 0.015)
		k.box(steel, Vector3(0, 0.14, 0), Vector3(2.45, 0.05, 0.04), 0.01)
		for i in 23:
			k.box(iron, Vector3(-1.16 + i * 0.105, 0.6, 0), Vector3(0.012, 0.92, 0.012), 0.0)
		k.pop()
	# A frame over the platform carries the cable and a lamp.
	for s: float in [-1.0, 1.0]:
		k.box(steel, Vector3(0.95, 1.4, s * (HALF - 0.06)), Vector3(0.12, 2.8, 0.12), 0.015)
		k.tube(steel, PackedVector3Array([Vector3(0.95, 2.1, s * (HALF - 0.06)), Vector3(0.35, 2.75, s * (HALF - 0.06))]), 0.03, 6)
	k.box(steel, Vector3(0.95, 2.76, 0), Vector3(0.18, 0.18, HALF * 2.0), 0.02)
	for s: float in [-1.0, 1.0]:
		k.box(steel, Vector3(0.3, 2.76, s * (HALF - 0.06)), Vector3(1.3, 0.1, 0.1), 0.015)
	k.box(steel, Vector3(-0.35, 2.76, 0), Vector3(0.1, 0.1, HALF * 2.0), 0.015)
	k.box(iron, Vector3(0.3, 2.73, 0), Vector3(0.5, 0.06, 1.2), 0.02)
	k.box(Mats.glow(Color("#FFE2B0"), 3.5), Vector3(0.3, 2.695, 0), Vector3(0.4, 0.01, 1.05), 0.0)
	# Console.
	k.box(iron, Vector3(1.12, 0.62, 0.55), Vector3(0.12, 1.24, 0.34), 0.02)
	k.box(LevelMats.painted(Color(0.42, 0.50, 0.50), true), Vector3(1.08, 1.45, 0.55), Vector3(0.12, 0.66, 0.5), 0.025)
	k.box(LevelMats.rubber(), Vector3(1.017, 1.7, 0.55), Vector3(0.008, 0.1, 0.4), 0.0)
	_cab.add_child(k.instance("Platform"))
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0.2, 2.45, 0)
	lamp.light_color = Color("#FFD8A6")
	lamp.light_energy = 1.4
	lamp.omni_range = 4.5
	_cab.add_child(lamp)
	KeepParts.collide_box(_cab, Vector3(0, -0.12, 0), Vector3(HALF * 2.0, 0.24, HALF * 2.0))
	for s: float in [-1.0, 1.0]:
		KeepParts.collide_box(_cab, Vector3(0, 0.75, s * (HALF - 0.03)), Vector3(HALF * 2.0, 1.5, 0.08))
	KeepParts.collide_box(_cab, Vector3(HALF - 0.03, 0.75, 0), Vector3(0.08, 1.5, HALF * 2.0))
	KeepParts.collide_box(_cab, Vector3(1.1, 0.9, 0.55), Vector3(0.18, 1.8, 0.5))
	_cab_shape = KeepParts.collide_box(_cab, Vector3(-HALF + 0.02, 0.75, 0), Vector3(0.06, 1.5, HALF * 2.0))
	_cab_shape.disabled = true
	_cab_gate.position = Vector3(-HALF + 0.03, 0, 0)
	_cab_gate.add_child(_gate_mesh(true))
	_cab.add_child(_cab_gate)
	_cab.add_child(_buttons)
	_dial = KeepSigns.label("0", "crt", 0.11, Palette.ORANGE * 2.0, false)
	_dial.position = Vector3(1.01, 1.7, 0.55)
	_dial.rotation.y = -PI * 0.5
	_cab.add_child(_dial)

## A scissor gate, folded towards one side when it opens (scale of its x axis).
static func _gate_mesh(moves: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = KeepParts.shared("lift_gate_%s" % moves, func(k: MeshKit) -> void:
		var brass := LevelMats.brass(true)
		k.push(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO))
		for i in 11:
			k.box(brass, Vector3(-1.16 + i * 0.232, 0.68, 0), Vector3(0.022, 1.3, 0.022), 0.004)
		for i in 10:
			for j in 3:
				var a := Vector3(-1.16 + i * 0.232, 0.12 + j * 0.42, 0.012)
				k.tube(brass, PackedVector3Array([a, a + Vector3(0.232, 0.42, 0)]), 0.006, 4, 0.0, false)
				k.tube(brass, PackedVector3Array([a + Vector3(0, 0.42, -0.02), a + Vector3(0.232, 0, -0.02)]), 0.006, 4, 0.0, false)
		k.box(LevelMats.iron(true), Vector3(0, 1.34, 0), Vector3(2.36, 0.05, 0.05), 0.01)
		k.pop())
	return mi

func _add_stop(i: int) -> void:
	var stop := Node3D.new()
	stop.name = "Stop%d" % i
	stop.position = Vector3(-KeepParts.WELL - 0.22, i * S, 0)
	add_child(stop)
	var gate := Node3D.new()
	gate.add_child(_gate_mesh(false))
	stop.add_child(gate)
	var body := StaticBody3D.new()
	body.collision_mask = 0
	stop.add_child(body)
	_gate_shapes.append(KeepParts.collide_box(body, Vector3(0, 0.8, 0), Vector3(0.12, 1.6, 2.5)))
	_gates.append(gate)
	_gate_open.append(0.0)
	var k := MeshKit.new()
	# A post with the call button, and a lamp over the gate.
	k.box(LevelMats.painted(Color(0.25, 0.30, 0.31)), Vector3(-0.3, 1.28, 1.52), Vector3(0.12, 0.34, 0.24), 0.02)
	k.box(LevelMats.iron(), Vector3(-0.3, 0.6, 1.52), Vector3(0.07, 1.2, 0.07), 0.01)
	k.box(LevelMats.iron(), Vector3(-0.3, 0.02, 1.52), Vector3(0.24, 0.04, 0.24), 0.01)
	stop.add_child(k.instance("Post"))
	var lamp := LevelMats.neon(Palette.ORANGE, 0.4)
	_call_lamps.append(lamp)
	var b := _button(lamp, 0.045)
	b.position = Vector3(-0.365, 1.25, 1.52)
	b.rotation.y = -PI * 0.5
	b.title = "Lift"
	b.action = call_to.bind(i)
	stop.add_child(b)
	var tag := KeepSigns.label("LIFT", "sign", 0.07, Palette.BONE)
	tag.position = Vector3(-0.364, 1.38, 1.52)
	tag.rotation.y = -PI * 0.5
	stop.add_child(tag)
	if i == 0:
		# Nobody walks under it.
		var g := MeshKit.new()
		var steel := LevelMats.steel()
		for side: Array in [[Vector3(1.57, 0, -1.5), 0.0, 2.9], [Vector3(1.57, 0, 1.5), 0.0, 2.9], [Vector3(3.02, 0, 0), PI * 0.5, 3.0]]:
			g.push(Transform3D(Basis(Vector3.UP, side[1]), side[0]))
			for q in 5:
				g.box(steel, Vector3((q - 2) * float(side[2]) * 0.25, 0.55, 0), Vector3(0.05, 1.1, 0.05), 0.008)
			g.box(LevelMats.painted(Color(0.95, 0.42, 0.08)), Vector3(0, 1.1, 0), Vector3(float(side[2]) + 0.06, 0.06, 0.07), 0.015)
			g.box(steel, Vector3(0, 0.55, 0), Vector3(float(side[2]), 0.035, 0.035), 0.008)
			g.pop()
			KeepParts.collide_box(body, side[0] + Vector3(0, 0.8, 0), Vector3(side[2], 1.6, 0.08), Basis(Vector3.UP, side[1]))
		stop.add_child(g.instance("Fence"))

func _button(lamp: Material, radius: float) -> PressButton:
	var b := PressButton.new()
	var k := MeshKit.new()
	k.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO))
	k.lathe(LevelMats.brass(true), PackedVector2Array([Vector2(radius * 1.35, -0.01), Vector2(radius * 1.35, 0.008), Vector2(radius * 1.05, 0.012)]), 16)
	k.lathe(lamp, PackedVector2Array([Vector2(radius, 0.0), Vector2(radius, 0.02), Vector2(radius * 0.8, 0.026), Vector2(0, 0.028)]), 16)
	k.pop()
	b.add_child(k.instance("Cap"))
	KeepParts.collide_box(b, Vector3.ZERO, Vector3(radius * 3.0, radius * 2.6, 0.06))
	return b

## One button for each storey, in up to three columns on the console.
func _label_buttons(titles: Array) -> void:
	for c in _buttons.get_children():
		c.queue_free()
	_lamps.clear()
	var cols := clampi(ceili(_count / 5.0), 1, 3)
	var per := ceili(float(_count) / cols)
	var gap := minf(0.48 / per, 0.13)
	for i in _count:
		var lamp := LevelMats.neon(Palette.ORANGE, 0.3)
		_lamps.append(lamp)
		var b := _button(lamp, minf(gap * 0.3, 0.032))
		var col := int(float(i) / per)
		b.position = Vector3(1.018, 1.19 + (i % per) * gap, 0.55 + (col - (cols - 1) * 0.5) * 0.15 - (0.1 if cols == 1 else 0.0))
		b.rotation.y = -PI * 0.5
		b.title = "Floor %d · %s" % [i, titles[i] if i < titles.size() else ""]
		b.action = go_to.bind(i)
		_buttons.add_child(b)
		var tag := KeepSigns.label(str(i) if cols > 1 else "%d  %s" % [i, KeepSigns.clean(str(titles[i]) if i < titles.size() else "", 14).to_upper()], "sign", minf(gap * 0.62, 0.055), Palette.BONE, true, 0.26 if cols == 1 else 0.08)
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		tag.position = b.position + Vector3(0.0, 0, 0.05)
		tag.rotation.y = -PI * 0.5
		_buttons.add_child(tag)
	_light_buttons()

func _build_rails() -> void:
	var top := _count * S + 3.6
	var k := MeshKit.new()
	var steel := LevelMats.steel()
	var iron := LevelMats.iron()
	for s: float in [-1.0, 1.0]:
		var z := s * (HALF + 0.12)
		k.block(steel, Vector3(X + 0.86, -0.4, z - 0.07), Vector3(X + 1.04, top, z + 0.07), 0.012)
		k.block(iron, Vector3(X + 0.91, -0.4, z - 0.085), Vector3(X + 0.99, top, z + 0.085), 0.0)
		for i in _count + 1:
			var y := i * S - 0.3
			if i == 0:
				continue
			k.tube(steel, PackedVector3Array([Vector3(X + 0.95, y, z), Vector3(-KeepParts.WELL + 0.02, y, z + s * 0.3)]), 0.035, 6)
			k.box(iron, Vector3(-KeepParts.WELL + 0.03, y, z + s * 0.3), Vector3(0.06, 0.3, 0.3), 0.015)
	# Winding gear on top.
	k.box(iron, Vector3(X + 0.6, top, 0), Vector3(1.6, 0.24, 3.4), 0.03)
	k.box(iron, Vector3(-KeepParts.WELL + 0.3, top, 0), Vector3(0.9, 0.18, 3.0), 0.03)
	_rails.mesh = k.bake()
	for n in _sheaves:
		n.queue_free()
	_sheaves.clear()
	for z: float in [-0.35, 0.35]:
		var w := MeshKit.new()
		w.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO))
		w.lathe(LevelMats.brass(true), PackedVector2Array([Vector2(0.1, -0.06), Vector2(0.42, -0.06), Vector2(0.42, -0.03), Vector2(0.38, 0.0), Vector2(0.42, 0.03), Vector2(0.42, 0.06), Vector2(0.1, 0.06), Vector2(0.1, -0.06)]), 28)
		w.pop()
		for i in 5:
			w.push(Transform3D(Basis(Vector3.BACK, TAU * i / 5.0), Vector3.ZERO))
			w.box(LevelMats.iron(true), Vector3(0.2, 0, 0), Vector3(0.36, 0.06, 0.05), 0.0)
			w.pop()
		var n := w.instance("Sheave")
		n.position = Vector3(X + 0.95, top + 0.5, z)
		add_child(n)
		_sheaves.append(n)

func _place() -> void:
	var top := _count * S + 4.0
	_cables.position = Vector3(X + 0.95, _y + 2.8, 0)
	_cables.scale.y = maxf(top - _y - 2.8, 0.1)
	_weight.position = Vector3(X + 1.62, top - 2.2 - _y * (top - 4.5) / maxf((_count - 1) * S, 1.0), 0)

# --- going ----------------------------------------------------------------------------------------------------------------

## The button at a storey.
func call_to(i: int) -> void:
	go_to(i)

## Sends the platform to a storey, now or after the trip it is on.
func go_to(i: int) -> void:
	i = clampi(i, 0, _count - 1)
	if (i == storey and not moving) or _queue.has(i):
		return
	_queue.append(i)
	_light_buttons()

## Puts it there at once, for a camera or a rescue.
func jump_to(i: int) -> void:
	storey = clampi(i, 0, _count - 1)
	moving = false
	_speed = 0.0
	_queue.clear()
	_y = storey * S
	_cab.position.y = _y
	_place()
	_light_buttons()

func platform() -> AnimatableBody3D:
	return _cab

func height() -> float:
	return _y

func _light_buttons() -> void:
	for i in _lamps.size():
		_lamps[i].emission_energy_multiplier = Mats.energy(4.5 if _queue.has(i) or (moving and storey == i) else (1.6 if storey == i else 0.35))
	for i in _call_lamps.size():
		_call_lamps[i].emission_energy_multiplier = Mats.energy(4.5 if _queue.has(i) or (moving and storey == i) else 0.6)

func _physics_process(delta: float) -> void:
	var shut := true
	_wait = maxf(_wait - delta, 0.0)
	for i in _count:
		var want := 1.0 if not moving and i == storey and (_queue.is_empty() or _wait > 0.0) else 0.0
		if _gate_open[i] != want:
			_gate_open[i] = move_toward(_gate_open[i], want, delta / 0.6)
			_gates[i].scale.z = lerpf(1.0, 0.12, _gate_open[i])
			_gates[i].position.z = -1.05 * _gate_open[i]
			_gate_shapes[i].disabled = _gate_open[i] > 0.6
		if _gate_open[i] > 0.0:
			shut = false
	var here := _gate_open[storey] if storey < _gate_open.size() else 0.0
	_cab_gate.scale.z = lerpf(1.0, 0.12, here)
	_cab_gate.position.z = -1.05 * here
	_cab_shape.disabled = here > 0.6
	if moving:
		_travel(delta)
	elif not _queue.is_empty() and shut:
		storey = _queue.pop_front()
		moving = true
		Sfx.play_at("lift_start", _cab)
		_hum = Sfx.play_at("lift_loop", _cab, -6.0, true)
		_light_buttons()

func _travel(delta: float) -> void:
	var goal := storey * S
	var left := goal - _y
	# Fast enough to stop in time, never faster than SPEED.
	var limit := minf(SPEED, sqrt(2.0 * ACCEL * absf(left)) + 0.04)
	_speed = minf(move_toward(_speed, SPEED, ACCEL * delta), limit)
	var step := minf(_speed * delta, absf(left))
	_y += signf(left) * step
	_spin += signf(left) * step / 0.4
	for n in _sheaves:
		n.rotation.z = _spin
	if absf(goal - _y) < 0.002:
		_y = goal
		moving = false
		_speed = 0.0
		_wait = DWELL
		Sfx.play_at("lift_stop", _cab)
		Sfx.stop(_hum, 0.3)
		_light_buttons()
		arrived.emit(storey)
	_cab.position.y = _y
	_dial.text = str(roundi(_y / S)) if not moving else ("%d UP" if left > 0.0 else "%d DOWN") % roundi(_y / S)
	_place()
