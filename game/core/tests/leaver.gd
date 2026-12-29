extends SceneTree
## A game that ends, for test_leave.gd. With --plainly it hangs as long as Godot has the fault:
##   godot --headless --path game --script res://core/tests/leaver.gd -- [--queue=12] [--stuck] [--window] [--plainly]

var _gate := Semaphore.new()

func _initialize() -> void:
	_go.call_deferred()

func _go() -> void:
	var args := OS.get_cmdline_user_args()
	if "--window" in args:
		# The whole game, still loading, as when somebody presses the button of the window.
		root.add_child((load("res://boot/main.tscn") as PackedScene).instantiate())
		await process_frame
		root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
		root.close_requested.emit()
		return
	if "--stuck" in args:
		for i in 12:
			WorkerThreadPool.add_task(_gate.wait)
	for a in args:
		if a.begins_with("--queue="):
			for i in int(a.trim_prefix("--queue=")):
				WorkerThreadPool.add_task(func() -> void: OS.delay_msec(100))
	if "--plainly" in args:
		quit()
	else:
		# Not by its name, which does not exist yet when this script is read.
		(load("res://core/leave.gd") as GDScript).call("game", self)
