class_name RoomFactory
extends RefCounted
## Owner: rooms module.

## theme: what the room has of its own. The look that is saved for the session comes on top.
static func create(session: Dictionary, theme: String) -> Room:
	var r := Room.new()
	r.session = session
	r.look = Looks.of(session)
	r.own_theme = theme
	r.theme = r.look["theme"] if r.look["theme"] != "" else theme
	r.accent = Looks.accent_of(session)
	r.name = "Room_" + str(session.get("name", "x")).validate_node_name()
	return r

## The theme's node, or the plain guard room when there is no such theme or it does not load.
static func make_theme(id: String) -> RoomTheme:
	var path := "res://rooms/themes/%s.gd" % id
	if id.is_valid_identifier() and ResourceLoader.exists(path):
		var script := load(path) as GDScript
		if script and script.can_instantiate():
			var node: Object = script.new()
			if node is RoomTheme:
				return node
			node.free()
	return (load("res://rooms/themes/guard_room.gd") as GDScript).new()
