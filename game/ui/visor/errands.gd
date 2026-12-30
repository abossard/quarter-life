extends "res://ui/visor/mark.gd"
## What you have asked for and how far it is. One row for each question that is on its way.

const STEPS := ["queued", "taken", "working", "answered"]
const LABELS := ["QUEUED", "TAKEN", "WORKING", "ANSWERED"]
const WIDTH := 322.0

var _rows: Array[Dictionary] = []   ## {req, window, text, status, detail, age, left}

func track(req: String, window: String, s: String) -> void:
	_rows.push_front({"req": req, "window": window, "text": s, "status": "queued", "detail": "", "age": 0.0, "left": -1.0})
	if _rows.size() > 3:
		_rows.resize(3)

func set_status(req: String, status: String, detail: String) -> void:
	for r in _rows:
		if r["req"] == req:
			r["status"] = status
			r["detail"] = detail
			r["age"] = 0.0
			if status in ["answered", "failed"]:
				r["left"] = 9.0

func drop(req: String) -> void:
	_rows = _rows.filter(func(r: Dictionary) -> bool: return r["req"] != req)
	queue_redraw()

func status_of(req: String) -> String:
	for r in _rows:
		if r["req"] == req:
			return r["status"]
	return ""

## Where they lie on the glass, or an empty one.
func place() -> Rect2:
	var n := mini(_rows.size(), 1 if tight() else 3)
	var high := n * 92.0 - 8.0
	return Rect2(32.0, size.y - (138.0 if not tight() else 64.0) - high, WIDTH, high) if n > 0 else Rect2()

func _process(delta: float) -> void:
	if _rows.is_empty():
		return
	for i in range(_rows.size() - 1, -1, -1):
		_rows[i]["age"] += delta
		if _rows[i]["left"] > 0.0:
			_rows[i]["left"] -= delta
			if _rows[i]["left"] <= 0.0:
				_rows.remove_at(i)
	queue_redraw()

func _draw() -> void:
	var y := size.y - (150.0 if not tight() else 76.0)
	for r in _rows.slice(0, 1 if tight() else 3):
		var x := 40.0
		var bad: bool = r["status"] in ["failed", "stalled"]
		var color := Glass.RED if bad else Glass.ORANGE
		var a := clampf(r["left"], 0.0, 1.0) if r["left"] > 0.0 else 1.0
		Glass.plate(self, Rect2(x - 8, y - 72, WIDTH, 84), 12, Color(0.02, 0.016, 0.012, 0.6 * a), Glass.fade(Glass.FAINT, a))
		var to := "YOU ASKED " + Words.both_names(r["window"]).to_upper()
		if Glass.measure(Glass.RAJ_BOLD, to, 21) > WIDTH - 30:
			to = "YOU ASKED " + Store.name_of(r["window"]).to_upper()
		Glass.text(self, Glass.RAJ_BOLD, Vector2(x + 6, y - 48), Glass.fit(Glass.RAJ_BOLD, to, 21, WIDTH - 30), 21, Glass.fade(color, a))
		Glass.text(self, Glass.RAJ, Vector2(x + 6, y - 25), Glass.fit(Glass.RAJ, "“%s”" % r["text"], 21, WIDTH - 30), 21, Glass.fade(Glass.PALE, a))
		if bad:
			var why := str(r["status"]).to_upper() + ("  " + str(r["detail"]) if r["detail"] != "" else "")
			Glass.text(self, Glass.RAJ_BOLD, Vector2(x + 6, y), Glass.fit(Glass.RAJ_BOLD, why, 20, WIDTH - 30), 20, Glass.fade(color, a))
		else:
			_steps(Vector2(x + 6, y - 6), STEPS.find(r["status"]), a)
		y -= 92

func _steps(at: Vector2, now: int, a: float) -> void:
	var w := (WIDTH - 40) / 4.0
	for i in 4:
		var x := at.x + i * w
		var c := Glass.ORANGE if i <= now else Glass.FAINT
		if i == now and now < 3:
			c = Glass.fade(c, Glass.beat(6.0, 0.2))
		draw_rect(Rect2(x, at.y - 4, w - 6, 4), Glass.fade(c, a))
		if i == now:
			Glass.text(self, Glass.RAJ_BOLD, Vector2(x, at.y + 15), LABELS[i], 16, Glass.fade(c, a))
