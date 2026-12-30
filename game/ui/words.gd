extends RefCounted
## People and their work in words, for the card, the directory, the subtitles and the call log. Names that were given come
## first; the name that TUIOS knows is always there as well.

const DECADES := {2: "twenties", 3: "thirties", 4: "forties", 5: "fifties", 6: "sixties", 7: "seventies", 8: "eighties"}
const NEW_HOUR := 3600000.0

static func own(window: String) -> Dictionary:
	return Store.manager if window == "manager" else Store.agent(window)

static func title_of(window: String) -> String:
	return str(own(window).get("title", "")).strip_edges() if window != "manager" else "Keeper of the Multiplex"

## The name in TUIOS, when it is not the one that is shown anyway.
static func real_name(window: String) -> String:
	if window == "manager":
		return ""
	var real := str(Store.agent(window).get("name", ""))
	return "" if real == "" or real.to_lower() == Store.name_of(window).to_lower() else real

## "Ada Rebound (builder)".
static func both_names(window: String) -> String:
	var real := real_name(window)
	return Store.name_of(window) + (" (%s)" % real if real != "" else "")

## What the room is called, and its name in TUIOS when it is another: "The Tannery (payments)".
static func room(session: Dictionary) -> String:
	if session.is_empty():
		return ""
	var given := Looks.name_of(session)
	var real := Looks.real_name_of(session)
	return given if given.to_lower() == real.to_lower() else "%s (%s)" % [given, real]

## "in their late forties", or "" when nobody ages here.
static func age(agent: Dictionary) -> String:
	if not Settings.aging or float(agent.get("since", 0)) <= 0.0:
		return ""
	if Store.now_ms() - float(agent["since"]) < NEW_HOUR / 12.0:
		return "new here"
	var years := People.age_of(agent)
	var decade := clampi(int(years / 10.0), 2, 8)
	var part: String = ["early", "mid", "late"][clampi(int(fmod(years, 10.0) / 3.4), 0, 2)]
	return "in %s %s %s" % [possessive(agent), part, DECADES[decade]]

## How long the session of somebody has run.
static func served(agent: Dictionary) -> String:
	var ms := Store.now_ms() - float(agent.get("since", 0))
	if float(agent.get("since", 0)) <= 0.0 or ms < 0.0:
		return ""
	var minutes := int(ms / 60000.0)
	if minutes < 60:
		return "%d min on duty" % minutes
	if minutes < 60 * 48:
		return "%d h on duty" % (minutes / 60)
	return "%d days on duty" % (minutes / 1440)

static func possessive(agent: Dictionary) -> String:
	var p := str(agent.get("pronouns", "")).to_lower()
	return {"she": "her", "he": "his"}.get(p.get_slice("/", 0), "their")

## What TUIOS knows of the work at a desk: [{"kind", "text"}], the most pressing first. kind: "held" "task" "port" "branch" "exit".
static func work_of(window: String) -> Array[Dictionary]:
	var w := Store.window(window)
	var s := Store.session(str(w.get("session", "")))
	var out: Array[Dictionary] = []
	var hold := hold_of(window)
	if hold != "":
		out.append({"kind": "held", "text": hold})
	for t: Dictionary in s.get("tasks", []):
		if str(t.get("window", "")) == window and not t.get("state", "") in ["done", "dropped"]:
			var line := "%s: %s" % [str(t.get("state", "")), str(t.get("title", ""))]
			if str(t.get("blocked", "")) != "":
				line += " (stuck: %s)" % t["blocked"]
			out.append({"kind": "task", "text": line})
	for p: Dictionary in s.get("ports", []):
		if str(p.get("window", "")) == window:
			out.append({"kind": "port", "text": ("%d %s" % [int(p.get("port", 0)), str(p.get("program", ""))]).strip_edges()})
	var branch := str(w.get("branch", s.get("branch", "")))
	if branch != "":
		out.append({"kind": "branch", "text": branch + (" · not committed" if s.get("dirty", false) else "")})
	var command: Variant = w.get("command")
	if command is Dictionary and str(command.get("line", "")) != "" and w.get("kind", "") != "agent":
		out.append({"kind": "exit", "text": ended(str(command["line"]), command.get("exit"))})
	return out

## Why one should not type here now, or "".
static func hold_of(window: String) -> String:
	var hold: Variant = Store.window(window).get("hold")
	if not hold is Dictionary or hold.is_empty():
		return ""
	var what := str(hold.get("name", ""))
	var by := str(hold.get("by", ""))
	if not Store.window(by).is_empty():
		by = both_names(by)
	var line := ("%s keeps hands off" % by if by != "" else "hands off") if what == "" else ("%s holds “%s”" % [by, what] if by != "" else "holds “%s”" % what)
	var why := str(hold.get("reason", ""))
	return line + (": " + why if why != "" else "")

## "make test: finished", "make test: failed, 2". exit is null when the shell did not say.
static func ended(line: String, exit: Variant) -> String:
	if exit == null:
		return line + ": ended"
	return line + (": finished" if int(exit) == 0 else ": failed with %d" % int(exit))
