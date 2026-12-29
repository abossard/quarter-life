extends Node
## The whole of Sfx without ears: every id has its files, every id that somebody asks for exists, players come and go.

const BUSES: Array[String] = ["Master", "Music", "Ambience", "Far", "World", "UI", "Speech", "Voice", "Phone", "PA", "Announcer", "Mic"]

func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame

func _speech(seconds: float) -> AudioStreamWAV:
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = 24000
	var data := PackedByteArray()
	data.resize(int(24000 * seconds) * 2)
	for i in data.size() / 2:
		var t := i / 24000.0
		data.encode_s16(i * 2, int(9000.0 * sin(t * 1100.0) * maxf(0.0, sin(t * TAU * 1.6))))
	s.data = data
	return s

func test_every_sound_has_its_files() -> String:
	if Sfx.ids().size() < 100:
		return "only %d sounds in the list" % Sfx.ids().size()
	for id: String in Sfx.ids():
		for file: String in Sfx._list[id]["files"]:
			var s := Sfx.stream_of(file, Sfx._list[id]["loop"])
			if s == null:
				return "no stream for " + file
			if absf(s.get_length() - float(Sfx._list[id]["seconds"])) > 0.3 and not Sfx._list[id]["files"].size() > 1:
				return "%s is %.2f s long, the list says %.2f" % [file, s.get_length(), Sfx._list[id]["seconds"]]
	return ""

## Reads the scripts of the game: whoever calls Sfx.play("something") gets something.
func test_every_id_in_the_code_exists() -> String:
	var asked := RegEx.create_from_string("Sfx\\.play(?:_at|_loop|_afar)?\\(([^)\\n]*)")
	var quoted := RegEx.create_from_string("\"([a-z][a-z_0-9]+)\"")
	var missing := PackedStringArray()
	for file in _scripts("res://"):
		if "/tests/" in file:
			continue
		for call in asked.search_all(FileAccess.get_file_as_string(file)):
			var args := call.get_string(1)
			if "\" +" in args:
				continue       # an id that is put together; the tests of its module know the parts
			for id in quoted.search_all(args.get_slice(",", 0)):
				if not Sfx.has(id.get_string(1)):
					missing.append("%s in %s" % [id.get_string(1), file])
	return "" if missing.is_empty() else "no such sound: " + ", ".join(missing)

func test_places_and_pieces_use_known_sounds() -> String:
	for theme in Palette.THEMES:
		if not Sfx.places.PLACES.has(theme):
			return "no air for " + theme
		if not Sfx.cues.PIECES.has(theme):
			return "no pieces for " + theme
	for place: Dictionary in Sfx.places.PLACES.values():
		if not Sfx.has(place["bed"]):
			return "no bed " + place["bed"]
		for row: Array in place["now_and_then"]:
			if not Sfx.has(row[0]):
				return "no sound " + row[0]
	for rows: Array in Sfx.cues.PIECES.values():
		for row: Array in rows:
			if not Sfx.has(row[0]):
				return "no piece " + row[0]
	return ""

func test_what_one_hears_from_a_desk() -> String:
	var long_ago := Store.now_ms() - 3600000.0
	var cases := [
		[{"state": "working", "state_since": long_ago}, ["typing", "typing_slow", "typing_fast"]],
		[{"state": "idle", "state_since": long_ago}, ["snore", "breath_sleep"]],
		[{"state": "idle", "state_since": Store.now_ms()}, [""]],
		[{"state": "needs_input", "state_since": long_ago}, [""]],
		[{}, [""]],
	]
	for row: Array in cases:
		for window in ["@1", "@2", "@3", "@4"]:
			var id := Sfx.cues.desk_loop(window, row[0])
			if not (row[1] as Array).has(id) or (id != "" and not Sfx.has(id)):
				return "%s sounds like \"%s\"" % [row[0], id]
	return ""

func test_steps_know_their_floor() -> String:
	var want := {"stone": "stone", "monastery_stone_floor": "stone", "dark_wooden_planks": "wood", "metal_grate_rusty": "grate", "blue_metal_plate": "metal",
		"dirty_carpet": "carpet", "large_grey_tiles": "tile", "concrete": "tile", "gravel_road": "gravel", "": "stone"}
	for surface: String in want:
		if Sfx.floor_of(surface) != want[surface]:
			return "%s sounds like %s" % [surface, Sfx.floor_of(surface)]
		if not Sfx.has("step_" + Sfx.floor_of(surface)):
			return "no step for " + surface
	return ""

func test_buses_and_the_silent_microphone() -> String:
	for i in BUSES.size():
		if AudioServer.get_bus_name(i) != BUSES[i]:
			return "bus %d is %s, not %s" % [i, AudioServer.get_bus_name(i), BUSES[i]]
		if i > 0 and AudioServer.get_bus_index(AudioServer.get_bus_send(i)) >= i:
			return BUSES[i] + " sends to a bus that is mixed before it"
	var mic := AudioServer.get_bus_index(&"Mic")
	if not AudioServer.is_bus_mute(mic):
		return "one hears the microphone"
	if not AudioServer.get_bus_effect(mic, 0) is AudioEffectCapture:
		return "the recorder finds no capture on the bus of the microphone"
	return ""

func test_volumes_follow_the_settings() -> String:
	var was := Settings.volume_music
	Settings.volume_music = 0.5
	Settings.changed.emit("volume_music")
	var half := AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"Music"))
	Settings.volume_music = 0.0
	Settings.changed.emit("volume_music")
	var none := AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"Music"))
	Settings.volume_music = was
	Settings.changed.emit("volume_music")
	return "" if half < -5.0 and half > -17.0 and none <= -80.0 else "half is %.1f dB, none %.1f dB" % [half, none]

func test_a_loop_lives_as_long_as_its_node() -> String:
	var node := Node3D.new()
	add_child(node)
	var p := Sfx.play_loop("machine_hum", node, 0.0, Vector3(0, 1, 0))
	await _wait(3)
	if p == null or not p.playing:
		return "the loop does not run"
	node.position = Vector3(3, 0, 0)
	await _wait(2)
	if p.global_position.distance_to(Vector3(3, 1, 0)) > 0.01:
		return "it stayed behind at %s" % p.global_position
	node.queue_free()
	await get_tree().create_timer(0.4).timeout
	return "the loop outlives its node" if is_instance_valid(p) else ""

func test_a_loop_waits_for_its_node() -> String:
	var node := Node3D.new()
	var p := Sfx.play_at("phone_ring", node, 0.0, true)
	await _wait(3)
	if not is_instance_valid(p) or p.playing:
		node.free()
		return "it rings before the phone stands anywhere"
	add_child(node)
	await _wait(3)
	var rings := p.playing
	Sfx.stop(p, 0.05)
	await get_tree().create_timer(0.3).timeout
	node.queue_free()
	if not rings:
		return "it never rang"
	return "it does not stop" if is_instance_valid(p) else ""

func test_many_sounds_at_once() -> String:
	var node := Node3D.new()
	add_child(node)
	var before := Sfx.get_child_count()
	for i in 120:
		Sfx.play_at("spark", node)
		Sfx.play("ui_move")
	await _wait(2)
	node.queue_free()
	return "" if Sfx.get_child_count() == before else "players pile up"

func test_speech_goes_on_when_one_walks_away() -> String:
	var far := Node3D.new()
	add_child(far)
	far.position = Vector3(500, 0, 0)
	var said := Sfx.speak_at(Sfx.stream_of("ui_focus_1", false), far, "face")
	var hum := Sfx.play_loop("machine_hum", far)
	var end := Time.get_ticks_msec() + 3000       # on a busy machine it takes more frames until it has started
	while not hum.stream_paused and Time.get_ticks_msec() < end:
		await get_tree().process_frame
	var wrong := "speech paused out of reach" if is_instance_valid(said) and said.stream_paused else ""
	if not hum.stream_paused:
		wrong = "a loop does not rest out of reach"
	far.queue_free()
	return wrong

func test_voices() -> String:
	var node := Node3D.new()
	add_child(node)
	if Sfx.speak_at(null, node) != null:
		return "nothing speaks"
	var styles := {"face": &"Voice", "phone_far": &"Phone", "pa": &"PA"}
	for style: String in styles:
		var p := Sfx.speak_at(_speech(0.3), node, style)
		await _wait(2)
		if p == null or not p.playing or p.bus != styles[style]:
			return style + " does not speak on its bus"
		p.stop()        # as Character.stop_speaking does
		await _wait(3)
		if is_instance_valid(p):
			return style + " leaves its player behind"
	node.queue_free()
	return ""

func test_the_chopper_keeps_all_words() -> String:
	var said := _speech(4.0)       # sin(1.6 Hz) over 4 s gives seven humps
	var blind := Sfx.Chopper.chop(said)
	var told := Sfx.Chopper.chop(said, "one two three, four five six seven")
	for s: AudioStream in [blind, told]:
		if s == said or s.get_length() < 2.0 or s.get_length() > 7.0:
			return "%.1f s became %.1f s" % [said.get_length(), s.get_length()]
	var env := Sfx.Chopper.loudness((told as AudioStreamWAV).data, 24000)
	var words := 0
	var quiet := true
	for v in env:
		if v > -20.0 and quiet:
			words += 1
		quiet = v < -35.0 if not quiet else v <= -20.0
	return "" if words == 7 else "seven words became %d" % words

func test_the_score_follows_the_tension() -> String:
	var s := Sfx.score
	if s.level_at("music_tense", 0.0) > 0.0 or s.level_at("music_tense", 1.0) < 0.9 or s.level_at("music_bells", 1.0) > 0.0:
		return "wrong stems"
	Sfx.set_mood(0.5)
	await _wait(3)
	if s._player == null or not s._player.playing:
		return "no music"
	Sfx.set_mood(0.0)
	s.cut()
	await _wait(3)
	return "the music goes on" if s._player.playing else ""

func test_rooms_change_the_echo() -> String:
	Sfx.set_room("archive", 20.0)
	await get_tree().create_timer(1.2).timeout
	var i := AudioServer.get_bus_index(&"World")
	var dry := (AudioServer.get_bus_effect(i, 0) as AudioEffectReverb).room_size
	Sfx.set_room("gallery", 28.0)
	await get_tree().create_timer(1.2).timeout
	var wide := (AudioServer.get_bus_effect(i, 0) as AudioEffectReverb).room_size
	return "" if wide > dry + 0.3 else "room size %.2f in the archive, %.2f in the gallery" % [dry, wide]

func _scripts(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for d in DirAccess.get_directories_at(dir):
		if not d.begins_with(".") and d != "assets":
			out.append_array(_scripts(dir.path_join(d)))
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	return out
