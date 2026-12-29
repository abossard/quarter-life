class_name NightLight
extends Node3D
## A rubber duck that glows in its socket by the door as long as everybody in the room sleeps. Somebody has to keep watch.

var _skin: StandardMaterial3D
var _lamp: OmniLight3D

func _ready() -> void:
	name = "NightLight"
	var b := MeshBatch.new()
	b.box(Mats.plain(Color("#D9D2C2"), 0.5), Vector3(0, 0, 0.01), Vector3(0.11, 0.15, 0.02), 0.008)
	b.box(Mats.plain(Color("#D9D2C2"), 0.5), Vector3(0, -0.04, 0.06), Vector3(0.08, 0.02, 0.1), 0.006)
	b.commit(self, "Socket", false)
	var duck := RoomKit.put(self, "rubber_duck_toy", Vector3(0, -0.03, 0.065), 0.0, "", 0.42)
	for mi: MeshInstance3D in duck.find_children("*", "MeshInstance3D", true, false):
		_skin = (mi.get_active_material(0) as StandardMaterial3D).duplicate()
		_skin.emission_enabled = true
		_skin.emission_texture = _skin.albedo_texture
		_skin.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		_skin.emission = Color("#FFD08A")
		mi.material_override = _skin
	_lamp = RoomKit.omni(self, Vector3(0, 0.05, 0.26), Color("#FFB45E"), 0.0, 3.4)
	glow(0.0)

## 0 off … 1 on.
func glow(level: float) -> void:
	_skin.emission_energy_multiplier = Mats.energy(2.4 * level)
	_lamp.light_energy = 0.9 * level
	_lamp.visible = level > 0.0
