extends RefCounted
## Decides which mail becomes which call, and when. Pure bookkeeping with a clock from outside, so that it can be tested.
##
## A burst from one person to another becomes one call. A reply that comes while the two still talk is said in the same
## call. What waited too long is dropped: the visor's log has it anyway, and a castle that reads out old mail is a bore.

const Babble := preload("res://net/babble.gd")

const STALE := 45.0        ## seconds that mail waits for a free line
const MOST_WAITING := 24
const IN_FULL := 2         ## so many mails are read out in one call; of more, only the last
const SHORT := 150         ## letters of each when there are several

## Who takes part:
##   phone    an agent calls an agent
##   inbound  the person, another machine or tuios itself calls an agent
##   notice   somebody speaks to a whole room
##   radio    an agent calls the person
enum { PHONE, INBOUND, NOTICE, RADIO }

class Call extends RefCounted:
	var kind := PHONE
	var session := ""
	var from := {}              ## {kind, window, name}
	var to := {}                ## {} for a notice
	var lines: Array[Dictionary] = []   ## {text, back: bool}; back: the one who was called says it
	var born := 0.0
	var open := true            ## more lines may join
	var report := false         ## a child tells its parent that it is done

	## The windows whose people are busy with it.
	func windows() -> Array[String]:
		var out: Array[String] = []
		for p: Dictionary in [from, to]:
			if str(p.get("window", "")) != "" and not out.has(p["window"]):
				out.append(p["window"])
		return out

	## What is said by the one who calls, from line `first` on.
	func texts(first := 0) -> Array[String]:
		var out: Array[String] = []
		var mine := lines.slice(first).filter(func(l: Dictionary) -> bool: return not l["back"])
		if mine.size() == 1:
			return [mine[0]["text"]]
		if mine.size() > IN_FULL:
			out.append("%s messages for you. The last one." % _count_word(mine.size()))
			mine = mine.slice(-1)
		for l: Dictionary in mine:
			out.append(Babble.plain(l["text"], SHORT))
		return out

	static func _count_word(n: int) -> String:
		return ["Three", "Four", "Five", "Six", "Seven", "Eight", "Nine"][n - 3] if n <= 9 else str(n)

var waiting: Array[Call] = []
var running: Array[Call] = []
var dropped := 0

## Takes a mail. Returns the call that it became part of, or null when there is nothing to say.
func add(mail: Dictionary, now: float) -> Call:
	var from: Dictionary = mail["from"] if mail.get("from") is Dictionary else {}
	var to: Dictionary = mail["to"] if mail.get("to") is Dictionary else {}
	var text := _say(mail)
	if text == "" or from.is_empty():
		return null
	var line := {"text": text, "back": false}
	var kind := kind_of(mail, from, to)
	for c in running:
		if c.open and kind == PHONE and c.kind == PHONE and _same_pair(c, from, to):
			line["back"] = c.from["window"] != from["window"]
			c.lines.append(line)
			return c
	for c in waiting:
		if c.kind == kind and c.from == from and c.to == to and c.session == mail.get("session", ""):
			c.lines.append(line)
			return c
	var call := Call.new()
	call.kind = kind
	call.session = mail.get("session", "")
	call.from = from
	call.to = to
	call.lines.append(line)
	call.born = now
	call.report = mail.get("kind", "") == "report"
	waiting.append(call)
	if waiting.size() > MOST_WAITING:
		waiting.pop_front()
		dropped += 1
	return call

static func kind_of(mail: Dictionary, from: Dictionary, to: Dictionary) -> int:
	if to.is_empty() or mail.get("kind", "") == "notice":
		return NOTICE
	if to.get("kind", "") == "human":
		return RADIO
	if from.get("kind", "") != "agent" or str(from.get("window", "")) == "":
		return INBOUND
	return PHONE

## The next call that can begin. busy(window) -> bool, crowded(call) -> bool, rank(call) -> float, less is sooner.
func next(now: float, busy: Callable, crowded: Callable, rank: Callable) -> Call:
	for i in range(waiting.size() - 1, -1, -1):
		if now - waiting[i].born > STALE:
			waiting.remove_at(i)
			dropped += 1
	var best: Call = null
	var best_rank := INF
	var taken := {}      ## of two calls for the same person the older one comes first
	for c in waiting:
		var free := true
		for w in c.windows():
			free = free and not taken.has(w) and not busy.call(w)
			taken[w] = true
		if not free or crowded.call(c):
			continue
		var r: float = rank.call(c)
		if r < best_rank:
			best = c
			best_rank = r
	if best:
		waiting.erase(best)
		running.append(best)
	return best

func finish(call: Call) -> void:
	call.open = false
	running.erase(call)

## Somebody is gone for good. Calls to them cannot happen any more; what they had to say still can.
func forget(window: String) -> void:
	waiting = waiting.filter(func(c: Call) -> bool: return c.to.get("window", "") != window)

func is_on_line(window: String) -> bool:
	return running.any(func(c: Call) -> bool: return c.windows().has(window))

static func _same_pair(c: Call, from: Dictionary, to: Dictionary) -> bool:
	var a: String = c.from.get("window", "")
	var b: String = c.to.get("window", "")
	var x := str(from.get("window", ""))
	var y := str(to.get("window", ""))
	return (a == x and b == y) or (a == y and b == x)

static func _say(mail: Dictionary) -> String:
	var text := str(mail.get("text", "")).strip_edges()
	return text if text != "" else str(mail.get("subject", "")).strip_edges()
