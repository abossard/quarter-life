class_name CharacterFactory
extends RefCounted
## Owner: characters module.

static func create(window: Dictionary) -> Character:
	var c := Character.new()
	c.window_id = window.get("id", "")
	c.apply(window.get("agent", {}))
	return c

## Loads the shared animation libraries and the avatars in use. Await it during the loading screen.
static func preload_for(_agents: Array) -> void: pass
