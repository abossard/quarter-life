extends Node
## The way out. A game that ends for real does so in a process of its own, because it would take the tests with it.

const CHILD := "res://core/tests/leaver.gd"

func test_the_queue_runs_out_first() -> String:
	var ran := [0]
	var ids: Array[int] = []
	for i in 12:
		ids.append(WorkerThreadPool.add_task(func() -> void:
			OS.delay_msec(20)
			ran[0] += 1))
	var empty: bool = await Leave.runs_out(get_tree(), 20.0)
	# All were begun. As many as may run at once can still be at their last lines.
	var left: int = 12 - ran[0]
	for id in ids:
		WorkerThreadPool.wait_for_task_completion(id)
	return "" if empty and left <= maxi(1, int(OS.get_processor_count() * 0.3)) else "%s with %d tasks to go" % [empty, left]

func test_nobody_waits_for_ever() -> String:
	var gate := Semaphore.new()
	var ids: Array[int] = []
	for i in 12:
		ids.append(WorkerThreadPool.add_task(gate.wait))
	var empty: bool = await Leave.runs_out(get_tree(), 0.2)
	gate.post(12)
	for id in ids:
		WorkerThreadPool.wait_for_task_completion(id)
	return "it says that the queue is empty" if empty else ""

## Runs CHILD and waits for its end. Returns what it said, and "hangs" or its exit code in the last line.
func _child(args: PackedStringArray) -> String:
	var line := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", CHILD, "--"])
	var p := OS.execute_with_pipe(OS.get_executable_path(), line + args, false)
	if p.is_empty():
		return "it does not start"
	var pid: int = p["pid"]
	var said := ""
	var end := Time.get_ticks_msec() + 60000
	while OS.is_process_running(pid) and Time.get_ticks_msec() < end:
		said += (p["stderr"] as FileAccess).get_as_text()
		await get_tree().create_timer(0.05, true, false, true).timeout
	if OS.is_process_running(pid):
		OS.kill(pid)
		return said + "\nhangs"
	said += (p["stderr"] as FileAccess).get_as_text()   # its last words
	return said + "\n%d" % OS.get_process_exit_code(pid)

func test_a_real_game_ends() -> String:
	var said := await _child(["--queue=12"])
	return "" if said.ends_with("\n0") and Leave.WORD + "\n" in said else said

func test_the_button_of_the_window_goes_the_same_way() -> String:
	var said := await _child(["--window"])
	return "" if said.ends_with("\n0") and Leave.WORD + "\n" in said else said

func test_a_task_that_never_ends_stops_nobody() -> String:
	var said := await _child(["--stuck"])
	return "" if Leave.WORD + "\n" in said and "ends without it" in said and not said.ends_with("hangs") else said
