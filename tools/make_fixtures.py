#!/usr/bin/env python3
"""Writes game/dev/fixtures/keep.json: a busy castle with every state, a call, a prompt and changes over time."""
import json, os
OUT = os.path.join(os.path.dirname(__file__), "..", "game", "dev", "fixtures")
def c(h, t, b=False):
    r, g, bl = int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)
    return f"\x1b[{'1;' if b else ''}38;2;{r};{g};{bl}m{t}\x1b[0m"
def claude(task, lines, prompt="", busy=True):
    o = [c("D77757", "╭───────────────────────────────────────────────╮"), c("D77757", "│ ✻ ") + c("FFFFFF", "Welcome to Claude Code!", True) + c("D77757", "                     │"), c("D77757", "╰───────────────────────────────────────────────╯"), "", c("888888", "> ") + task, ""]
    o += lines + [""]
    if busy:
        o += [c("D77757", "✳ Percolating… ") + c("888888", "(42s · ↑ 3.1k tokens · esc to interrupt)"), ""]
    o += [c("666666", "─" * 72), c("AAAAAA", "❯ ") + prompt, c("666666", "─" * 72), c("888888", "  ⏵⏵ auto mode on (shift+tab to cycle)")]
    return o
def bash(*l):
    return [c("8AE234", "me@keep", True) + ":" + c("729FCF", "~/src", True) + "$ " + x if not x.startswith("|") else x[1:] for x in l]
DOT = c("4EBA65", "⏺ ")
SCREENS = {
 "w-builder": claude("add retry with backoff to the http client", [DOT + c("FFFFFF", "Read", True) + "(internal/http/client.go)", c("888888", "  ⎿  Read 214 lines"), DOT + c("FFFFFF", "Update", True) + "(internal/http/client.go)", c("888888", "  ⎿  Added 31 lines, removed 4 lines"), c("4EBA65", "     118 + func (c *Client) doWithRetry(ctx context.Context) error {"), c("4EBA65", "     119 +     for attempt := range c.maxAttempts {"), c("E05561", "     120 -     return c.do(ctx)"), DOT + c("FFFFFF", "Bash", True) + "(go test ./internal/http/...)", c("888888", "  ⎿  Running…")]),
 "w-reviewer": claude("review the retry branch", [DOT + "The backoff has no jitter. Two clients that fail together retry", "  together. I would add full jitter and cap it at 30 seconds.", "", DOT + "Tests cover the happy path only."], busy=False),
 "w-deploy": claude("ship it to staging", [DOT + c("FFFFFF", "Bash", True) + "(make deploy ENV=staging)", "", c("FFB01E", "  Do you want to proceed?", True), c("B1B9F9", "  ❯ 1. Yes"), "    2. Yes, and don't ask again for make deploy", "    3. No, and tell Claude what to do differently (esc)"], busy=False),
 "w-tests": bash("go test ./...", "|ok      castle/internal/http     0.412s", "|ok      castle/internal/store    1.093s", "|" + c("E05561", "--- FAIL: TestDrawbridge (0.02s)"), "|    gate_test.go:41: want raised, got lowered", "|" + c("E05561", "FAIL"), "|FAIL    castle/internal/gate     0.031s", ""),
 "w-codex": [c("FFFFFF", ">_ OpenAI Codex", True), "", c("888888", "› port the settings page to the new form components"), "", "• Explored", c("888888", "  └ Read settings.tsx, form.tsx, theme.ts"), "", "• Edited src/settings.tsx " + c("4EBA65", "(+88 ") + c("E05561", "-131)"), "", c("5FD7FF", "◦ Working (1m 12s • esc to interrupt)")],
 "w-vite": [c("8AE234", "  VITE v7.1", True) + "  ready in 312 ms", "", "  ➜  Local:   " + c("5FD7FF", "http://localhost:5173/"), "  ➜  Network: use --host to expose", "", c("888888", "12:41:07") + c("5FD7FF", " [vite] ") + "hmr update /src/settings.tsx", c("888888", "12:41:22") + c("5FD7FF", " [vite] ") + "hmr update /src/theme.ts"],
 "w-gemini": [c("4796E4", " ███ GEMINI", True), "", c("888888", "> audit colour contrast in both themes"), "", "✦ I checked 214 pairs. 3 fail WCAG AA in the light theme.", "", c("E05561", "✕ Error: quota exceeded, retry in 41s")],
 "w-htop": ["  " + "".join(c(x, "▮") for x in ["3BE07A"] * 22 + ["FFB01E"] * 9 + ["FF3B30"] * 4) + c("666666", "▯" * 13) + " 72%", "  Mem " + "".join(c("4FA3FF", "▮") for _ in range(18)) + " 9.1G/16G", "", c("FFFFFF", "  PID USER   CPU%  MEM%  COMMAND", True)] + [f" {p} me    {u:5.1f}  {m:4.1f}  {n}" for p, u, m, n in [(4121, 98.2, 3.1, "cc1plus"), (3920, 61.0, 1.4, "tuios daemon"), (5012, 22.4, 6.6, "node"), (5104, 7.5, 2.0, "gopls"), (412, 0.3, 0.1, "sshd")]],
}
AV = [("medical_female_03", 217), ("medical_female_02", 31), ("medical_male_03", 402), ("chef_female_01", 118), ("pilot_female_01", 77), ("medical_female_01", 12), ("male_adult_12", 300), ("female_adult_06", 45), ("construction_male_03", 88), ("security_male_01", 150), ("female_adult_05", 60), ("business_male_04", 211)]
LABEL = {"claude-code": "Claude Code", "codex": "Codex", "gemini-cli": "Gemini CLI", "opencode": "opencode", "crush": "Crush", "cursor": "Cursor Agent"}
NOW = 1798550000000   # the fixture's clock; `now` in its hello
PEOPLE = {"builder": ("Ada Rebound", "Retry Engineer", "she/her", 5.5), "reviewer": ("Ximena Nitz", "Keeper of Second Opinions", "she/her", 30),
 "deploy": ("Bao Shipley", "Harbour Pilot", "he/him", 1), "settings page": ("Ingrid Formwerk", "Joiner of Forms", "she/her", 9),
 "contrast": ("Noor Hellgrau", "Inspector of Greys", "she/her", 0.4), "writer": ("Odile Margin", "Scribe", "she/her", 75), "terraform": ("Kwame Groundplan", "Surveyor of Subnets", "he/him", 14),
 "paper": ("Footnote Farida", "Reader in Residence", "she/her", 200), "bench": ("Tomasz Stopwatch", "Timekeeper", "he/him", 3), "notes": ("Sam Marginalia", "Note Taker", "they/them", 0.1)}
n = 0
def agent(name, harness, state, msg="", **k):
    global n
    a = dict(name=name, harness=harness, harness_label=LABEL[harness], state=state, state_since=NOW - (3600000 if state == "idle" else 20000), display_name=PEOPLE[name][0], title=PEOPLE[name][1], pronouns=PEOPLE[name][2], since=NOW - int(PEOPLE[name][3] * 3600000), parent="", held_by="", message=msg, blocked_by="", needs_you=state in ("needs_input", "errored"), unread=0, queued=0, finished_unread=state == "done", subagents=[], model="", context_percent=-1, now="", avatar=AV[n % len(AV)][0], voice=AV[n % len(AV)][1])
    n += 1
    a.update(k)
    return a
def win(i, s, title, ws=1, a=None, proc="bash", kind=None):
    return dict(id=i, session=s, title=title, workspace=ws, cwd="/home/me/src/" + s[2:], kind=kind or ("agent" if a else ("shell" if proc == "bash" else "process")), cols=100, rows=30, focused=False, exited=False, process=dict(name=proc, cmdline=proc, pid=4000 + len(i)), agent=a)
def ses(i, name, label, space, accent, rank, wins, wss=()):
    return dict(id=i, name=name, label=label, space=space, host="", accent=accent, rank=rank, dir=name, created=0, attached=rank == 1, workspaces=[dict(n=k, name=v) for k, v in wss], windows=wins)
S = [
 ses("s-api", "castle-api", "Castle API", "payments", "#4FC3F7", 1, [
  win("w-builder", "s-api", "builder", 1, agent("builder", "claude-code", "working", "adding retry with backoff", now="Bash go test ./internal/http/...", model="opus", context_percent=42, subagents=[dict(id="a1", name="explorer", state="working"), dict(id="a2", name="test runner", state="working")])),
  win("w-reviewer", "s-api", "reviewer", 1, agent("reviewer", "claude-code", "idle", model="sonnet", context_percent=18)),
  win("w-deploy", "s-api", "deploy", 2, agent("deploy", "claude-code", "working", "make deploy ENV=staging", model="opus", context_percent=63)),
  win("w-tests", "s-api", "tests", 2, proc="go"), win("w-shell", "s-api", "me@keep: ~/src", 2)], [(1, "build"), (2, "ship")]),
 ses("s-front", "frontend", "Frontend", "payments", "#FF6FB5", 2, [
  win("w-codex", "s-front", "settings page", 1, agent("settings page", "codex", "working", "porting settings.tsx", now="Edit src/settings.tsx", context_percent=55)),
  win("w-gemini", "s-front", "contrast", 1, agent("contrast", "gemini-cli", "errored", "quota exceeded")),
  win("w-vite", "s-front", "vite", 1, proc="vite")]),
 ses("s-docs", "docs", "Docs", "payments", "#C6E377", 3, [
  win("w-writer", "s-docs", "writer", 1, agent("writer", "claude-code", "done", "guide is written", completion=1)),
  win("w-docs-sh", "s-docs", "~/src/docs", 1)]),
 ses("s-infra", "infra", "Infra", "platform", "#FFB347", 4, [
  win("w-terra", "s-infra", "terraform", 1, agent("terraform", "opencode", "working", "planning the VPC move", context_percent=71)),
  win("w-htop", "s-infra", "htop", 1, proc="htop"), win("w-logs", "s-infra", "journal", 1, proc="journalctl")]),
 ses("s-research", "research", "Research", "platform", "#B388FF", 5, [
  win("w-paper", "s-research", "paper", 1, agent("paper", "claude-code", "limit_reached", "limit resets 11:10am")),
  win("w-bench", "s-research", "bench", 1, agent("bench", "codex", "working", "sweeping batch sizes", context_percent=30)),
  win("w-notes", "s-research", "notes", 1, agent("notes", "crush", "unknown"))]),
 ses("s-dot", "dotfiles", "dotfiles", "", "#80CBC4", 6, [win("w-dot", "s-dot", "nvim", 1, proc="nvim")]),
]
T = [(0.0, dict(type="hello", v=1, bridge="fixture", now=NOW, tuios=dict(connected=True, version="fixture", human=True), voice=dict(tts=True, stt=True, engine="fixture"), demo=True)), (0.0, dict(type="world", rev=1, sessions=S))]
T.append((0.0, dict(type="manager", mode="agent", window="w-manager", name="Marisol Quarterly", pronouns="she/her", avatar="business_female_02", voice=77, harness="claude-code", state="idle", choices=[])))
T.append((12.0, dict(type="manager_says", id="m1", text="Good evening. I have given everyone a name, it was getting confusing.", spoken="Good evening. I have given everyone a name, it was getting confusing.", reply_to="", urgency="normal", at=NOW)))
T.append((24.0, dict(type="look", session="s-front", look=dict(theme="glasshouse", accent="#7BE0A0", warmth=0.3, name="The Orangery", motto="Water the tests", props=[]), by="manager", rev=1)))
for w, lines in SCREENS.items():
    T.append((0.1, dict(type="screen", window=w, rev=1, cols=100, rows=30, cursor=[2, len(lines) - 1], content="\n".join(lines))))
def ag(w):
    return json.loads(json.dumps(next(x["agent"] for s in S for x in s["windows"] if x["id"] == w)))
def state(t, w, s, st, msg="", **k):
    a = ag(w); a.update(state=st, state_since=NOW + int(t * 1000), message=msg, needs_you=st in ("needs_input", "errored"), **k)
    T.append((t, dict(type="agent", window=w, session=s, agent=a)))
def mail(t, i, a, b, text, subj="", kind="message", reply=0):
    f = lambda x: x if isinstance(x, dict) else (dict(kind="agent", window=x, name=ag(x)["name"]) if x else None)
    T.append((t, dict(type="mail", id=i, session="s-api", thread=reply or i, reply_to=reply, kind=kind, **{"from": f(a)}, to=f(b), subject=subj, text=text, at=0)))
mail(6, 1, "w-builder", "w-reviewer", "The retry branch is ready. Can you look at the backoff in client.go before I merge it?", "retry branch")
mail(18, 2, "w-reviewer", "w-builder", "Looked at it. Add jitter, and cap the wait at thirty seconds. The rest is good.", reply=1, kind="reply")
state(30, "w-deploy", "s-api", "needs_input", "approve Bash: make deploy ENV=staging", blocked_by="approval")
T.append((30.1, dict(type="prompt", window="w-deploy", open=True, kind="approval", summary="Bash: make deploy ENV=staging", lines=["Bash(make deploy ENV=staging)", "", "Do you want to proceed?", "❯ 1. Yes", "  2. Yes, and don't ask again for make deploy", "  3. No, and tell Claude what to do differently (esc)"], options=[dict(n=1, label="Yes"), dict(n=2, label="Yes, and don't ask again for make deploy", lasting=True), dict(n=3, label="No, and tell Claude what to do differently")], actions=["approve", "approve_always", "deny"], always=["Yes, and don't ask again for make deploy"], prompt_id="p1", request_id="", risk=[], can_answer=True, why_not="")))
mail(42, 3, dict(kind="agent", window="w-codex", name="settings page"), "w-builder", "Does the settings endpoint still return snake case? My form breaks on camel case.")
state(52, "w-builder", "s-api", "done", "retry with jitter is in, tests pass", finished_unread=True)
mail(56, 4, "w-builder", None, "Merging the retry branch in five minutes. Rebase if you touch the client.", kind="notice")
state(64, "w-gemini", "s-front", "working", "retrying the audit")
T.sort(key=lambda x: x[0])
os.makedirs(OUT, exist_ok=True)
json.dump(dict(timeline=[dict(t=t, msg=m) for t, m in T], audio={}), open(os.path.join(OUT, "keep.json"), "w"), ensure_ascii=False, indent=1)
print(len(T), "messages")
