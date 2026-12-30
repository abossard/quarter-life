extends SceneTree
## Writes the licences of the engine and of all that it contains into a file: godot --headless --script licences.gd -- FILE

func _init() -> void:
	var out := "Godot Engine\n\n" + Engine.get_license_text().strip_edges() + "\n\n\nWhat it contains\n"
	for part: Dictionary in Engine.get_copyright_info():
		out += "\n%s\n" % part["name"]
		for piece: Dictionary in part["parts"]:
			for line: String in piece["copyright"]:
				out += "  Copyright %s\n" % line
			out += "  Licence: %s\n" % piece["license"]
	var texts := Engine.get_license_info()
	for id: String in texts:
		out += "\n\n%s\n\n%s\n" % [id, str(texts[id]).strip_edges()]
	var file := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	file.store_string(out)
	file.close()
	quit()
