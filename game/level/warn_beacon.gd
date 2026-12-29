class_name WarnBeacon
extends Node3D
## An amber lamp that turns: something heavy is about to move.

var _spot := SpotLight3D.new()
var _head := Node3D.new()

func _init() -> void:
	var k := MeshKit.new()
	k.cylinder(LevelMats.iron(), Vector3(0, -0.12, 0), 0.12, 0.06, 16, 0.01)
	k.lathe(Mats.glow(Palette.AMBER, 4.0), PackedVector2Array([Vector2(0.09, -0.06), Vector2(0.09, 0.05), Vector2(0.06, 0.1), Vector2(0, 0.115)]), 16)
	add_child(k.instance("Lamp"))
	_spot.light_color = Palette.AMBER
	_spot.light_energy = 9.0
	_spot.spot_range = 9.0
	_spot.spot_angle = 34.0
	_spot.light_volumetric_fog_energy = 3.0
	_spot.rotation.x = -0.35
	_head.add_child(_spot)
	add_child(_head)

func _process(delta: float) -> void:
	_head.rotation.y += delta * 5.0
