extends RefCounted
## Which mail becomes which call.

const Plan := preload("res://director/call_plan.gd")

var _never := func(_x: Variant) -> bool: return false
var _same := func(_x: Variant) -> float: return 1.0

func _mail(from: String, to: String, text: String, more := {}) -> Dictionary:
	return {"kind": "message", "session": "s", "from": {"kind": "agent", "window": from, "name": from}, "to": {"kind": "agent", "window": to, "name": to}, "text": text}.merged(more, true)

func test_burst_is_one_call() -> String:
	var p := Plan.new()
	for i in 5:
		p.add(_mail("a", "b", "Message %d." % i), i)
	p.add(_mail("a", "c", "Other"), 5.0)
	if p.waiting.size() != 2:
		return "%d calls" % p.waiting.size()
	var c := p.next(6.0, _never, _never, _same)
	var texts := c.texts()
	if c.to["window"] != "b" or texts != (["Five messages for you. The last one.", "Message 4."] as Array[String]):
		return "%s" % [texts]
	return ""

func test_two_are_read_short() -> String:
	var p := Plan.new()
	p.add(_mail("a", "b", "First. " + "word ".repeat(60)), 0.0)
	p.add(_mail("a", "b", "Second."), 0.0)
	var texts := p.waiting[0].texts()
	if texts.size() != 2 or texts[0].length() > Plan.SHORT + 12 or texts[1] != "Second.":
		return "%s" % [texts]
	return ""

func test_reply_joins_the_running_call() -> String:
	var p := Plan.new()
	p.add(_mail("a", "b", "Question?"), 0.0)
	var c := p.next(0.0, _never, _never, _same)
	if p.add(_mail("b", "a", "Answer."), 1.0) != c or not c.lines[1]["back"]:
		return "the reply did not join"
	c.open = false
	if p.add(_mail("b", "a", "Late."), 2.0) == c or p.waiting.size() != 1:
		return "it joined a call that is over"
	if c.texts() != (["Question?"] as Array[String]):
		return "the caller says the reply: %s" % [c.texts()]
	return ""

func test_order_and_people() -> String:
	var p := Plan.new()
	p.add(_mail("a", "b", "1"), 0.0)
	p.add(_mail("c", "a", "2"), 1.0)      # a has a call that is older
	p.add(_mail("d", "e", "3"), 2.0)
	var on := func(w: String) -> bool: return p.is_on_line(w)
	var first := p.next(3.0, on, _never, _same)
	var second := p.next(3.0, on, _never, _same)
	if first.from["window"] != "a" or second.from["window"] != "d" or p.next(3.0, on, _never, _same) != null:
		return "wrong order"
	p.finish(first)
	var third := p.next(4.0, on, _never, _same)
	if third == null or third.from["window"] != "c":
		return "the last one never comes"
	return ""

func test_a_busy_person_keeps_their_order() -> String:
	var p := Plan.new()
	p.add(_mail("a", "b", "1"), 0.0)
	p.add(_mail("a", "c", "2"), 1.0)
	# b is busy. a must not call c first, because the message to b is older.
	if p.next(2.0, func(w: String) -> bool: return w == "b", _never, _same) != null:
		return "a called c before b"
	return ""

func test_old_mail_goes_to_the_log() -> String:
	var p := Plan.new()
	p.add(_mail("a", "b", "old"), 0.0)
	p.add(_mail("c", "d", "new"), Plan.STALE - 5.0)
	var c := p.next(Plan.STALE + 1.0, _never, _never, _same)
	if c == null or c.from["window"] != "c" or p.dropped != 1 or not p.waiting.is_empty():
		return "dropped %d, waiting %d" % [p.dropped, p.waiting.size()]
	for i in 60:
		p.add(_mail("a%d" % i, "b%d" % i, "x"), 100.0)
	return "" if p.waiting.size() <= Plan.MOST_WAITING else "the queue grows without end"

func test_kinds() -> String:
	var p := Plan.new()
	var cases := [
		[_mail("a", "b", "x"), Plan.PHONE],
		[_mail("a", "b", "x", {"to": null}), Plan.NOTICE],
		[_mail("a", "b", "x", {"kind": "notice", "to": null, "from": {"kind": "system", "window": "", "name": "TUIOS"}}), Plan.NOTICE],
		[_mail("a", "b", "x", {"to": {"kind": "human", "window": "", "name": "you"}}), Plan.RADIO],
		[_mail("a", "b", "x", {"from": {"kind": "remote", "window": "", "name": "ada on moon"}}), Plan.INBOUND],
		[_mail("a", "b", "x", {"from": {"kind": "human", "window": "", "name": "you"}}), Plan.INBOUND],
	]
	for c: Array in cases:
		var call := p.add(c[0], 0.0)
		if call == null or call.kind != c[1]:
			return "wrong kind for %s" % [c[0]]
	if p.add(_mail("a", "b", "  "), 0.0) != null or p.add({"text": "x"}, 0.0) != null:
		return "empty mail became a call"
	return "" if p.add(_mail("x", "y", "", {"subject": "just this"}), 0.0).texts()[0] == "just this" else "the subject is lost"
