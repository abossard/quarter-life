class_name Peephole
extends RefCounted
## An opening in a wall that one looks through: the arch of the hall, the door of a room. Of a whole storey behind it one sees a
## few pieces only. The engine for browsers does not know what hides what and would draw all of them.

const SPARE := 0.5        ## metres round the opening, for the steps between two looks

var half := 1.0           ## of its width
var high := 3.0

var _in: Transform3D      ## from the world to the opening: x to the side, y from its sill, z towards the eye

func _init(place: Transform3D, half_width: float, height: float) -> void:
	_in = place.orthonormalized().affine_inverse()
	half = half_width
	high = height

## Whether something of a box can be seen through it. Rather yes than no.
func shows(eye: Vector3, box: AABB) -> bool:
	var e := _in * eye
	if e.z < 0.6:
		return true
	var low := Vector2.INF
	var top := -Vector2.INF
	var behind := false
	for i in 8:
		var c := _in * box.get_endpoint(i)
		behind = behind or c.z < 0.0
		# What stands in the wall itself, or on this side of it, meets the opening where it is.
		var at := Vector2(e.x, e.y).lerp(Vector2(c.x, c.y), e.z / (e.z - minf(c.z, 0.0)))
		low = low.min(at)
		top = top.max(at)
	return not behind or (top.x > -half - SPARE and low.x < half + SPARE and top.y > -SPARE and low.y < high + SPARE)

## How far the eye may go before one has to look again. Close to the opening and from the side a small step shows much more.
func step(eye: Vector3) -> float:
	var e := _in * eye
	if e.z < 0.6:
		return 0.2
	var far := Vector2(absf(e.x) + half, maxf(absf(e.y), absf(high - e.y))).length()
	return minf(e.z * 0.4, SPARE / (1.0 + far / (e.z * 0.6)))

## What a node and all below it take up in the world. lamps: with all that their lamps reach.
static func box_of(n: Node3D, lamps := true) -> AABB:
	var out := AABB()
	var parts := n.find_children("*", "VisualInstance3D" if lamps else "GeometryInstance3D", true, false)
	if n is VisualInstance3D:
		parts.append(n)
	for v: VisualInstance3D in parts:
		var b := v.global_transform * v.get_aabb()
		out = out.merge(b) if out != AABB() else b
	return out
