class_name Wheelchair
extends Node3D
## An active wheelchair under a Character. It stands on the floor below the hips and faces -Z. Its wheels turn by the way
## that they are moved, each for itself, and the castors trail behind; so it is right however the person is moved.

const MODEL := "res://characters/wheelchair/wheelchair.glb"
const HUB := Vector3(0.268, 0.303, 0.0)      ## of the wheel at +X, as in tools/characters/models.py
const TYRE := 0.305
const RIM := 0.262                           ## the push rim, and how far it is outside of the hub
const RIM_OUT := 0.037
const CAMBER := 0.052                        ## radians: the wheels stand closer at the top
const CASTOR := Vector3(0.222, 0.0, -0.290)
const ROLLER := 0.060
const ROLLER_AT := Vector3(0.0, 0.060, 0.038)
const SEAT := 0.485                          ## top of the cushion
const PLATE := Vector3(0.0, 0.104, -0.465)   ## where the feet stand
const CUP := Vector3(0.244, 0.480, -0.315)   ## middle of a mug in the holder
const FRAMES: Array[String] = ["#8E2F2B", "#2C5E8C", "#C9CDD0", "#26282B", "#3F7F6A", "#D08A2E", "#6B4A8F"]

var turned := {-1: 0.0, 1: 0.0}              ## way that the rubber of each wheel has gone, forward, in metres; key: side of X

var _wheels := {}                            ## side -> [holder, wheel]
var _castors: Array[Array] = []              ## holder, roller, angle, way
var _last := Transform3D.IDENTITY
var _known := false
var _desk_chair: Array[Node] = []

func _init(owner_id := "") -> void:
	name = "Wheelchair"
	var paint := Color(FRAMES[Palette.hash_of("frame " + owner_id) % FRAMES.size()])
	add_child(WearKit.part(MODEL, "Body", paint))
	for side: int in [-1, 1]:
		var hub := Node3D.new()
		hub.name = "Hub%d" % (side + 1)
		hub.transform = Transform3D(Basis(Vector3.BACK, side * CAMBER) * Basis(Vector3.UP, 0.0 if side > 0 else PI), Vector3(HUB.x * side, HUB.y, HUB.z))
		add_child(hub)
		var wheel := WearKit.part(MODEL, "Wheel", paint)
		hub.add_child(wheel)
		_wheels[side] = [hub, wheel]
		var fork := Node3D.new()
		fork.position = Vector3(CASTOR.x * side, 0, CASTOR.z)
		add_child(fork)
		fork.add_child(WearKit.part(MODEL, "Castor", paint))
		var roller := WearKit.part(MODEL, "Roller", paint)
		roller.position = ROLLER_AT
		fork.add_child(roller)
		_castors.append([fork, roller, 0.0, 0.0])

## A spot on a push rim, in the space of the chair. angle: 0 on top, forward of it positive. out: away from the wheel.
func rim_at(side: int, angle: float, out := 0.0) -> Vector3:
	var hub: Transform3D = (_wheels[side][0] as Node3D).transform
	var r := RIM + out * 0.5
	return Vector3(hub.origin.x, hub.origin.y, 0) + Basis(Vector3.BACK, side * CAMBER) * Vector3(side * (RIM_OUT + out), cos(angle) * r, -sin(angle) * r)

## Turns the wheels by the way since the last frame.
func advance() -> void:
	var now := global_transform.orthonormalized()
	if not _known or now.origin.distance_to(_last.origin) > 0.6:
		_known = true
		_last = now
		return
	var step := _last.affine_inverse() * now
	_last = now
	var yaw := step.basis.get_euler().y
	var ahead := -step.origin.z
	if absf(ahead) + absf(step.origin.x) + absf(yaw) < 0.00001:
		return
	for side: int in _wheels:
		# Turning left (positive yaw) takes the right wheel, at +X, forward.
		var way := ahead + yaw * HUB.x * side
		turned[side] += way
		var a := fposmod(turned[side] / TYRE, TAU)
		(_wheels[side][1] as Node3D).rotation.x = -a * side
	for c in _castors:
		var fork := c[0] as Node3D
		var at := fork.position
		var move := Vector3(step.origin.x + yaw * at.z, 0, step.origin.z - yaw * at.x)
		var way := move.length()
		if way < 0.00002:
			continue
		# It swings round until it trails.
		c[2] = lerp_angle(c[2], atan2(-move.x, -move.z), 1.0 - exp(-way * 14.0))
		fork.rotation.y = c[2]
		c[3] = fposmod(c[3] + way * cos(angle_difference(c[2], atan2(-move.x, -move.z))) / ROLLER, TAU)
		(c[1] as Node3D).rotation.x = -c[3]

## The chair of the desk makes room for this one, or comes back.
func replace_desk_chair(station: Node3D, away: bool) -> void:
	if away and _desk_chair.is_empty() and is_instance_valid(station):
		var body := station.find_child("Chair", true, false) as StaticBody3D
		if body == null:
			return
		for n in body.get_parent().get_children():
			if n is Node3D and (n as Node3D).visible:
				_desk_chair.append(n)
	for n in _desk_chair:
		if is_instance_valid(n):
			(n as Node3D).visible = not away
			for s in n.find_children("*", "CollisionShape3D", true, false):
				(s as CollisionShape3D).set_deferred(&"disabled", away)
	if not away:
		_desk_chair.clear()
