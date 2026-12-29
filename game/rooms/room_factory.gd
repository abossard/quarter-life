class_name RoomFactory
extends RefCounted
## Owner: rooms module.

static func create(session: Dictionary, theme: String) -> Room:
	var r := Room.new()
	r.session = session
	r.theme = theme
	r.accent = Palette.accent_of(session)
	r.name = "Room_" + str(session.get("name", "x")).validate_node_name()
	return r
