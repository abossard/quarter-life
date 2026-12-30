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
## A weak graphics card draws the loading screen for longer than that. Then the work gets as much time as the picture took, up to this:
## otherwise the castle would spend its start on pictures of its start.
const LONGEST := 400.0

static var budget := LOADING
static var _frame := -1
static var _since := 0
static var _paused := 0          ## when the work of the last frame ended
static var _drawn := 0.0         ## milliseconds from there to the next frame

static func _share() -> float:
	return clampf(_drawn, budget, LONGEST) if budget >= LOADING else budget

static func take() -> void:
	var now := Time.get_ticks_usec()
	if Engine.get_process_frames() != _frame:
		# The first pause in this frame. What came before it is not known, so the frame has had its share.
		_frame = Engine.get_process_frames()
		_since = now
		await _next()
	elif now - _since > _share() * 1000.0:
		await _next()

## Several things can be built at the same time. They share the time of a frame: who finds it used up waits for the next one.
static func _next() -> void:
	_paused = Time.get_ticks_usec()
	while true:
		await (Engine.get_main_loop() as SceneTree).process_frame
		if Engine.get_process_frames() != _frame:
			_frame = Engine.get_process_frames()
			_since = Time.get_ticks_usec()
			_drawn = (_since - _paused) / 1000.0
			return
		if Time.get_ticks_usec() - _since <= _share() * 1000.0:
			return
		_paused = Time.get_ticks_usec()
