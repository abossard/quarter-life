class_name Leave
## The way out of the game.
##
## Godot 4.8 waits forever at its exit when background work of low priority is still queued: a worker thread that finds the
## queue full at that moment is never asked again whether it is done. Pipelines are such work, and a room that was just seen
## for the first time leaves many behind. So nothing new is drawn, what is queued runs out, and then the engine may go.

const PATIENCE := 5.0          ## seconds that the queue may take
const FILM_PATIENCE := 120.0   ## a film that is cut off cannot be played
const WORD := "QUARTERLIFE LEAVES"   ## tells the bridge that this is no crash, whatever comes. See docs/PROTOCOL.md

static var _going := false

static func game(tree: SceneTree, code := 0) -> void:
	if _going:
		return
	_going = true
	# On stderr, which is never held back in a buffer.
	printerr(WORD)
	RenderingServer.render_loop_enabled = false
	# No news from TUIOS and nobody who loads something: from now on nothing may start that needs a worker thread.
	Net.set_process(false)
	tree.paused = true
	var patience := FILM_PATIENCE if OS.has_feature("movie") else PATIENCE
	if await runs_out(tree, patience):
		tree.quit(code)
		return
	printerr("Something still runs after %s seconds. The game ends without it." % patience)
	OS.kill(OS.get_process_id())

## Waits until the queue is empty. False if that takes longer than so many seconds.
static func runs_out(tree: SceneTree, seconds: float) -> bool:
	# The queue goes in order, so this one is the last.
	var last := WorkerThreadPool.add_task(func() -> void: pass, false, "Last out")
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not WorkerThreadPool.is_task_completed(last):
		if Time.get_ticks_msec() > end:
			return false
		await tree.process_frame
	WorkerThreadPool.wait_for_task_completion(last)
	return true
