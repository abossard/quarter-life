#!/usr/bin/env python3
"""Writes game/dev/fixtures/show.json, the tape of the films: a small ferry line, with every line that is spoken in them. And
evening.json, the same people in an evening that plays by itself. With --lines FILE it adds what has to be spoken for that to FILE.

`timeline` is what is there when the curtain opens, `acts` are played by the scenes in game/dev/film/ with Net.tape().cue(),
and `replies` say what comes of a sentence of the visitor. Everybody and everything in it is made up.
"""
import itertools, json, os, re, sys

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "game", "dev", "fixtures", "show.json")
NOW = 1798550000000   # the clock of the tape
HOUR = 3600000

# --- what the terminals show --------------------------------------------------------------------------------------------------

def c(h, t, b=False):
    return f"\x1b[{'1;' if b else ''}38;2;{int(h[0:2], 16)};{int(h[2:4], 16)};{int(h[4:6], 16)}m{t}\x1b[0m"

CLAUDE, GREY, WHITE, GREEN, RED, AMBER, BLUE, CYAN, VIOLET = "D77757", "888888", "FFFFFF", "4EBA65", "E05561", "FFB01E", "4796E4", "5FD7FF", "B388FF"
DOT = c(GREEN, "⏺ ")

def use(tool, what, *result):
    return [DOT + c(WHITE, tool, True) + f"({what})"] + [c(GREY, ("  ⎿  " if i == 0 else "     ") + r) for i, r in enumerate(result)]

def diff(*lines):
    return [c(GREEN if x[0] == "+" else RED if x[0] == "-" else GREY, "     " + x) for x in lines]

def claude(task, lines, busy="", ask=None):
    o = [c(CLAUDE, "╭" + "─" * 60 + "╮"), c(CLAUDE, "│ ✻ ") + c(WHITE, "Welcome to Claude Code!", True) + " " * 34 + c(CLAUDE, "│"), c(CLAUDE, "╰" + "─" * 60 + "╯"), "", c(GREY, "> ") + task, ""] + lines + [""]
    if busy:
        o += [c(CLAUDE, f"✳ {busy}… ") + c(GREY, "(42s · ↑ 3.1k tokens · esc to interrupt)"), ""]
    if ask:
        return o + ask
    return o + [c("666666", "─" * 98), "❯ ", c("666666", "─" * 98), c(AMBER, "  ⏵⏵ accept edits on") + c(GREY, " · ? for shortcuts")]

def codex(task, lines, busy=""):
    o = [c(WHITE, ">_ OpenAI Codex", True), "", c(GREY, "› ") + task, ""] + lines + [""]
    if busy:
        o += [c(WHITE, "• " + busy, True) + c(GREY, " (1m 12s • esc to interrupt)"), ""]
    return o + ["› " + c(GREY, "Ask Codex to do anything"), "", c(GREY, "  ? for shortcuts")]

def gemini(task, lines, busy=""):
    o = [c(BLUE, " ███ GEMINI", True), "", c(GREY, "> ") + task, ""] + lines + [""]
    if busy:
        o += [c(BLUE, "⠹ " + busy) + c(GREY, " (esc to cancel, 38s)")]
    return o + [c(BLUE, "╭" + "─" * 96 + "╮"), c(BLUE, "│") + " > " + c(GREY, "Type your message or @path/to/file") + " " * 59 + c(BLUE, "│"), c(BLUE, "╰" + "─" * 96 + "╯")]

def opencode(task, lines, busy=False):
    bar = c(VIOLET, " ┃ ")
    return [bar + task, ""] + ["   " + x for x in lines] + ["", c(GREY, "  ▣ Build"), bar, bar + c(GREY, "Ask anything…"), bar, c(VIOLET, " ╹" + "▀" * 94), " " + (c(VIOLET, "⬝⬝■■■■⬝⬝") + c(GREY, " esc interrupt") if busy else c(GREY, " tab agents  ctrl+p commands"))]

def sh(*lines):
    return [c("8AE234", "me@quay", True) + ":" + c("729FCF", "~/src", True) + "$ " + x if not x.startswith("|") else x[1:] for x in lines]

TABLE = ["     " + c(GREY, x) for x in ("  Quay        dep    arr", "  North       07:10  07:52", "  Lantern     08:05  08:47", "  Old Mill    09:15  09:58")]
SCREENS = {
 "w-planner": claude("check the ferry times for sunday", [DOT + "Reading the winter timetable. The clocks change that night."] + use("Read", "tables/winter.go", "Read 188 lines") + TABLE + use("Bash", "go test ./tables/...", "ok   quay/tables   0.412s")),
 "w-reviewer": claude("review the winter timetable", [DOT + "Two remarks, and one of them is about a comma.", ""] + use("Bash", "git diff main --stat", "tables/winter.go | 14 ++++--", "tables/clock.go  |  3 +-")),
 "w-times-tests": sh("go test ./...", "|ok      quay/tables      0.412s", "|ok      quay/clock       0.093s", "|ok      quay/board       1.204s", ""),
 "w-forecast": claude("why is high tide late on thursdays?", use("Grep", "time.Thursday", "tides/model.go:88") + diff(" func (m Model) High(day time.Time) Metres {", "-    if day.Weekday() == time.Thursday {", "-        return m.high.Add(time.Hour)", "-    }", "     return m.high") + [DOT + "Somebody had told the sea to come in late once a week."], "Listening to the sea"),
 "w-moon": gemini("draw the moon next to the tide table", ["✦ The moon has eight pictures and the table has nine rows.", "  I ask the moon."], "Waxing"),
 "w-tide-log": sh("tail -f tide.log", "|06:12  North      +2.41 m", "|06:13  Lantern    +2.38 m", "|06:14  Old Mill   +2.44 m", "|06:15  North      +2.43 m", ""),
 "w-hailer": codex("answer the boats within a second", ["• Edited radio/hail.go " + c(GREEN, "(+22 ") + c(RED, "-61)"), c(GREY, "  └ Removed the hold music")], "Tuning"),
 "w-relay": claude("the relay drops every ninth message", use("Bash", "go test -race ./relay/...", "WARNING: DATA RACE", "  Write at relay/queue.go:41") + [DOT + "Two writers, one queue, no manners."], "Untangling"),
 "w-pager": codex("say sorry when we are late", ["• Explored", c(GREY, "  └ Read notice.go, delay.go"), "", "• Drafted three apologies. The short one is best."]),
 "w-watch": claude("find out who calls the ticket office all day", use("Bash", "journalctl -u harbour --since tuesday | wc -l", "4,018,422") + use("Read", "harbour/retry.go", "Read 36 lines") + diff(" for {", "     if call(office) == nil { return }", " }") + [DOT + "It has no limit. It has hope."], "Counting"),
 "w-ship": claude("send the new timetable to the test quay", use("Bash", "make check", "all green, 214 tests in 9.8s") + [DOT + c(WHITE, "Bash", True) + "(make deploy ENV=staging)"], "Waiting for the tide"),
 "w-tests": claude("keep the tests honest", use("Bash", "go test -count=20 ./...", "ok   quay/harbour   9.412s") + [DOT + "Twenty times the same answer. I begin to believe it."], "Doubting"),
 "w-server": [c("8AE234", "  VITE v7.1", True) + "  ready in 312 ms", "", "  ➜  Local:   " + c(CYAN, "http://localhost:5173/"), "", c(GREY, "12:41:07") + c(CYAN, " [vite] ") + "hmr update /src/quay.tsx"],
 "w-counter": claude("one booking, two charges: find it", use("Read", "office/charge.go", "Read 97 lines") + diff("+    key := booking.ID", "+    if done.Has(key) {", "+        return nil // paid is paid", "+    }") + use("Bash", "go test ./office/...", "ok   quay/office   0.733s"), "Balancing"),
 "w-refund": opencode("explain the refund rules in one sentence", ["You get your money back.", c(GREY, "(was: eleven paragraphs)")]),
 "w-ledger": sh("psql quay", "|quay=# select count(*) from bookings;", "|  count", "| --------", "|  208411", "|(1 row)", ""),
 "w-mix": gemini("try the new price for foggy days", ["✦ Fog is free now. Nobody complained."], "Distilling"),
 "w-till": claude("the till rounds the wrong way", use("Bash", "go test ./till/...", "ok   quay/till   0.201s"), "Rounding"),
 "w-scribe": claude("write down how the harbour works", [DOT + "Chapter four. The fog horn."] + use("Write", "manual/fog-horn.md", "Wrote 61 lines"), "Dipping the pen"),
 "w-proof": claude("read it as if you were seasick", [DOT + "I read it lying down. Two sentences were too long."]),
 "w-menu": opencode("the galley menu has no soup on it", ["Edit menu.yaml  +1 -0", c(GREEN, "  + soup: yes")], True),
 "w-plants": claude("how much water does the basil need?", [DOT + "Less than the servers and more than the tests."] , "Watering"),
}

def ask_first(text):
    return [c("B1B9F9", "─" * 98), c("B1B9F9", " Bash command", True), "", "   " + c(WHITE, text), c(GREY, "   Send the timetable to the test quay"), "", " Do you want to proceed?", c("B1B9F9", " ❯ 1. Yes"), "   2. Yes, and don't ask again for make deploy", "   3. No, and tell Claude what to do differently (esc)"]

ASKING = claude("send the new timetable to the test quay", use("Bash", "make check", "all green, 214 tests in 9.8s"), ask=ask_first("make deploy ENV=staging"))
SHIPPED = claude("send the new timetable to the test quay", use("Bash", "make check", "all green, 214 tests in 9.8s") + use("Bash", "make deploy ENV=staging", "uploading tables  ████████████  100%", "test quay is up, 0 errors"), "Casting off")

# --- who is there ----------------------------------------------------------------------------------------------------------------

LABEL = {"claude-code": "Claude Code", "codex": "Codex", "gemini-cli": "Gemini CLI", "opencode": "opencode"}
SHE, HE, THEY = "she/her", "he/him", "they/them"

def agent(name, shown, title, pronouns, avatar, voice, hours, harness="claude-code", state="working", now="", **more):
    a = dict(name=name, harness=harness, harness_label=LABEL[harness], state=state, state_since=NOW - 20000, display_name=shown, title=title, pronouns=pronouns,
        avatar=avatar, voice=voice, since=NOW - int(hours * HOUR), parent="", held_by="", message="", blocked_by="", needs_you=False, unread=0, queued=0,
        finished_unread=False, subagents=[], model="", context_percent=-1, now=now)
    a.update(more)
    return a

def win(i, title, ws=1, a=None, proc="bash", **more):
    return dict(dict(id=i, session="", title=title, workspace=ws, cwd="/home/me/src", kind="agent" if a else "shell" if proc == "bash" else "process", cols=100, rows=30,
        focused=False, exited=False, process=dict(name=proc, cmdline=proc, pid=4000 + len(i)), agent=a), **more)

def ses(i, name, label, space, accent, rank, wins, **more):
    for w in wins:
        w["session"] = i
    return dict(dict(id=i, name=name, label=label, space=space, host="", accent=accent, rank=rank, dir=name, created=NOW - 90 * HOUR, attached=rank == 1,
        workspaces=[], windows=wins), **more)

def helper(i, name):
    return dict(id=i, name=name, state="working")

# Voices up to 903 are from the first model, those from 1000 on have accents of their own: Accent() in internal/voice/cast.go. The
# accents are dealt as the game deals them, and not by anybody's name.
# The name of a session decides the look of its room (Palette.theme_for), so these eight names give the eight kinds of rooms.
S = [
 ses("s-times", "timetable", "Timetable", "boats", "#4FC3F7", 1, [
  win("w-planner", "planner", 1, agent("planner", "Zuri Backoff", "Keeper of Departures", SHE, "business_female_01", 389, 3, state="idle", context_percent=38, model="opus")),
  win("w-reviewer", "reviewer", 1, agent("reviewer", "Ximena Nitpick", "Second Opinions", SHE, "female_adult_05", 430, 30, context_percent=61)),
  win("w-times-tests", "tests", 1)], branch="winter", base="main", dirty=True),
 ses("s-tides", "tides", "Tides", "boats", "#9FA8FF", 2, [
  win("w-forecast", "forecast", 1, agent("forecast", "Priya Gradient", "Reader of the Sea", SHE, "medical_female_02", 366, 9, context_percent=44)),
  win("w-moon", "moon", 1, agent("moon", "Idris Snapshot", "Moon Clerk", HE, "male_adult_15", 124, 22, "gemini-cli")),
  win("w-tide-log", "log", 1, proc="tail")]),
 ses("s-radio", "radio", "Radio", "boats", "#FF8A65", 3, [
  win("w-hailer", "hailer", 1, agent("hailer", "Ingrid Keepalive", "Voice of the Harbour", SHE, "pilot_female_01", 85, 6, "codex")),
  win("w-relay", "relay", 1, agent("relay", "Mateo Pingwell", "Untangler", HE, "male_adult_05", 789, 48)),
  win("w-pager", "pager", 1, agent("pager", "Haruka Timeout", "Apologies", SHE, "business_female_03", 691, 1, "codex", state="idle"))]),
 ses("s-infra", "infra", "Infra", "quay", "#FFB347", 4, [
  win("w-watch", "watch", 1, agent("watch", "Kwame Uptime", "Night Watch", HE, "construction_male_03", 1097, 14, context_percent=72, subagents=[helper("a1", "log reader")])),
  win("w-ship", "deploy", 1, agent("deploy", "Takumi Shipley", "Harbour Pilot", HE, "male_adult_09", 1010, 4, context_percent=52)),
  win("w-tests", "tests", 1, agent("tests", "Petra Greenlight", "Keeper of Flaky Tests", SHE, "construction_female_01", 1042, 20, context_percent=33, queued=2, unread=1),
      checkpoints=4, recording=True, hold=dict(name="quiet-harbour", by="tests", reason="No big builds, I am measuring", since=NOW - 300000, until=NOW + 600000)),
  win("w-server", "server", 1, proc="vite")],
  branch="feat/retry-limit", base="main", dirty=True,
  tasks=[dict(id="t1", title="A limit for the retry loop", state="doing", stage="doing", since=NOW - 900000, window="w-watch", by="counter"),
   dict(id="t2", title="Timetable to the test quay", state="doing", stage="doing", since=NOW - 300000, window="w-ship", by="planner"),
   dict(id="t3", title="Prove that the fog horn works", state="todo", stage="todo", since=NOW - 4000000, window="", by="scribe"),
   dict(id="t4", title="Twenty runs, one answer", state="review", stage="verify", since=NOW - 100000, window="w-tests", by="tests"),
   dict(id="t5", title="Oil the drawbridge", state="done", stage="shipped", since=NOW - 9000000, window="w-ship", by="watch")],
  ports=[dict(port=5173, window="w-server", program="vite")]),
 ses("s-tickets", "tickets", "Tickets", "office", "#7CFF9B", 5, [
  win("w-counter", "counter", 1, agent("counter", "Amara Quorum", "Ticket Office", SHE, "medical_female_01", 1080, 11, context_percent=57)),
  win("w-refund", "refunds", 1, agent("refunds", "Anton Rollback", "Money Back", HE, "medical_male_03", 176, 60, "opencode", state="idle")),
  win("w-ledger", "ledger", 1, proc="psql")]),
 ses("s-checkout", "checkout", "Checkout", "office", "#D59BFF", 6, [
  win("w-mix", "prices", 1, agent("prices", "Chiara Kerning", "Prices, All Weathers", SHE, "female_adult_12", 1088, 0.03, "gemini-cli")),
  win("w-till", "till", 1, agent("till", "Kofi Cachehit", "The Till", HE, "male_adult_12", 303, 33))]),
 ses("s-manual", "manual", "Manual", "office", "#E0B878", 7, [
  win("w-scribe", "scribe", 1, agent("scribe", "Farida Footnote", "Scribe", SHE, "female_adult_06", 75, 40, context_percent=66)),
  win("w-proof", "proof", 1, agent("proof", "Odile Errata", "Proofs and Doubts", SHE, "business_female_02", 274, 110, state="idle"))]),
 ses("s-kitchen", "kitchen", "Kitchen", "office", "#7BE0A0", 8, [
  win("w-menu", "menu", 1, agent("menu", "Mei Palette", "Soup of the Day", SHE, "chef_female_01", 12, 7, "opencode")),
  win("w-plants", "plants", 1, agent("plants", "Sam Crossref", "Basil and Servers", THEY, "female_adult_09", 629, 5))]),
]
MANAGER = dict(type="manager", mode="agent", window="manager", name="Marisol Quarterly", pronouns=SHE, avatar="business_female_01", voice=77, harness="claude-code", state="idle", detail="", choices=[])

WINDOWS = {w["id"]: w for s in S for w in s["windows"]}

REV = itertools.count(1)      # a screen with the number of the one before is not drawn again
SMALL = {"w-times-tests": (54, 15), "w-tide-log": (54, 15)}      # large letters, where a film looks at the glass

def screen(window, lines, **more):
    cols, rows = SMALL.get(window, (100, 30))
    return dict(type="screen", window=window, rev=next(REV), cols=cols, rows=rows, cursor=[0, len(lines)] if window in SMALL else [2, max(len(lines) - 3, 0)], content="\n".join(lines[-rows:]), **more)

TIMELINE = [(0.0, dict(type="hello", v=1, bridge="fixture", now=NOW, tuios=dict(connected=True, version="fixture", human=True), voice=dict(tts=True, stt=True, engine="fixture"), demo=True)),
 (0.0, dict(type="world", rev=1, sessions=S)), (0.0, MANAGER)] + [(0.1, screen(w, lines)) for w, lines in SCREENS.items()]

# --- the acts ------------------------------------------------------------------------------------------------------------------------

def mail(i, a, b, text, reply=0, kind="message"):
    party = lambda w: dict(kind="agent", window=w, name=WINDOWS[w]["agent"]["name"]) if w in WINDOWS else (dict(kind="human", window="", name="") if w == "you" else None)
    return dict(type="mail", id=i, session=WINDOWS[a]["session"], thread=reply or i, reply_to=reply, kind=kind, **{"from": party(a)}, to=party(b), subject="", text=text, at=NOW)

def says(i, text):
    return dict(type="manager_says", id=i, text=text, spoken=text, reply_to="", urgency="normal", at=NOW)

def grow(window, before, more, start, step):
    """A terminal that writes line after line."""
    return [(start + step * k, screen(window, before + more[:k + 1])) for k in range(len(more))]

ACTS = {
 "hall": [(0.0, mail(1, "w-planner", None, "Rebase, please. The main branch has moved, and it did not say where to.", kind="notice"))],
 "smoke": [(0.0, dict(window="w-relay", change=dict(state="errored", message="the relay is on fire, a little", needs_you=True)))],
 "call": [
  (0.0, mail(11, "w-counter", "w-watch", "Your retry loop works. It has called my ticket office since Tuesday."))],
 # Each answer comes while the other still speaks: then it belongs to the same call.
 "call_2": [(0.0, mail(12, "w-watch", "w-counter", "That is persistence.", reply=11, kind="reply"))],
 "call_3": [(0.0, mail(13, "w-counter", "w-watch", "That is four million calls. Give it a limit.", reply=11, kind="reply"))],
 "call_4": [(0.0, mail(14, "w-watch", "w-counter", "I will start with three.", reply=11, kind="reply"))],
 "approve": [
  (0.0, dict(window="w-ship", change=dict(state="needs_input", message="approve Bash: make deploy ENV=staging", blocked_by="approval", needs_you=True))),
  (0.0, screen("w-ship", ASKING)),
  (0.1, dict(type="prompt", window="w-ship", open=True, kind="approval", summary="Bash: make deploy ENV=staging",
   lines=["Bash(make deploy ENV=staging)", "Send the timetable to the test quay", "", "Do you want to proceed?", "❯ 1. Yes", "  2. Yes, and don't ask again for make deploy", "  3. No, and tell Claude what to do differently (esc)"],
   options=[dict(n=1, label="Yes"), dict(n=2, label="Yes, and don't ask again for make deploy"), dict(n=3, label="No, and tell Claude what to do differently")],
   actions=["approve", "approve_always", "deny"], prompt_id="p1", request_id="", risk=[], can_answer=True, why_not=""))],
 "shipped": [(0.0, screen("w-ship", SHIPPED))],
 "rooms": [
  (0.0, says("m1", "Every session gets a room. This one runs the timetable.")),
  (0.1, says("m2", "The reactor sells tickets. The laboratory sets the prices. The kitchen has a jungle.")),
  (0.2, says("m3", "I did not ask why. I only hand out the keys."))],
 "young": [(0.0, mail(21, "w-mix", "you", "This will only take a minute."))],
 "old": [(0.0, mail(22, "w-mix", "you", "Found it. It was a comma."))],
 "asleep": [(0.0, dict(window="w-till", change=dict(state="idle", message="", now="", state_since=NOW - HOUR)))],
 "desks": grow("w-times-tests", sh("go test ./..."), ["ok      quay/tables      0.412s", "ok      quay/clock       0.093s", "ok      quay/board       1.204s", "ok      quay/harbour     2.031s", "ok      quay/fog         0.118s", c(GREEN, "PASS  214 tests")], 0.4, 0.5)
  + [(3.6, dict(type="command", window="w-times-tests", line="go test ./...", exit=0, ms=3900, at=NOW)),
     (8.0, mail(31, "w-tests", None, "All green. Nobody touch anything.", kind="notice"))],
 "end": [(0.0, says("m9", "Come back soon. They work better when somebody watches."))],
}
# What the visitor says, and what comes of it. The visitor has a voice of the same engine: see VISITOR in game/dev/film/film.gd.
# Only in the films, where they stand before the right person and in the right room. In the evening anybody can say it anywhere.
REPLIES = {
 "Zuri, are the ferry times right?": dict(message="checking the ferry times", now="Bash go test ./tables/...", after=5.0,
  text="They are now. The clocks change on Sunday, and one ferry arrived before it left.",
  screens=[dict(t=0.8 + 0.7 * k, msg=screen("w-planner", claude("are the ferry times right?", lines, "Turning the clock back"))) for k, lines in enumerate([
   use("Read", "tables/winter.go", "Read 188 lines"),
   use("Read", "tables/winter.go", "Read 188 lines") + TABLE,
   use("Read", "tables/winter.go", "Read 188 lines") + TABLE + [DOT + "The 02:40 ferry arrives at 02:25. It is fast, but not that fast."],
   use("Read", "tables/winter.go", "Read 188 lines") + TABLE + use("Update", "tables/winter.go", "Updated with 1 addition and 1 removal") + diff("-    arrive := leave.Local().Add(trip)", "+    arrive := leave.Add(trip).Local()"),
   use("Read", "tables/winter.go", "Read 188 lines") + TABLE + use("Update", "tables/winter.go", "Updated with 1 addition and 1 removal") + diff("-    arrive := leave.Local().Add(trip)", "+    arrive := leave.Add(trip).Local()") + use("Bash", "go test ./tables/...", "ok   quay/tables   0.398s")])]),
 "Could the manual get a greenhouse?": dict(text="Done. Mind the paint, and please do not water the servers."),
}

def entry(t, m):
    return dict(t=round(t, 2), **m) if "change" in m else dict(t=round(t, 2), msg=m)

# --- the evening -------------------------------------------------------------------------------------------------------------------
# The same castle without a film: for the demo in a browser, where people walk about as they like. It plays by itself, and when it
# has ended the talk goes on from the top. Every line here has a recording, so nobody has to babble.

TALK = [
 [("w-counter", "w-watch", "Your retry loop works. It has called my ticket office since Tuesday."), ("w-watch", "w-counter", "That is persistence."),
  ("w-counter", "w-watch", "That is four million calls. Give it a limit."), ("w-watch", "w-counter", "I will start with three.")],
 [("w-forecast", "w-planner", "High water is at seven. Your ferry leaves at half past seven. It will touch the ground."), ("w-planner", "w-forecast", "How much of the ground?"),
  ("w-forecast", "w-planner", "Most of it."), ("w-planner", "w-forecast", "Then it leaves at six.")],
 [("w-scribe", "w-tests", "The manual says that the fog horn has three settings. What are they?"), ("w-tests", "w-scribe", "Off, on, and sorry."), ("w-scribe", "w-tests", "I will write that down.")],
 [("w-menu", "w-plants", "I need basil for forty people."), ("w-plants", "w-menu", "The basil is also the load balancer."), ("w-menu", "w-plants", "Then for thirty people.")],
 [("w-reviewer", "w-planner", "I have one comment on your change. It is four pages long."), ("w-planner", "w-reviewer", "Is any of it about the code?"), ("w-reviewer", "w-planner", "Page three.")],
 [("w-till", "w-mix", "A ticket costs nine point nine nine nine nine. Is that on purpose?"), ("w-mix", "w-till", "It was cheaper than rounding.")],
 [("w-hailer", "w-moon", "My clock says that it is yesterday. What does yours say?"), ("w-moon", "w-hailer", "Mine says full moon. I would trust neither.")],
 [("w-proof", "w-scribe", "There is a comma missing on page two hundred."), ("w-scribe", "w-proof", "Nobody reads page two hundred."), ("w-proof", "w-scribe", "I do. Every evening.")],
 [("w-refund", "w-till", "Somebody wants their money back for a ride that they enjoyed."), ("w-till", "w-refund", "On what grounds?"), ("w-refund", "w-till", "It ended.")],
 [("w-pager", "w-watch", "I am sorry to wake you. Nothing is wrong. I only wanted to know whether I can wake you."), ("w-watch", "w-pager", "You can.")],
 [("w-relay", "w-hailer", "The queue is empty. I do not trust it."), ("w-hailer", "w-relay", "Enjoy it. I give it ten minutes.")],
 [("w-plants", "w-forecast", "Will there be sun on Thursday? I ask for a tomato."), ("w-forecast", "w-plants", "Tell the tomato to plan for rain.")],
]
STUCK = ["w-ship", "w-till"]     # who needs a signature now and then; the first one is in the file
BURNS = "w-relay"                # who is on fire for a while: ACTS["smoke"]
# What people answer when a visitor says something with these words, as whole words. For everything else they say that they are on tape.
ANSWERS = [
 (["hello", "hi", "hey", "good evening", "good morning", "good afternoon", "who are you"], "Good evening. Nothing is on fire that I know of."),
 (["how is", "how's", "how are", "status", "progress", "what are you", "going"], "It goes well. Two files are done, and the third one is thinking about it."),
 (["test", "tests", "testing", "tested"], "The tests pass, all but one, and I think that the one is right."),
 (["thank", "thanks", "well done", "good job"], "You are welcome. It was four lines, and three of them were comments."),
 (["why"], "Because the old code tried again at once, and so did everybody else."),
]
PAUSE = 1.6                       # between two letters of one talk; the phone still rings, so all is said in one call

def evening():
    out, at, i = [], 9.0, 100
    for talk in TALK:
        first = i
        for k, (a, b, text) in enumerate(talk):
            out.append((at + k * PAUSE, mail(i, a, b, text, reply=0 if k == 0 else first, kind="reply" if k else "message")))
            i += 1
        at += 10.0
    out += [(34.0 + t, m) for t, m in ACTS["approve"]]
    out += [(72.0 + t, m) for t, m in ACTS["smoke"]] + [(125.0, dict(window=BURNS, change=dict(state="working", message="the fire is out", needs_you=False)))]
    out += [(88.0 + t, m) for t, m in ACTS["desks"]]
    return sorted(out, key=lambda x: x[0])

def lines():
    """Everything that has to be spoken for the evening: (voice, text)."""
    voice = lambda w: WINDOWS[w]["agent"]["voice"]
    game = lambda name: open(os.path.join(os.path.dirname(OUT), "..", "..", name), encoding="utf-8").read()
    # What the game itself says stands in the game.
    listed = lambda text, key: re.findall(r'"([^"]*)"', re.search(re.escape(key) + r"[^\[]*\[(.*?)\]", text, re.S).group(1))
    announcer, talk, keeper, tape = game("director/announcer.gd"), game("director/conversation.gd"), game("keeper/keeper.gd"), game("net/fixture.gd")
    call, page = game("director/call_scene.gd"), game("ui/panels/page_manager.gd")
    noted_by, came = call[call.index("const NOTED_BY"):], tape[tape.index("const CAME_OF_IT"):]
    out = [(voice(a), text) for t in TALK for a, _, text in t]
    out += [(voice(m["from"]["window"]), m["text"]) for t, m in ACTS["desks"] if m.get("type") == "mail"]
    out += [(-2, text) for text in listed(announcer, "const WELCOME: Array[String] =")]
    room = lambda w: next(s["label"] for s in S if s["id"] == WINDOWS[w]["session"])
    shown = lambda w: WINDOWS[w]["agent"]["display_name"]
    on_phone = {w for t in TALK for a, b, _ in t for w in (a, b)}
    for w, state in [(w, "needs_input") for w in STUCK] + [(BURNS, "errored")]:
        out += [(-2, text % (shown(w), room(w))) for text in listed(announcer, '"%s":' % state)]
        out += [(voice(w), text) for text in listed(talk, '"%s":' % state) + (listed(noted_by, '"%s":' % state) if w in on_phone else [])]
    # Who looks at the title for a while comes in when somebody waits already: one, or two while it burns.
    one, more = listed(announcer, "const WELCOME_NEEDED :=")
    out += [(-2, one % (shown(STUCK[0]), room(STUCK[0]))), (-2, more % "Two")]
    for w in WINDOWS.values():
        if w["agent"]:
            out += [(w["agent"]["voice"], text) for text in listed(talk, '"working":') + listed(talk, '\t"":') + [text for _, text in ANSWERS] + listed(tape, "const ON_TAPE: Array[String] =") + listed(tape, "const RESULTS: Array[String] =")]
    # Who is called says so, when the answer comes too late for the same call: somebody kept one of the two from the phone.
    for w in WINDOWS:
        if w in on_phone:
            out += [(voice(w), text) for text in listed(call, "const NOTED: Array[String] =")]
    for w in STUCK:
        thanks = talk[talk.index("const THANKS"):]
        out += [(voice(w), text) for key in ('"approve":', '"deny":') for text in listed(thanks, key)]
        # What they report afterwards, when somebody asks for their last answer.
        out += [(voice(w), text) for text in (listed(came, '"push":')[-1], re.search(r'const LEFT_IT := "([^"]*)"', tape).group(1))]
    out.append((voice(STUCK[0]), listed(came, '"deploy":')[-1]))
    # The manager: the welcome, and every sentence of their answers. "Zuri Backoff. The rest can wait." goes for whom the tape lets wait.
    waiting = [shown(w) for w in STUCK + [BURNS]] + [f"{shown(BURNS)} and {shown(STUCK[0])}"]
    asked = tape[tape.index("func _ask_manager"):tape.index("func _set_look")]
    said = re.findall(r'"([A-Z][^"]+[.?])"', asked) + [text % names for text in re.findall(r'"(%s[^"]+[.?])"', asked) for names in waiting]
    out += [(MANAGER["voice"], text) for text in [re.search(r'"hello_on_tape": "([^"]*)"', keeper).group(1)] + said]
    out += [(MANAGER["voice"], text) for text in listed(tape, "const OFFICE_ON_TAPE: Array[String] =") + [re.search(r'const SAMPLE := "([^"]*)"', page).group(1)]]
    return out

def write(name, tape):
    with open(os.path.join(os.path.dirname(OUT), name), "w", encoding="utf-8") as f:
        json.dump(dict(voices="res://dev/film/voices/index.json", replies={}, audio={}) | tape, f, ensure_ascii=False, indent=1)

def main():
    if sys.argv[1:2] == ["--lines"]:
        with open(sys.argv[2], "a", encoding="utf-8") as f:
            f.writelines(json.dumps(dict(voice=v, text=t), ensure_ascii=False) + "\n" for v, t in lines())
        return
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    start = [entry(t, m) for t, m in TIMELINE]
    write("show.json", dict(still=True, replies=REPLIES, timeline=start, acts={k: [entry(t, m) for t, m in sorted(v, key=lambda x: x[0])] for k, v in ACTS.items()}))
    write("evening.json", dict(timeline=start + [entry(t, m) for t, m in evening()], stuck=STUCK, answers=[dict(words=words, text=text) for words, text in ANSWERS],
        talk=[[{"from": a, "to": b, "text": text} for a, b, text in t] for t in TALK]))
    people = [w["agent"] for w in WINDOWS.values() if w["agent"]]
    print(f"{len(S)} rooms, {len(people)} people, {sum(p['pronouns'] == SHE for p in people)} of them women, {len(ACTS)} acts, {len(TALK)} talks")

if __name__ == "__main__":
    main()
