extends SceneTree
## Says which token a game gets, for test_net.gd.

func _initialize() -> void:
	_go.call_deferred()

func _go() -> void:
	var token: String = (load("res://net/net.gd") as GDScript).call("first_token")
	printerr("token '%s', then '%s'" % [token, OS.get_environment("QUARTERLIFE_TOKEN")])
	quit()
