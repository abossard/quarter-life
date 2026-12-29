extends RefCounted
## Pane contents for dev scenes.

const E := "\u001b["

## A window as the bridge sends it. kind: "agent", "process" or "shell".
static func window(id: String, kind := "agent", state := "working") -> Dictionary:
	var w := {"id": id, "session": "", "title": "builder", "workspace": 1, "kind": kind, "cols": 100, "rows": 30, "exited": false, "process": {"name": "vite"}, "agent": null}
	if kind == "agent":
		w["agent"] = {"name": "builder", "display_name": "Ada Rebound", "harness": "claude-code", "harness_label": "Claude Code", "state": state, "state_since": Store.now_ms(),
			"since": Store.now_ms() - 3.0e7, "queued": 0, "unread": 0, "context_percent": -1, "parent": "", "held_by": "", "subagents": []}
	return w

## The same window with something to say about everything that TUIOS can know. Ports are of the session: see session_of.
static func everything(w: Dictionary) -> Dictionary:
	w = w.duplicate(true)
	w["branch"] = "feat/retry-with-exponential-backoff-and-full-jitter"
	w["checkpoints"] = 5
	w["recording"] = true
	w["hold"] = {"by": "reviewer", "reason": "I am rewriting the client, back in ten minutes", "since": 0}
	w["command"] = {"line": "go test ./internal/http/...", "exit": 1, "ended": 0}
	if w["agent"] is Dictionary:
		(w["agent"] as Dictionary).merge({"queued": 4, "unread": 3, "context_percent": 64, "parent": "planner"}, true)
	return w

static func c(hex: String, text: String, extra := "") -> String:
	var k := Color(hex)
	return "%s%s38;2;%d;%d;%dm%s%s0m" % [E, extra, k.r8, k.g8, k.b8, text, E]

## An agent at work, 100 x 30, nearly every cell in use.
static func dense() -> Dictionary:
	var o := "#D77757"
	var g := "#888888"
	var ok := "#4EBA65"
	var bad := "#E05561"
	var l := PackedStringArray()
	l.append(c(o, "╭" + "─".repeat(98) + "╮"))
	l.append(c(o, "│ ✻ ") + c("#FFFFFF", "Welcome to Claude Code!", "1;") + " ".repeat(24) + c(g, "/help for help · /status for your setup · ~/src") + c(o, " │"))
	l.append(c(o, "╰" + "─".repeat(98) + "╯"))
	l.append(c(g, "> ") + "add retry with backoff to the http client, full jitter, cap it at thirty seconds")
	l.append(c(ok, "⏺ ") + c("#FFFFFF", "Update", "1;") + "(internal/http/client.go)")
	l.append(c(g, "  ⎿  ") + "Updated " + c("#FFFFFF", "internal/http/client.go", "1;") + " with 11 additions and 3 removals")
	var code := [
		[" ", "func (c *Client) Do(ctx context.Context, r *http.Request) (*http.Response, error) {"],
		["-", "\tres, err := c.inner.Do(r)"],
		["-", "\treturn res, err"],
		["+", "\twait := c.base"],
		["+", "\tfor try := 0; ; try++ {"],
		["+", "\t\tres, err := c.inner.Do(r.Clone(ctx))"],
		["+", "\t\tif err == nil && res.StatusCode < 500 || try == c.max {"],
		["+", "\t\t\treturn res, err"],
		["+", "\t\t}"],
		["+", "\t\tselect {"],
		["+", "\t\tcase <-time.After(rand.N(wait)): // full jitter, so a crowd spreads out"],
		["+", "\t\tcase <-ctx.Done():"],
		["+", "\t\t\treturn nil, ctx.Err()"],
		["+", "\t\t}"],
		["+", "\t\twait = min(wait*2, 30*time.Second)"],
	]
	for i in code.size():
		var mark: String = code[i][0]
		var text := "     %3d %s " % [41 + i, mark] + (code[i][1] as String).replace("\t", "    ")
		text = text.rpad(100)
		var paper := {"+": "48;2;22;58;36;", "-": "48;2;74;26;32;"}.get(mark, "") as String
		l.append(c("#D8DEE4" if mark != " " else "#9AA4AE", text, paper))
	l.append(c(ok, "⏺ ") + c("#FFFFFF", "Bash", "1;") + "(go test ./internal/http/... -run Retry -count=3)")
	l.append(c(g, "  ⎿  ") + c(ok, "ok") + "      castle/internal/http   4.118s   " + c("#5FD7FF", "▁▂▃▅▇█▇▅▃▂▁") + "  coverage: " + c("#FFB020", "87.4%"))
	l.append(c(g, "     ") + "┌──────────┬────────┐ ╔═══════╦══════╗ ┏━━━━┳━━━┓  ⠋⠙⠹⠸⠼⠴⠦⠧  漢字 かな 한글  é ñ ü ß")
	l.append(c(g, "     ") + "│ attempts │ wait   │ ║ level ║ 0.42 ║ ┃ go ┃ 9 ┃  ✻ ✽ ✶ ✳ ✢ · ⏺ ❯ ➜   ▓▒░ ▖▗▘▝▀▄▌▐")
	l.append(c(g, "     ") + "└──────────┴────────┘ ╚═══════╩══════╝ ┗━━━━┻━━━┛  " + c(bad, "✕ 0 failed") + "  " + c(ok, "✓ 41 passed"))
	l.append(c("#D77757", "✽ Pondering… ") + c(g, "(48s · ↓ 2.1k tokens · esc to interrupt)"))
	l.append(c(g, "╭" + "─".repeat(98) + "╮"))
	l.append(c(g, "│") + " > ")
	return {"rev": 1, "cols": 100, "rows": 30, "cursor": [4, 29], "content": "\n".join(l)}

static func wide(cols: int, rows: int) -> Dictionary:
	var l := PackedStringArray()
	for y in rows:
		var s := ""
		for x in range(0, cols, 10):
			var k := Color.from_hsv(fposmod((x + y * 3) / 250.0, 1.0), 0.55, 0.95)
			s += c(k.to_html(false), ("%03d:%03d %s" % [x, y, "abcdefgh"[(x / 10 + y) % 8]]).rpad(10).left(10))
		l.append(s)
	return {"rev": 1, "cols": cols, "rows": rows, "cursor": [cols - 1, rows - 1], "content": "\n".join(l)}

const TASKS: Array[Array] = [["Retry on 502 and 503", "done"], ["Cap the wait at thirty seconds", "done"], ["Full jitter, so that a crowd spreads out", "done"], ["Write the retry test that fails first", "review"],
	["Tell the user what we wait for", "review"], ["Honour Retry-After headers", "doing"], ["Circuit breaker for hosts that stay down", "doing"], ["Metrics: attempts per call", "doing"],
	["Docs for the new client options", "todo"], ["Ask the reviewer about idempotent POST requests before anybody ships them", "todo"], ["Rename Do2 to something with dignity", "todo"], ["Remove the old client", "todo"], ["Party", "todo"]]

## A session with the first `count` of the tasks; windows: who works on them, in turn.
static func tasks(count: int, windows: Array[String]) -> Array:
	var out := []
	for i in count:
		var t := TASKS[i % TASKS.size()]
		out.append({"id": "t%d" % i, "title": t[0] if i < TASKS.size() else "%s, part %d" % [t[0], i / TASKS.size() + 1], "state": t[1],
			"window": "" if t[1] == "todo" or windows.is_empty() else windows[i % windows.size()], "by": "planner" if i % 2 else ""})
	return out
