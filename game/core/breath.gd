class_name Breath
extends RefCounted
## Long work in small pieces, so that no frame has to wait for it. In a browser everything runs on one thread, and there the
## same work takes about three times as long.
##
##   for part in parts:
##       build(part)
##       await Breath.take()          goes on at once while there is time left in this frame

## Milliseconds of work in one frame. While the keep is built only the loading screen has to move; later a person walks.
const LOADING := 40.0
const WALKING := 8.0

static var budget := LOADING
static var _frame := -1
static var _since := 0

static func take() -> void:
	var now := Time.get_ticks_usec()
	if Engine.get_process_frames() != _frame:
		# The first pause in this frame. What came before it is not known, so the frame has had its share.
		_frame = Engine.get_process_frames()
		_since = now
		await _next()
	elif now - _since > budget * 1000.0:
		await _next()

## Several things can be built at the same time. They share the time of a frame: who finds it used up waits for the next one.
static func _next() -> void:
	while true:
		await (Engine.get_main_loop() as SceneTree).process_frame
		if Engine.get_process_frames() != _frame:
			_frame = Engine.get_process_frames()
			_since = Time.get_ticks_usec()
			return
		if Time.get_ticks_usec() - _since <= budget * 1000.0:
			return
