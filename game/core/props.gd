class_name Props
extends RefCounted
## Props from assets/props. `catalog.json` there has the measured bounds; docs/dev/props has pictures.

static var _catalog := {}
static var _shapes := {}

static func catalog() -> Dictionary:
	if _catalog.is_empty():
		_catalog = JSON.parse_string(FileAccess.get_file_as_string("res://assets/props/catalog.json"))
	return _catalog

static func bounds(id: String) -> AABB:
	var b: Array = catalog()[id]["aabb"]
	return AABB(Vector3(b[0], b[1], b[2]), Vector3(b[3], b[4], b[5]))

## collide: "" none, "box" one box around it, "convex" one hull for each mesh.
## The origin is the model's own; most stand on y = 0. Pass ground = true to put the lowest point there.
static func make(id: String, collide := "", ground := false) -> Node3D:
	var root: Node3D = (load("res://assets/props/%s/%s.gltf" % [id, id]) as PackedScene).instantiate()
	root.name = id
	if ground:
		var holder := Node3D.new()
		holder.name = id
		root.position.y = -bounds(id).position.y
		holder.add_child(root)
		root = holder
	if collide != "":
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		var shape := CollisionShape3D.new()
		if collide == "convex":
			shape.shape = _hull(id, root)
		else:
			var b := bounds(id)
			var box := BoxShape3D.new()
			box.size = b.size
			shape.shape = box
			shape.position = b.get_center() + (Vector3(0, -b.position.y, 0) if ground else Vector3.ZERO)
		body.add_child(shape)
		root.add_child(body)
	return root

static func _hull(id: String, root: Node3D) -> Shape3D:
	if not _shapes.has(id):
		var points := PackedVector3Array()
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			var t := Transform3D.IDENTITY
			var n: Node3D = mi
			while n != root:
				t = n.transform * t
				n = n.get_parent()
			for p in mi.mesh.create_convex_shape(true, true).points:
				points.append(t * p)
		var hull := ConvexPolygonShape3D.new()
		hull.points = points
		_shapes[id] = hull
	return _shapes[id]
