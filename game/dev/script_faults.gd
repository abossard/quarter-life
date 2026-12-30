class_name ScriptFaults
extends Logger
## Hears every error of scripts and of the engine. A test that dies of a script error answers nothing, and nothing would look like good;
## a mesh or a picture that the engine refuses is simply not there. Only the stand-in for a renderer, when there is no display, may say what it likes.

var _lock := Mutex.new()
var _heard := PackedStringArray()

func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, traces: Array[ScriptBacktrace]) -> void:
	if type != ERROR_TYPE_SCRIPT and (type != ERROR_TYPE_ERROR or "rendering/dummy/" in file):
		return
	var at := "%s:%d in %s" % [file, line, function]
	for t in traces:
		if t.get_frame_count() > 0:
			at = "%s:%d in %s" % [t.get_frame_file(0), t.get_frame_line(0), t.get_frame_function(0)]
			break
	_lock.lock()
	_heard.append("%s (%s)" % [rationale if rationale != "" else code, at])
	_lock.unlock()

## What was heard since the last time.
func take() -> PackedStringArray:
	_lock.lock()
	var out := _heard
	_heard = PackedStringArray()
	_lock.unlock()
	return out
