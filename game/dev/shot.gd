extends Node
## Renders a scene to PNG files. Run it with tools/shot.sh. The scene may have:
##   func ready_for_shot() -> bool        wait for an async build
##   func shots() -> Array[Dictionary]    {name, from: Vector3, look: Vector3, fov, wait: frames, do: Callable}
## Without shots() it takes one picture with the scene's own camera, called "shot".

var _args := {}
var _ear := Ear.new()

## Hears script errors. A scene that stops half way through its build never says that it is ready.
class Ear extends Logger:
	var errors := 0
	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String, _editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_SCRIPT:
			errors += 1

func _ready() -> void:
	OS.add_logger(_ear)
	if DisplayServer.get_name() == "headless":
		return _give_up("there are no pictures without a display")
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var path: String = _args.get("scene", "")
	var node: Node
	var res := load(path)
	if res is GDScript and (res as GDScript).can_instantiate():
		node = (res as GDScript).new()
	elif res is PackedScene:
		node = (res as PackedScene).instantiate()
	if node == null:
		return _give_up("%s does not load" % path)
	add_child(node)
	if not await _run(node):
		return _give_up("the scene is not ready, %d script errors" % _ear.errors)
	if RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_CPU:
		# There is nothing to save, and without a GPU the pipelines that still wait would take minutes. The mark tells
		# tools/shot.sh that all pictures are there, and that nobody else ended this process.
		FileAccess.open(str(_args.get("out", "/tmp/shots")).path_join(".done"), FileAccess.WRITE).close()
		OS.kill(OS.get_process_id())
	else:
		Leave.game(get_tree())

## An empty scene would hold a place in the queue until its time is up.
func _give_up(why: String) -> void:
	printerr("SHOT FAILED: ", why)
	if RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_CPU:
		OS.kill(OS.get_process_id())
	else:
		Leave.game(get_tree(), 1)

## False when the scene stopped before it was ready.
func _run(node: Node) -> bool:
	var out: String = _args.get("out", "/tmp/shots")
	DirAccess.make_dir_recursive_absolute(out)
	var patience := 60
	for i in 3000:
		if not node.has_method("ready_for_shot") or node.call("ready_for_shot"):
			break
		if _ear.errors > 0:
			patience -= 1
			if patience < 0:
				return false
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
	return true
