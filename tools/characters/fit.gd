extends RefCounted
## Fits what people wear to one avatar in its rest pose: a lanyard that lies on whatever they have on, a band round the
## left arm, and the shape of the head with its hair. All of it is skinned like the clothes below, so nothing sinks in.
## The result goes into the scene as metadata "wear"; game/characters/wear.gd dresses people with it.

const STRAP := 0.0085        ## half the width
const THICK := 0.0016
const AIR := 0.0030          ## between cloth and strap
const COLLAR := 0.075         ## above the neck bone: higher up there is only the jaw
const POINTS := 30           ## along one side of the lanyard, from the nape to the clip
const BAND_SIDES := 40
const YAWS := 48             ## of the map of the head; yaw 0 is the face, then to the left
const PITCHES := 19          ## from LOWEST to straight up
const LOWEST := -40.0

var _bones: PackedStringArray
var _rest := {}              ## bone name -> rest pose in the space of the skeleton
var _faces := PackedVector3Array()
var _skin: Array[Dictionary] = []    ## for each corner of _faces: bind -> weight
var _loose := PackedByteArray()      ## for each triangle: 1 for hair that falls over the shoulders
var _of_bone := {}           ## bind -> bone name
var _stand := Transform3D.IDENTITY   ## from the space of the meshes to that of the skeleton, which is y up
var _lie := Transform3D.IDENTITY     ## and back

func _init(skeleton: Skeleton3D, skin: Skin) -> void:
	for b in skeleton.get_bone_count():
		_rest[skeleton.get_bone_name(b)] = skeleton.get_bone_global_rest(b)
	for i in skin.get_bind_count():
		var n := String(skin.get_bind_name(i))
		_of_bone[i] = n if n != "" else skeleton.get_bone_name(skin.get_bind_bone(i))
	_stand = upright(skeleton, skin)
	_lie = _stand.affine_inverse()

## How the meshes of a skin lie in the space of their skeleton. The same for every bone in the rest pose.
static func upright(skeleton: Skeleton3D, skin: Skin) -> Transform3D:
	var bone := skeleton.find_bone(skin.get_bind_name(0)) if skin.get_bind_name(0) != &"" else skin.get_bind_bone(0)
	return skeleton.get_bone_global_rest(bone) * skin.get_bind_pose(0)

## hair_from: what is farther than this from the middle of the neck is long hair, and the lanyard goes below it.
func add(arrays: Array, hair_from := INF) -> void:
	var neck: Vector3 = _rest["Bip01 Neck"].origin
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / v.size()
	for i in index:
		_faces.append(_stand * v[i])
		var w := {}
		for k in per:
			if weights[i * per + k] > 0.0:
				w[bones[i * per + k]] = w.get(bones[i * per + k], 0.0) + weights[i * per + k]
		_skin.append(w)
	for t in range(_faces.size() - index.size(), _faces.size(), 3):
		var middle := (_faces[t] + _faces[t + 1] + _faces[t + 2]) / 3.0
		_loose.append(1 if Vector2(middle.x, middle.z - neck.z).length() > hair_from else 0)

func result(eyes: Vector3, ears: Vector3) -> Dictionary:
	return _lanyard(eyes.y) .merged(_armband()).merged(_head(eyes, ears))

# ---------------------------------------------------------------- the surface

## The part of the figure that one thing is fitted to. wanted: how much a corner belongs, by the names of its bones.
class Surface:
	var mesh := TriangleMesh.new()
	var corners := PackedInt32Array()

	## A little beside the plane of symmetry, where a ray may slip through the seam.
	func hit(from: Vector3, way: Vector3) -> Dictionary:
		return mesh.intersect_ray(from + Vector3(0.0006, 0.0004, 0), way.normalized())

	## What lies outermost on the way from the middle, on that side of it only: clothes are open at the neck.
	func cover(middle: Vector3, way: Vector3, from: float) -> Dictionary:
		var found := hit(middle + way.normalized() * from, -way)
		return found if not found.is_empty() and (found["position"] as Vector3 - middle).dot(way) > 0.0 else {}

func _surface(wanted: Callable, hair := true, top := INF) -> Surface:
	var s := Surface.new()
	var faces := PackedVector3Array()
	for t in _faces.size() / 3:
		if _loose[t] == 1 and not hair or minf(minf(_faces[t * 3].y, _faces[t * 3 + 1].y), _faces[t * 3 + 2].y) > top:
			continue
		var share := 0.0
		for c in 3:
			for bind: int in _skin[t * 3 + c]:
				if wanted.call(_of_bone[bind]):
					share += _skin[t * 3 + c][bind]
		if share > 1.5:
			for c in 3:
				faces.append(_faces[t * 3 + c])
			s.corners.append(t * 3)
	s.mesh.create_from_faces(faces)
	return s

func _weights_at(s: Surface, hit: Dictionary) -> Dictionary:
	var c: int = s.corners[hit["face_index"]]
	var share := Geometry3D.get_triangle_barycentric_coords(hit["position"], _faces[c], _faces[c + 1], _faces[c + 2])
	var out := {}
	for k in 3:
		for bind: int in _skin[c + k]:
			out[bind] = out.get(bind, 0.0) + maxf(share[k], 0.0) * _skin[c + k][bind]
	return out

static func _mix(list: Array[Dictionary]) -> Dictionary:
	var out := {}
	for w in list:
		for bind: int in w:
			out[bind] = out.get(bind, 0.0) + float(w[bind]) / list.size()
	return out

# ---------------------------------------------------------------- lanyard

func _lanyard(eye: float) -> Dictionary:
	var spine2: Vector3 = _rest["Bip01 Spine2"].origin
	var neck: Vector3 = _rest["Bip01 Neck"].origin
	var s := _surface(func(b: String) -> bool:
		return b in ["Bip01 Pelvis", "Bip01 Spine", "Bip01 Spine1", "Bip01 Spine2", "Bip01 Neck", "Bip01 L Clavicle", "Bip01 R Clavicle"] or b.ends_with("UpperArm"), false, neck.y + COLLAR)
	var heart := Vector3(0, spine2.y + 0.02, (spine2.z + neck.z) * 0.5)
	# The clip is on the breastbone, and the card hangs below it on whatever stands out most: buttons, lapels, a belly.
	var clip := Vector3(0, eye - 0.425, -1)
	var ground := PackedVector3Array()
	for x in range(-8, 9):
		for i in range(-2, 17):
			var hit := s.hit(Vector3(x * 0.0078, clip.y - i * 0.0075, 1), Vector3.FORWARD)
			if not hit.is_empty():
				ground.append(hit["position"])
				if absf(x) < 4 and i < 5:
					clip.z = maxf(clip.z, (hit["position"] as Vector3).z + AIR + THICK)
	var tilt := 0.0
	for p in ground:
		if clip.y - p.y > 0.03:
			tilt = maxf(tilt, atan2(p.z + 0.005 - clip.z, clip.y - p.y))
	# Better to stand off a little as a whole than to stick out like a sign.
	if tilt > 0.24:
		tilt = 0.24
		for p in ground:
			if clip.y - p.y > 0.03:
				clip.z = maxf(clip.z, p.z + 0.005 - (clip.y - p.y) * tan(tilt))
	var strap := SurfaceTool.new()
	strap.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [1.0, -1.0]:
		_ribbon(strap, s, _string(s, heart, clip, neck, side), heart, side)
	strap.generate_tangents()
	var hold := s.hit(Vector3(0, clip.y, 1), Vector3.FORWARD)
	return {"strap": strap.commit(), "clip": clip, "clip_skin": _weights_at(s, hold), "clip_tilt": tilt, "below": _below(clip)}

## Spots on the clothes from behind the card down to the knees: who sits down or bends brings them close. Each is a list of
## [bind, share, the place that this bone moves], which gives exactly the spot on the skinned triangle.
func _below(clip: Vector3) -> Array[Array]:
	var s := _surface(func(b: String) -> bool: return b in ["Bip01 Pelvis", "Bip01 Spine", "Bip01 Spine1", "Bip01 Spine2"] or b.ends_with("Thigh"))
	var out: Array[Array] = []
	for x: float in [-0.1, -0.05, 0.0, 0.05, 0.1]:
		for i in 18:
			var hit := s.hit(Vector3(x, clip.y - 0.05 - i * 0.03, 1), Vector3.FORWARD)
			if hit.is_empty():
				continue
			var c: int = s.corners[hit["face_index"]]
			var share := Geometry3D.get_triangle_barycentric_coords(hit["position"], _faces[c], _faces[c + 1], _faces[c + 2])
			var sums := {}
			for k in 3:
				for bind: int in _skin[c + k]:
					var w: float = maxf(share[k], 0.0) * _skin[c + k][bind]
					if w > 0.02:
						var was: Array = sums.get(bind, [0.0, Vector3.ZERO])
						sums[bind] = [was[0] + w, was[1] + _faces[c + k] * w]
			var all: float = sums.values().reduce(func(sum: float, part: Array) -> float: return sum + part[0], 0.0)
			out.append(sums.keys().map(func(bind: int) -> Array: return [bind, sums[bind][0] / all, sums[bind][1] / sums[bind][0]]))
	return out

## A string from the nape over one shoulder to the clip, pulled tight over the body.
func _string(s: Surface, heart: Vector3, clip: Vector3, neck: Vector3, side: float) -> PackedVector3Array:
	var way := Curve3D.new()
	for p: Vector3 in [neck + Vector3(0, 0.03, -0.09), neck + Vector3(side * 0.075, 0.02, 0.0), heart + Vector3(side * 0.06, 0.05, 0.16), clip]:
		way.add_point(p)
	var p := PackedVector3Array()
	for i in POINTS:
		p.append(way.sample_baked(way.get_baked_length() * i / (POINTS - 1.0)))
	p[POINTS - 1] = clip
	for turn in 700:
		p[0] = p[0].lerp(Vector3(0, p[1].y, p[1].z), 0.3)
		for i in range(1, POINTS - 1):
			p[i] = p[i].lerp((p[i - 1] + p[i + 1]) * 0.5, 0.6)
		for i in POINTS - 1:
			var out := p[i] - heart
			# On the chest it is held off to the front only. Pushed outwards it would slide to the sides of a bosom.
			if p[i].y < neck.y - 0.075 and p[i].z > heart.z + 0.04:
				var front := s.hit(Vector3(p[i].x, p[i].y, 1), Vector3.FORWARD)
				if not front.is_empty():
					p[i].z = maxf(p[i].z, (front["position"] as Vector3).z + AIR)
				continue
			var hit := s.cover(heart, out, 0.55)
			if hit.is_empty() or out.normalized().y > 0.88:
				continue
			var far := heart.distance_to(hit["position"]) + AIR
			if out.length() < far:
				p[i] = heart + out.normalized() * far
		# The neck stands in the loop like a post.
		for i in POINTS - 1:
			if p[i].y < neck.y - 0.07:
				break
			var post := Vector3(0, p[i].y, neck.z + 0.01)
			var out := Vector3(p[i].x, 0, p[i].z - post.z)
			if i == 0 or out.length() < 0.01:
				out = Vector3(0, 0, minf(p[i].z - post.z, -0.02))
			var hit := s.cover(post, out, 0.16)
			var far := post.distance_to(hit["position"]) + AIR if not hit.is_empty() else 0.05
			if out.length() < far:
				p[i] = post + out.normalized() * far
	return p

func _ribbon(st: SurfaceTool, s: Surface, p: PackedVector3Array, heart: Vector3, side: float) -> void:
	var normals: Array[Vector3] = []
	var skins: Array[Dictionary] = []
	for i in p.size():
		var out := (p[i] - heart).normalized()
		var hit := s.cover(heart, out, 0.55)
		var n: Vector3 = hit.get("normal", out)
		normals.append(n if n.dot(out) > 0.0 else -n)
		skins.append(_weights_at(s, hit) if not hit.is_empty() else {})
	for turn in 4:
		var was := normals.duplicate()
		var skins_were := skins.duplicate()
		for i in range(1, p.size() - 1):
			normals[i] = ((was[i - 1] as Vector3) + was[i] + was[i + 1]).normalized()
			skins[i] = _mix([skins_were[i - 1], skins_were[i], skins_were[i + 1]] as Array[Dictionary])
	# At the back both halves meet flat, and at the clip they lie on each other.
	normals[0] = Vector3(0, normals[0].y, normals[0].z).normalized()
	normals[-1] = Vector3(0, 0.0, 1.0)
	var gone := 0.0
	var base := side > 0.0
	var first := 0 if base else p.size() * 4
	for i in p.size():
		var along := (p[mini(i + 1, p.size() - 1)] - p[maxi(i - 1, 0)]).normalized()
		if i == 0:
			along = Vector3(side, 0, 0)
		var n := (normals[i] - along * normals[i].dot(along)).normalized()
		var across := along.cross(n).normalized()
		if i > 0:
			gone += p[i].distance_to(p[i - 1])
		for e: float in [-1.0, 1.0]:
			var edge := p[i] + across * e * STRAP
			var hit := s.hit(edge + n * 0.05, -n)
			if not hit.is_empty() and i > 0:
				var lift := 0.05 - (edge + n * 0.05).distance_to(hit["position"]) + AIR * 0.6
				edge += n * clampf(lift, 0.0, 0.02)
			for top: float in [1.0, 0.0]:
				st.set_normal(_lie.basis * (n + across * e * (0.25 if top > 0.0 else 1.0)).normalized())
				st.set_uv(Vector2(e * 0.5 + 0.5, gone / (STRAP * 2.0)))
				_put_skin(st, skins[i])
				st.add_vertex(_lie * (edge + n * THICK * top))
	for i in p.size() - 1:
		var a := first + i * 4
		var b := a + 4
		for q: Array in [[a, a + 2, b, b + 2], [a + 1, a, b + 1, b], [a + 2, a + 3, b + 2, b + 3]]:
			for k: int in [q[0], q[2], q[1], q[1], q[2], q[3]]:
				st.add_index(k)

static func _put_skin(st: SurfaceTool, skin: Dictionary) -> void:
	var binds := skin.keys()
	binds.sort_custom(func(a: int, b: int) -> bool: return skin[a] > skin[b])
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var sum := 0.0
	for i in 4:
		bones.append(binds[i] if i < binds.size() else 0)
		weights.append(skin[binds[i]] if i < binds.size() else 0.0)
		sum += weights[i]
	for i in 4:
		weights[i] /= maxf(sum, 0.0001)
	st.set_bones(bones)
	st.set_weights(weights)

# ---------------------------------------------------------------- armband

func _armband() -> Dictionary:
	var shoulder: Vector3 = _rest["Bip01 L UpperArm"].origin
	var elbow: Vector3 = _rest["Bip01 L Forearm"].origin
	var s := _surface(func(b: String) -> bool: return b in ["Bip01 L UpperArm", "Bip01 L Forearm", "Bip01 L Clavicle"])
	var down := (elbow - shoulder).normalized()
	var ahead := (Vector3.BACK - down * Vector3.BACK.dot(down)).normalized()
	var out := down.cross(ahead)
	var rows := 5
	var r: Array[PackedFloat32Array] = []
	var skins: Array[Dictionary] = []
	for row in rows:
		var middle := shoulder.lerp(elbow, 0.40) + down * (0.066 * (row / (rows - 1.0) - 0.5))
		var line := PackedFloat32Array()
		for i in BAND_SIDES:
			var a := TAU * i / BAND_SIDES
			var way := ahead * cos(a) + out * sin(a)
			var hit := s.cover(middle, way, 0.16)
			line.append(middle.distance_to(hit["position"]) if not hit.is_empty() else 0.05)
			skins.append(_weights_at(s, hit) if not hit.is_empty() else {})
		r.append(line)
	# Cloth under tension: it bridges the folds.
	for turn in 12:
		for row in rows:
			var was := r[row].duplicate()
			for i in BAND_SIDES:
				r[row][i] = maxf(was[i], (was[(i + 1) % BAND_SIDES] + was[(i + BAND_SIDES - 1) % BAND_SIDES]) * 0.5)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in rows:
		var middle := shoulder.lerp(elbow, 0.40) + down * (0.066 * (row / (rows - 1.0) - 0.5))
		for i in BAND_SIDES + 1:
			var a := TAU * i / BAND_SIDES
			var way := ahead * cos(a) + out * sin(a)
			var k := i % BAND_SIDES
			var widest := maxf(r[row][k], (r[maxi(row - 1, 0)][k] + r[mini(row + 1, rows - 1)][k]) * 0.5)
			st.set_uv(Vector2(float(i) / BAND_SIDES, row / (rows - 1.0)))
			_put_skin(st, skins[row * BAND_SIDES + k] if not skins[row * BAND_SIDES + k].is_empty() else {0: 1.0})
			st.add_vertex(_lie * (middle + way * (widest + (0.0035 if row in [0, rows - 1] else 0.0055))))
	for row in rows - 1:
		for i in BAND_SIDES:
			var q := row * (BAND_SIDES + 1) + i
			for k: int in [q, q + BAND_SIDES + 1, q + 1, q + 1, q + BAND_SIDES + 1, q + BAND_SIDES + 2]:
				st.add_index(k)
	st.generate_normals()
	st.generate_tangents()
	return {"band": st.commit()}

# ---------------------------------------------------------------- head

## Distances from a point between the ears to the outside of head and hair.
func _head(eyes: Vector3, ears: Vector3) -> Dictionary:
	var s := _surface(func(b: String) -> bool: return b.begins_with("Bip01 ") and (b == "Bip01 Head" or not _body(b)))
	var map := PackedFloat32Array()
	for j in PITCHES:
		var pitch := deg_to_rad(lerpf(LOWEST, 90.0, j / (PITCHES - 1.0)))
		for i in YAWS:
			var yaw := TAU * i / YAWS
			var way := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
			var hit := s.cover(ears, way, 0.5)
			map.append(ears.distance_to(hit["position"]) if not hit.is_empty() else 0.0)
	return {"head": map, "ears": ears, "eyes": eyes}

static func _body(bone: String) -> bool:
	return bone.begins_with("Bip01 L ") or bone.begins_with("Bip01 R ") or bone in ["Bip01 Pelvis", "Bip01 Spine", "Bip01 Spine1", "Bip01 Spine2", "Bip01 Neck"]
