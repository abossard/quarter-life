class_name CharacterFactory
extends RefCounted
## Makes people. Owner: characters module. Avatars, materials and clips are shared; only skeleton and mixer are their own.

static func create(window: Dictionary) -> Character:
	var c := Character.new()
	c.setup(window)
	return c

## Loads the shared animation libraries and the avatars in use. Await it during the loading screen.
## agents: windows with an agent (Store.agents()), or avatar ids.
static func preload_for(agents: Array) -> void:
	var ids := {}
	for a: Variant in agents:
		# Somebody that the roster does not know is played by somebody else.
		ids[a if a is String and not Cast.entry(a).is_empty() else Cast.avatar_for({"id": a} if a is String else a)] = true
	var paths := PackedStringArray()
	for id: String in ids:
		paths.append(Cast.scene_path(id))
		paths.append_array(Cast.texture_paths(id))
		var clips := Cast.clips_path(Cast.entry(id)["gender"])
		if not paths.has(clips):
			paths.append(clips)
	await _load_all(paths)
	for id: String in ids:
		var skeleton := Cast.instantiate(id)   # puts the scene and its materials into the cache
		skeleton.free()
	Cast.pores()

## Holds what was loaded until someone uses it.
static var _kept := {}

static func _load_all(paths: PackedStringArray) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var waiting := PackedStringArray()
	for p in paths:
		if not _kept.has(p) and ResourceLoader.load_threaded_request(p, "", true) == OK:
			waiting.append(p)
	while not waiting.is_empty():
		for i in range(waiting.size() - 1, -1, -1):
			var status := ResourceLoader.load_threaded_get_status(waiting[i])
			if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				continue
			if status == ResourceLoader.THREAD_LOAD_LOADED:
				_kept[waiting[i]] = ResourceLoader.load_threaded_get(waiting[i])
			waiting.remove_at(i)
		await tree.process_frame
