extends Node
## Renders a scene to PNG files. Run it with tools/shot.sh. The scene may have:
##   func ready_for_shot() -> bool        wait for an async build
##   func shots() -> Array[Dictionary]    {name, from: Vector3, look: Vector3, fov, wait: frames, do: Callable}
## Without shots() it takes one picture with the scene's own camera, called "shot".

var _args := {}

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var path: String = _args.get("scene", "")
	var node: Node
	if path.ends_with(".gd"):
		node = (load(path) as GDScript).new()
	else:
		node = (load(path) as PackedScene).instantiate()
	add_child(node)
	await _run(node)
	get_tree().quit()

func _run(node: Node) -> void:
	var out: String = _args.get("out", "/tmp/shots")
	DirAccess.make_dir_recursive_absolute(out)
	for i in 3000:
		if not node.has_method("ready_for_shot") or node.call("ready_for_shot"):
			break
		await get_tree().process_frame
	var only: PackedStringArray = _args["only"].split(",") if _args.has("only") else PackedStringArray()
	var list: Array = node.call("shots") if node.has_method("shots") else [{"name": "shot"}]
	var cam: Camera3D = null
	for s: Dictionary in list:
		if only.size() > 0 and not only.has(s["name"]):
			continue
		if s.has("do"):
			await (s["do"] as Callable).call()
		if s.has("from"):
			if cam == null:
				cam = Camera3D.new()
				cam.far = 300
				add_child(cam)
			cam.fov = s.get("fov", 70.0)
			cam.global_position = s["from"]
			var dir: Vector3 = (s["look"] - s["from"]).normalized()
			cam.look_at(s["look"], Vector3.FORWARD if absf(dir.y) > 0.99 else Vector3.UP)
			cam.make_current()
		for i in int(s.get("wait", _args.get("wait", "10"))):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var file := out.path_join(str(s["name"]) + ".png")
		get_viewport().get_texture().get_image().save_png(file)
		print("SHOT ", file)
