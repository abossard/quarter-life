extends Node
## Renders a scene to PNG files. Run it with tools/shot.sh. The scene may have:
##   func ready_for_shot() -> bool        wait for an async build
##   func shots() -> Array[Dictionary]    {name, from: Vector3, look: Vector3, fov, wait: frames, do: Callable}
## Without shots() it takes one picture with the scene's own camera, called "shot".
## --cost=1 prints what every view costs to draw, --cost=only does that without pictures, --parts=1 what it is made of:
## see dev/cost.gd. --why=1 leaves one thing after the other out of the view and says how long a picture then takes. --quality=0|1|2 is LOW, MEDIUM (as usual) or HIGH. --plain=1 counts without a display what the renderer of browsers would get.
## --pipes=1 says every second how many programs of the graphics card were made so far, and how long the longest picture took.

const MADE := {"mesh": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH, "surface": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
	"draw": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW, "special": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION}

var _args := {}
var _ear := Ear.new()
var _stage := ""
var _frames: Array = []          ## [milliseconds, stage, number] of the longest ones
var _last := 0
var _slow := RenderingServer.get_video_adapter_name().contains("llvmpipe") and Moods.plain()

## Hears script errors. A scene that stops half way through its build never says that it is ready.
class Ear extends Logger:
	var errors := 0
	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String, _editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_SCRIPT:
			errors += 1

func _ready() -> void:
	OS.add_logger(_ear)
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if _args.has("plain"):
		Moods.pretend()
	# Never what somebody chose in the game: two pictures of the same place must be the same.
	Settings.auto_quality = false
	Settings.quality = clampi(int(_args.get("quality", "1")), 0, 2)
	if DisplayServer.get_name() == "headless" and _args.get("cost") != "only":
		return _give_up("there are no pictures without a display")
	var path: String = _args.get("scene", "")
	var node: Node
	var res := load(path)
	if res is GDScript and (res as GDScript).can_instantiate():
		node = (res as GDScript).new()
	elif res is PackedScene:
		node = (res as PackedScene).instantiate()
	if node == null:
		return _give_up("%s does not load" % path)
	Bus.build_progress.connect(func(stage: String, _f: float, detail: String) -> void: _stage = "%s (%s)" % [stage, detail])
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

## --frames=1: which frames took the longest, and what was going on, for the promise that nothing blocks.
func _process(_delta: float) -> void:
	if _args.has("pipes"):
		_count_pipes()
	if not _args.has("frames"):
		return
	var now := _worked()
	if _last > 0:
		_frames.append([(now - _last) / 1000.0, _stage, Engine.get_process_frames()])
	_last = now

var _pipes := {"at": 0, "before": 0, "longest": 0, "pictures": 0}

func _count_pipes() -> void:
	var now := Time.get_ticks_msec()
	_pipes["longest"] = maxi(_pipes["longest"], now - int(_pipes["before"]) if _pipes["before"] > 0 else 0)
	_pipes["before"] = now
	_pipes["pictures"] += 1
	if now - int(_pipes["at"]) < 1000:
		return
	var line := "PIPES %6.1f s " % (now / 1000.0)
	for kind: String in MADE:
		line += " %s %d" % [kind, RenderingServer.get_rendering_info(MADE[kind])]
	print("%s  %d pictures, longest %d ms  %s" % [line, _pipes["pictures"], _pipes["longest"], _stage])
	_pipes.merge({"at": now, "longest": 0, "pictures": 0}, true)

## Microseconds that the first thread has worked. On Linux without those in which other programs had the machine.
func _worked() -> int:
	var f := FileAccess.open("/proc/self/task/%d/schedstat" % OS.get_process_id(), FileAccess.READ)
	return Time.get_ticks_usec() if f == null else f.get_line().get_slice(" ", 0).to_int() / 1000

func _longest() -> String:
	_frames.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var out := "FRAMES over 30 ms: %d of %d\n" % [_frames.filter(func(f: Array) -> bool: return f[0] > 30.0).size(), _frames.size()]
	for f: Array in _frames.slice(0, 24):
		out += "  %7.1f ms  frame %4d  %s\n" % [f[0], f[2], f[1]]
	return out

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
	if Moods.plain():
		# The engine for browsers is made without occlusion culling, so what it would hide here is drawn there.
		get_viewport().use_occlusion_culling = false
	if _args.has("frames"):
		print(_longest())
		_frames.clear()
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
		var wait := int(s.get("wait", _args.get("wait", "10")))
		for i in wait:
			# OpenGL without a GPU: seconds for every frame that nobody sees. The first ones ask for the reflections, the last
			# ones are the picture, and between them only time goes by.
			get_viewport().disable_3d = _slow and i >= 2 and i < wait - 3
			await get_tree().process_frame
		if _args.has("cost"):
			print(await ViewCost.row(get_tree(), str(s["name"]), _args["cost"] == "only"))
			if _args.has("parts"):
				print(ViewCost.parts(get_tree(), maxi(40, int(_args["parts"]))))
			if _args.has("why"):
				await ViewCost.why(get_tree())
			if _args["cost"] == "only":
				continue
		await RenderingServer.frame_post_draw
		var file := out.path_join(str(s["name"]) + ".png")
		get_viewport().get_texture().get_image().save_png(file)
		print("SHOT ", file)
	if _args.has("frames"):
		print("While looking round: ", _longest())
	return true
