class_name Palette
extends RefCounted
## Colours, state and theme tables shared by every module.

const ORANGE := Color("#FF8A1E")
const AMBER := Color("#FFB347")
const HUD := Color("#FFA53A")
const HUD_WARN := Color("#FF4B2B")
const COLD := Color("#5B7FB8")
const MOON := Color("#8FB4E8")
const TORCH := Color("#FF9A4A")
const INK := Color("#0B0D10")
const BONE := Color("#E9DFC9")

const STATES := {
	"working": {"label": "WORKING", "color": Color("#3BE07A")},
	"needs_input": {"label": "NEEDS YOU", "color": Color("#FFB01E")},
	"idle": {"label": "IDLE", "color": Color("#7C8894")},
	"done": {"label": "DONE", "color": Color("#4FA3FF")},
	"errored": {"label": "ERROR", "color": Color("#FF3B30")},
	"limit_reached": {"label": "LIMIT", "color": Color("#9B6BFF")},
	"unknown": {"label": "UNKNOWN", "color": Color("#9AA0A6")},
}

const THEMES: Array[String] = ["great_hall", "alchemy_lab", "reactor_crypt", "archive", "signals_room", "foundry", "observatory", "glasshouse"]

static func state_color(state: String) -> Color:
	return STATES.get(state, STATES["unknown"])["color"]

static func state_label(state: String) -> String:
	return STATES.get(state, STATES["unknown"])["label"]

## FNV-1a, so that a name gives the same number on every machine and run.
static func hash_of(text: String) -> int:
	var h := 2166136261
	for b in text.to_utf8_buffer():
		h = ((h ^ b) * 16777619) & 0xFFFFFFFF
	return h

## Stable theme of a session. Pass the themes of its neighbours to keep them different.
static func theme_for(session_name: String, avoid: Array = []) -> String:
	var h := hash_of(session_name)
	for i in THEMES.size():
		var t := THEMES[(h + i) % THEMES.size()]
		if not avoid.has(t):
			return t
	return THEMES[h % THEMES.size()]

static func accent_of(session: Dictionary) -> Color:
	var a: String = session.get("accent", "")
	return Color(a) if a.begins_with("#") and a.length() == 7 else ORANGE
