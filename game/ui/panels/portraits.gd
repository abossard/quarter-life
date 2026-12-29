extends Node
## Passport pictures of the people in the roster, taken one after the other when somebody wants to see them, and kept on
## disk. So a new face in the roster has its picture without anybody making one.

signal taken(id: String, picture: Texture2D)

const SHEET := "user://portraits/v2_%s.webp"
const SIZE := Vector2i(156, 192)

static var _done := {}         ## id -> Texture2D

var _queue: Array[String] = []
var _now := ""
var _view: SubViewport
var _stage: Node3D
var _camera: Camera3D
var _frames := 0

## The picture, or null; then `taken` brings it.
func ask(id: String) -> Texture2D:
	if _done.has(id):
		return _done[id]
	if DisplayServer.get_name() == "headless":
		return null
	var path := SHEET % id
	if FileAccess.file_exists(path):
		var image := Image.load_from_file(path)
		if image and not image.is_empty():
			_done[id] = ImageTexture.create_from_image(image)
			return _done[id]
	if not id in _queue and id != _now:
		_queue.append(id)
	return null

## Nobody looks any more.
func forget() -> void:
	_queue.clear()

func _process(_delta: float) -> void:
	if _now == "":
		if _queue.is_empty():
			if _view:
				_view.queue_free()
				_view = null
			return
		_now = _queue.pop_front()
		ResourceLoader.load_threaded_request(Cast.scene_path(_now))
		_frames = -1
		return
	if _frames < 0:
		var state := ResourceLoader.load_threaded_get_status(Cast.scene_path(_now))
		if state == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		if state != ResourceLoader.THREAD_LOAD_LOADED:
			_now = ""
			return
		_sit()
		_frames = 0
		return
	_frames += 1
	if _frames < 4:
		return
	var image := _view.get_texture().get_image()
	if image and not image.is_empty():
		DirAccess.make_dir_recursive_absolute("user://portraits")
		image.save_webp(SHEET % _now, true, 0.9)
		_done[_now] = ImageTexture.create_from_image(image)
		taken.emit(_now, _done[_now])
	_now = ""

## The studio: one key light, one lamp behind, a dark wall.
func _sit() -> void:
	if _view == null:
		_view = SubViewport.new()
		_view.size = SIZE
		_view.own_world_3d = true
		_view.msaa_3d = Viewport.MSAA_4X
		_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(_view)
		_stage = Node3D.new()
		_view.add_child(_stage)
		var world := WorldEnvironment.new()
		world.environment = Environment.new()
		world.environment.background_mode = Environment.BG_COLOR
		world.environment.background_color = Color("#1A1613")
		world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		world.environment.ambient_light_color = Color("#8A93A8")
		world.environment.ambient_light_energy = 0.55
		world.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
		_view.add_child(world)
		for l: Array in [[Vector3(-1.1, 2.4, 1.6), Color("#FFE2BE"), 3.4], [Vector3(1.2, 2.2, -1.0), Color("#FF9A4A"), 4.0]]:
			var lamp := OmniLight3D.new()
			lamp.position = l[0]
			lamp.light_color = l[1]
			lamp.light_energy = l[2]
			lamp.omni_range = 5.0
			_view.add_child(lamp)
		_camera = Camera3D.new()
		_camera.fov = 20.0
		_view.add_child(_camera)
	for c in _stage.get_children():
		c.queue_free()
	var gender: String = Cast.entry(_now).get("gender", "f")
	var figure := Cast.instantiate(_now)
	_stage.add_child(figure)
	Cast.pose(figure, Cast.clips(gender).get_animation("idle_a"), 0.4)
	var head := figure.get_bone_global_pose(figure.find_bone("Bip01 Head")).origin
	_camera.look_at_from_position(head + Vector3(-0.38, 0.10, 1.50), head + Vector3(0.0, 0.055, 0.02))
