class_name WearHead
extends RefCounted
## Headgear that is cut to one head. The build step measured how far head and hair reach in every direction from a point
## between the ears (tools/characters/fit.gd); straps are pulled tight over that, and the hard parts are laid on it.
## All positions are those of the rest pose; the figure faces +Z.

const KIT := "res://characters/wear/kit.glb"
const YAWS := 48                 ## these three as in fit.gd
const PITCHES := 19
const LOWEST := -40.0
const ROUND := 64                ## points of a strap round the head

static var _made := {}           ## "avatar|item" -> meshes and places, whatever the colour

var ears: Vector3
var _eye: float                  ## how far the eyes are above the ears
var _map: PackedFloat32Array
var _tied := 0.0                 ## how far the hair stands out behind at most
var _full := 0.0                 ## the same for the part that a cap covers

func _init(fit: Dictionary) -> void:
	ears = fit["ears"]
	_eye = (fit["eyes"] as Vector3).y - ears.y
	_map = fit["head"]
	for up in range(0, 80, 10):
		for yaw in [180.0, 150.0, 210.0]:
			var way := _way(deg_to_rad(yaw), deg_to_rad(up))
			var more := _far(way) - _nape(way)
			_tied = maxf(_tied, more)
			if up in [30, 40, 50, 60]:
				_full = maxf(_full, more)

## Everything in the space of the rest pose, as one node. item: headset goggles visor lamp cap.
static func make(avatar: String, fit: Dictionary, item: String, paint: Color) -> Node3D:
	var key := avatar + "|" + item
	if not _made.has(key):
		_made[key] = WearHead.new(fit)._cut(item, not "female" in avatar)
	var cut: Dictionary = _made[key]
	var root := Node3D.new()
	root.name = "Headgear"
	for c: Array in cut["cloth"]:
		var mi := MeshInstance3D.new()
		mi.mesh = c[0]
		match c[1]:
			"dark": mi.material_override = WearKit.strap(Color("#1D1B1A"), Color("#1D1B1A"), 10.0)
			"paint": mi.material_override = WearKit.strap(paint, Color("#101012"), 10.0)
			"frame": mi.material_override = WearKit.surface("plastic_dark", paint)
			"cushion": mi.material_override = WearKit.surface("leather", paint)
			"brim": mi.material_override = WearKit.surface("brim", paint)
			"crown": mi.material_override = WearKit.cap(paint, true)
			"peak": mi.material_override = WearKit.cap(paint, false)
		root.add_child(mi)
	for p: Array in cut["parts"]:
		var part := WearKit.part(KIT, p[0], paint)
		part.transform = p[1]
		root.add_child(part)
	return root

func _cut(item: String, man: bool) -> Dictionary:
	match item:
		"goggles":
			var brow := _brow(0.056)
			return {"cloth": [[_band(brow, 2.0, 5.6, 0.002), "dark"]], "parts": [["Goggles", _lay(0.0, brow, 0.055, 0.028, 0.010)]]}
		"lamp":
			var brow := _brow(0.050)
			return {"cloth": [[_band(brow, 6.0, 6.2, 0.002), "paint"]], "parts": [["Lamp", _lay(0.0, brow, 0.022, 0.016, 0.004)], ["Pack", _lay(180.0, 6.0, 0.018, 0.012, 0.004)]]}
		"visor":
			var brow := _brow(0.060)
			return {"cloth": [[_band(brow, 6.0, 6.0, 0.0035), "paint"], [_brim(brow, 6.0, 6.0, 0.074, 62.0, 9.0), "brim"]], "parts": []}
		"cap" when _full > PUFFY:
			return _cut("visor", man)
		"cap":
			var brow := _brow(0.050)
			return {"cloth": [[_dome(brow, 8.0), "crown"], [_brim(brow, 8.0, 0.0, 0.076, 50.0, 12.0), "peak"]], "parts": []}
	return _headset(man)

# ---------------------------------------------------------------- the head as measured

static func _way(yaw: float, pitch: float) -> Vector3:
	return Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))

## The pitch at which the brow is so far above the eyes.
func _brow(rise: float) -> float:
	var pitch := 0.5
	for i in 6:
		pitch = asin(clampf((_eye + rise) / _far(_way(0.0, pitch)), 0.0, 0.95))
	return rad_to_deg(pitch)

func _far(way: Vector3) -> float:
	var x := fposmod(atan2(way.x, way.z) / TAU, 1.0) * YAWS
	var y := clampf((rad_to_deg(asin(clampf(way.y, -1.0, 1.0))) - LOWEST) / (90.0 - LOWEST) * (PITCHES - 1), 0.0, PITCHES - 1.001)
	var i := int(x) % YAWS
	var j := int(y)
	var at := func(a: int, b: int) -> float: return _map[b * YAWS + a % YAWS]
	return lerpf(lerpf(at.call(i, j), at.call(i + 1, j), x - int(x)), lerpf(at.call(i, j + 1), at.call(i + 1, j + 1), x - int(x)), y - j)

## How far the back of a head reaches with hair that lies close, for each step of ten degrees up from the ears.
const NAPE := [0.098, 0.103, 0.109, 0.117, 0.125, 0.135, 0.145, 0.152, 0.156, 0.157]
const BUN := 0.042               ## hair that stands out more than this is tied
const PUFFY := 0.009             ## a cap would be a balloon over fuller hair than this, or have a bun through its top:
                                 ## an eyeshade leaves it free

func _nape(way: Vector3) -> float:
	var up := clampf(rad_to_deg(asin(clampf(way.y, -1.0, 1.0))) / 10.0, 0.0, 8.999)
	return lerpf(NAPE[int(up)], NAPE[int(up) + 1], up - int(up))

## What a strap or a cap lies on. Short and full hair carries it; a bun or a ponytail comes through behind, as it does in
## a cap with a strap.
func _worn(way: Vector3) -> float:
	var far := _far(way)
	if _tied < BUN:
		return far
	var more := far - _nape(way)
	var behind := smoothstep(0.15, 0.45, -way.z / maxf(Vector2(way.x, way.z).length(), 0.01))
	return far - behind * maxf(more, 0.0) * smoothstep(0.010, 0.022, more)

## Points over the head in the given directions, pulled tight like a string: it bridges what is hollow.
func _taut(ways: PackedVector3Array, closed: bool, lift: float) -> PackedVector3Array:
	var p := PackedVector3Array()
	for w in ways:
		p.append(w * (_worn(w) + lift))
	for turn in 60:
		for i in p.size():
			if not closed and (i == 0 or i == p.size() - 1):
				continue
			var middle := (p[(i + p.size() - 1) % p.size()] + p[(i + 1) % p.size()]) * 0.5
			if middle.length() > p[i].length():
				p[i] = ways[i] * middle.length()
	for i in p.size():
		p[i] += ears
	return p

# ---------------------------------------------------------------- cloth

func _ring(front: float, back: float, shift: float, lift: float) -> PackedVector3Array:
	var ways := PackedVector3Array()
	for i in ROUND:
		var yaw := TAU * i / ROUND
		ways.append(_way(yaw, deg_to_rad(lerpf(front, back, 0.5 - cos(yaw) * 0.5) + shift)))
	return _taut(ways, true, lift)

## A strap round the head: pitch at the brow and at the back, half its width in degrees.
func _band(front: float, back: float, half: float, lift: float) -> ArrayMesh:
	return _ribbon([_ring(front, back, half, lift), _ring(front, back, half * 0.4, lift + 0.002), _ring(front, back, -half * 0.4, lift + 0.002), _ring(front, back, -half, lift)], true)

## Rows of points as a strip of cloth, the first row on top. UV.y: a fifth of a metre, or once for the whole length.
## UV2: metres to the left, and above the middle of the last row, for a print on the brow.
static func _ribbon(rows: Array[PackedVector3Array], closed: bool, once := false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := rows[0].size() + (1 if closed else 0)
	for j in rows.size():
		var gone := 0.0
		for i in n:
			if i > 0:
				gone += rows[0][i % rows[0].size()].distance_to(rows[0][i - 1])
			st.set_uv(Vector2(j / (rows.size() - 1.0), i / (n - 1.0) if once else gone * 5.0))
			st.set_uv2(Vector2(rows[j][i % rows[j].size()].x, rows[j][i % rows[j].size()].y - rows[rows.size() - 1][0].y))
			st.add_vertex(rows[j][i % rows[j].size()])
	for j in rows.size() - 1:
		for i in n - 1:
			var q := j * n + i
			for k: int in [q, q + 1, q + n, q + 1, q + n + 1, q + n]:
				st.add_index(k)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()

## Peak of a cap or of an eyeshade: from the lower edge of the band forward and a little down, lower at its corners.
func _brim(front: float, back: float, half: float, long: float, wide: float, slope: float) -> ArrayMesh:
	var top: Array[PackedVector3Array] = []
	for j in 6:
		top.append(PackedVector3Array())
	var n := 28
	var ways := PackedVector3Array()
	for i in n + 1:
		var yaw := deg_to_rad(lerpf(-wide, wide, float(i) / n))
		ways.append(_way(yaw, deg_to_rad(lerpf(front, back, 0.5 - cos(yaw) * 0.5) - half * 0.55)))
	var base := _taut(ways, false, 0.004)
	for i in n + 1:
		var u := 2.0 * i / n - 1.0
		var ahead := Vector3(base[i].x * 1.3, 0, 0.13).normalized()
		var reach := long * pow(maxf(1.0 - pow(absf(u), 2.6), 0.0), 0.55)
		for j in 6:
			var s := j / 5.0
			var drop := reach * s * tan(deg_to_rad(slope)) + 0.012 * u * u * s
			top[j].append(base[i] + ahead * reach * s - Vector3(0, drop, 0))
	var under: Array[PackedVector3Array] = []
	for j in range(5, -1, -1):
		var row := PackedVector3Array()
		for p in top[j]:
			row.append(p - Vector3(0, 0.0022, 0))
		under.append(row)
	return _ribbon(top + under, false)

## The crown of a cap over head and hair: steep at the brow, close at the nape, a little stiffer than the head is round.
func _dome(front: float, back: float) -> ArrayMesh:
	var rows: Array[PackedVector3Array] = []
	var steps := 12
	for j in steps + 1:
		var t := 1.0 - float(j) / steps
		var ways := PackedVector3Array()
		for i in ROUND:
			var yaw := TAU * i / ROUND
			ways.append(_way(yaw, deg_to_rad(lerpf(lerpf(front, back, 0.5 - cos(yaw) * 0.5), 89.0, t))))
		var row := _taut(ways, true, 0.004 + 0.008 * sin(t * PI))
		for i in ROUND:
			row[i] += Vector3(0, 0.9, 1.0) * 0.012 * sin(minf(t * 1.5, 1.0) * PI) * maxf(cos(TAU * i / ROUND), 0.0)
		rows.append(row)
	# The rim turns in, so that nobody looks under it.
	var hem := PackedVector3Array()
	for p in rows[steps]:
		hem.append(ears + (p - ears) * 0.95)
	rows.append(hem)
	return _ribbon(rows, true, true)

func _headset(man: bool) -> Dictionary:
	var ear := Vector3(0.082 if man else 0.076, 0.004, 0.004)
	var out := maxf(_far(ear.normalized()) - 0.012, ear.length())
	var cup := Transform3D(Basis(Vector3.BACK, deg_to_rad(7.0)), ears + ear.normalized() * minf(out, 0.112))
	var cloth: Array = []
	var edge := func(along: float, lift: float) -> PackedVector3Array:
		var ways := PackedVector3Array()
		for i in 41:
			var a := deg_to_rad(lerpf(26.0, 158.0, i / 40.0))
			ways.append(Vector3(cos(a), sin(a) * cos(0.10), -sin(a) * sin(0.10) + along * (0.5 + 0.5 * sin(a))).normalized())
		return _taut(ways, false, lift)
	cloth.append([_ribbon([edge.call(0.085, 0.004), edge.call(0.085, 0.0080), edge.call(-0.085, 0.0080), edge.call(-0.085, 0.004)] as Array[PackedVector3Array], false), "frame"])
	cloth.append([_ribbon([edge.call(-0.07, 0.004), edge.call(-0.07, 0.0010), edge.call(0.07, 0.0010), edge.call(0.07, 0.004)] as Array[PackedVector3Array], false), "cushion"])
	var end := _way(deg_to_rad(-90.0), deg_to_rad(20.0))
	var pad := Transform3D(Basis(Vector3.UP, PI) * Basis(Vector3.BACK, deg_to_rad(16.0)), ears + end * (_far(end) + 0.004))
	return {"cloth": cloth, "parts": [["Cup", cup], ["Pad", pad]]}

# ---------------------------------------------------------------- hard parts

## A place on the head for something flat: +Z away from it, +Y along it. It touches at the highest spot below.
func _lay(yaw_deg: float, pitch_deg: float, half_w: float, half_h: float, sink: float) -> Transform3D:
	var yaw := deg_to_rad(yaw_deg)
	var pitch := deg_to_rad(pitch_deg)
	var at := func(a: float, b: float) -> Vector3:
		var w := _way(a, b)
		return w * _worn(w)
	var side: Vector3 = (at.call(yaw + 0.35, pitch) as Vector3) - at.call(yaw - 0.35, pitch)
	var up: Vector3 = (at.call(yaw, pitch + 0.22) as Vector3) - at.call(yaw, pitch - 0.22)
	var out := side.cross(up).normalized()
	side = up.cross(out).normalized()
	up = out.cross(side)
	var middle: Vector3 = at.call(yaw, pitch)
	var top := -INF
	for i in 5:
		for j in 3:
			var p: Vector3 = middle + side * half_w * (i / 2.0 - 1.0) + up * half_h * (j - 1.0)
			top = maxf(top, (p.normalized() * _worn(p.normalized())).dot(out))
	return Transform3D(Basis(side, up, out), ears + middle + out * (top - middle.dot(out) - sink + 0.012))
