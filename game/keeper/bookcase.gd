extends RefCounted
## A wall of books behind the desk: oak, five shelves, no two backs alike, and some things that somebody put there once.

const WIDE := 2.10
const HIGH := 2.55
const DEEP := 0.36
const SHELVES := [0.42, 0.40, 0.38, 0.34, 0.32]   ## clear height, from below
const FOOT := 0.12
const LEATHER := [Color("#5A1E16"), Color("#1F3A2C"), Color("#20304E"), Color("#6B4A22"), Color("#3A2418"), Color("#7A6A4A"), Color("#4A1F38"), Color("#26272B")]
const THINGS := {8: "garden_gnome", 21: "alarm_clock_01", 37: "rubber_duck_toy", 52: "chess_set", 66: "vintage_microscope", 79: "potted_plant_04"}

## Its own space: the middle of the foot against the wall, +Z into the room.
static func build() -> Node3D:
	var root := Node3D.new()
	root.name = "Bookcase"
	var k := MeshKit.new()
	var oak := OfficeShell.oak()
	var half := WIDE * 0.5
	k.block(oak, Vector3(-half - 0.03, 0, 0), Vector3(half + 0.03, FOOT - 0.03, DEEP + 0.03), 0.008)
	k.block(oak, Vector3(-half - 0.05, HIGH - 0.10, 0), Vector3(half + 0.05, HIGH, DEEP + 0.05), 0.012)
	k.block(oak, Vector3(-half, FOOT - 0.03, 0), Vector3(half, HIGH - 0.10, 0.02), 0.0)
	for x: float in [-half, -0.02, half - 0.04]:
		k.block(oak, Vector3(x, FOOT - 0.03, 0), Vector3(x + 0.04, HIGH - 0.10, DEEP), 0.004)
	var dice := RandomNumberGenerator.new()
	dice.seed = 1998
	var y := FOOT
	var count := 0
	for i in SHELVES.size():
		k.block(oak, Vector3(-half, y - 0.03, 0), Vector3(half, y, DEEP), 0.003)
		for side: float in [-half + 0.045, 0.025]:
			count = _row(k, root, dice, Vector3(side, y, 0), half - 0.07, SHELVES[i], count)
		y += SHELVES[i] + 0.03
	root.add_child(k.instance("Books"))
	return root

## One compartment. Returns how many books there are by now.
static func _row(k: MeshKit, root: Node3D, dice: RandomNumberGenerator, at: Vector3, room: float, high: float, count: int) -> int:
	var x := 0.0
	var tall := dice.randf_range(0.60, 0.80) * high
	var color := dice.randi() % LEATHER.size()
	while x < room - 0.05:
		if count in THINGS:
			var id: String = THINGS[count]
			var box := Props.bounds(id)
			var size := minf(1.0, minf(high * 0.80 / box.size.y, 0.24 / maxf(box.size.x, box.size.z)))
			var thing := Props.make(id)
			thing.scale = Vector3.ONE * size
			thing.position = at + Vector3(x + 0.03 + box.size.x * size * 0.5, 0.0, DEEP * 0.62)
			thing.rotation.y = 0.3
			root.add_child(thing)
			x += box.size.x * size + 0.06
			count += 1
			continue
		# Books come in sets of some volumes, and between them stands a single one.
		if dice.randf() < 0.28:
			tall = dice.randf_range(0.58, 0.90) * high
			color = dice.randi() % LEATHER.size()
		var wide := dice.randf_range(0.024, 0.056)
		var h := tall + dice.randf_range(-0.004, 0.004)
		var deep := dice.randf_range(0.20, 0.25)
		var skin := LevelMats.cloth(LEATHER[color] as Color)
		var lean := 0.16 if dice.randf() < 0.05 else 0.0
		k.push(Transform3D(Basis(Vector3.BACK, lean), at + Vector3(x + wide * 0.5 + lean * h * 0.9, 0, DEEP - 0.05 - deep * 0.5)))
		k.box(skin, Vector3(0, h * 0.5, 0), Vector3(wide, h, deep), 0.004)
		if dice.randf() < 0.6:
			for band: float in [0.16, 0.78, 0.84]:
				k.box(LevelMats.gilt(), Vector3(0, h * band, deep * 0.5), Vector3(wide * 0.94, 0.005, 0.003), 0.0)
		k.pop()
		x += wide + 0.002 + lean * h
		count += 1
	return count
