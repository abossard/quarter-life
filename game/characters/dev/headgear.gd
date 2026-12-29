extends "dev_stage.gd"
## Every piece of headgear on every head that takes one: a choir with a row for each piece, six people at a time.
## Shots: on_1 … on_4 from the front, off_1 … from the side.

const PER := 6
const PAINT: Array[String] = ["#D97757", "#E9EDF0", "#4796E4", "#E05CB0", "#39C27F"]

var _choir := Node3D.new()
var _heads: Array = Cast.roster().filter(func(e: Dictionary) -> bool: return not e.get("hat", false))

func build() -> void:
	add_child(_choir)
	spot(Vector3(2.4, 4.4, -4.4), Vector3(0, 2.2, 1.0), Color("#FFE0BC"), 17.0, 50.0)
	spot(Vector3(-4.0, 3.4, -3.4), Vector3(0, 2.2, 1.0), Palette.MOON, 13.0, 50.0, false)

func shots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in ceili(_heads.size() / float(PER)):
		for view: Array in [["on", 0.15], ["off", 1.15], ["back", 2.6]]:
			out.append({"name": "%s_%d" % [view[0], i + 1], "from": Vector3(0, 2.75, -4.4), "look": Vector3(0, 2.13, 0), "fov": 26.0, "wait": 2, "do": _show.bind(i, view[1])})
	return out

func _show(page: int, turned: float) -> void:
	for c in _choir.get_children():
		_choir.remove_child(c)
		c.queue_free()
	var people := _heads.slice(page * PER, page * PER + PER)
	for row in CharacterWear.HEADGEAR.size():
		for i in people.size():
			var id: String = people[i]["id"]
			var g: String = people[i]["gender"]
			var sk := Cast.instantiate(id)
			_choir.add_child(sk)
			sk.transform = Transform3D(Basis(Vector3.UP, PI + turned), Vector3((2.5 - i) * 0.56, row * 0.37, row * 0.42))
			Cast.pose(sk, Cast.clips(g).get_animation(&"idle_a"), 1.0)
			var head := BoneAttachment3D.new()
			head.bone_name = "Bip01 Head"
			sk.add_child(head)
			var gear := WearHead.make(id, sk.get_meta("wear"), CharacterWear.HEADGEAR[row], Color(PAINT[row]))
			gear.transform = Cast.in_head(g, Transform3D.IDENTITY)
			head.add_child(gear)
