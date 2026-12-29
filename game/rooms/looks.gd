class_name Looks
extends RefCounted
## Looks of rooms, as in docs/MANAGER.md: what a partial and maybe broken look means, and what a room is called and
## coloured by it. Anyone who writes a session's name or paints in its colour asks name_of() and accent_of().

const BRIGHTNESS := Vector2(0.4, 1.6)
const WARMTH := Vector2(-1.0, 1.0)
const FOG := Vector2(0.0, 2.0)
const SCALE := Vector2(0.2, 4.0)
const MOST_PROPS := 40
const NAME_LENGTH := 40
const MOTTO_LENGTH := 80
## What a room is without a look. theme "" and accent "" stand for its own.
const PLAIN := {"theme": "", "accent": "", "brightness": 1.0, "warmth": 0.0, "fog": 1.0, "name": "", "motto": "", "props": []}

## A look with every key, each one valid. What is missing or makes no sense becomes the value of PLAIN.
static func tidy(look: Variant) -> Dictionary:
	var out := PLAIN.duplicate(true)
	if not look is Dictionary:
		return out
	var l: Dictionary = look
	var theme: Variant = l.get("theme")
	if theme is String and Palette.THEMES.has(theme):
		out["theme"] = theme
	var accent: Variant = l.get("accent")
	if accent is String and is_colour(accent):
		out["accent"] = (accent as String).to_upper()
	out["brightness"] = _number(l.get("brightness"), BRIGHTNESS, 1.0)
	out["warmth"] = _number(l.get("warmth"), WARMTH, 0.0)
	out["fog"] = _number(l.get("fog"), FOG, 1.0)
	out["name"] = _line(l.get("name"), NAME_LENGTH)
	out["motto"] = _line(l.get("motto"), MOTTO_LENGTH)
	if l.get("props") is Array:
		var seen := {}
		for p: Variant in l["props"]:
			var good := _prop(p)
			if not good.is_empty() and not seen.has(good["key"]) and (out["props"] as Array).size() < MOST_PROPS:
				seen[good["key"]] = true
				(out["props"] as Array).append(good)
	return out

static func is_colour(text: String) -> bool:
	return text.length() == 7 and text.begins_with("#") and text.substr(1).is_valid_hex_number()

static func of(session: Dictionary) -> Dictionary:
	return tidy(Store.look(str(session.get("id", ""))))

## What people call the room: the name that the person or the manager gave it, else the session's own.
static func name_of(session: Dictionary) -> String:
	var given: String = of(session)["name"]
	return given if given != "" else real_name_of(session)

## The label or name that the session has in TUIOS.
static func real_name_of(session: Dictionary) -> String:
	var label := str(session.get("label", ""))
	return label if label != "" else str(session.get("name", "session"))

static func motto_of(session: Dictionary) -> String:
	return of(session)["motto"]

## What goes under the name on a sign: the session's real name when the room has another one, and the motto.
static func small_line(session: Dictionary, look := of(session)) -> String:
	var parts := PackedStringArray()
	if not look["name"] in ["", real_name_of(session)]:
		parts.append(real_name_of(session))
	if look["motto"] != "":
		parts.append(look["motto"])
	return "  ·  ".join(parts)

static func accent_of(session: Dictionary) -> Color:
	var given: String = of(session)["accent"]
	return Color(given) if given != "" else Palette.accent_of(session)

static func _number(v: Variant, limits: Vector2, otherwise: float) -> float:
	if not (v is float or v is int) or not is_finite(float(v)):
		return otherwise
	return clampf(float(v), limits.x, limits.y)

static func _line(v: Variant, most: int) -> String:
	if not v is String:
		return ""
	var out := ""
	for ch: String in v:
		out += ch if ch.unicode_at(0) >= 32 and ch.unicode_at(0) != 127 else " "
	return out.strip_edges().left(most)

## {key, id, pos: Vector3, yaw: degrees, scale} or {} when it is no prop that we have.
static func _prop(v: Variant) -> Dictionary:
	if not v is Dictionary:
		return {}
	var p: Dictionary = v
	var id: Variant = p.get("id")
	var at: Variant = p.get("pos")
	if not id is String or not Props.catalog().has(id) or not at is Array or (at as Array).size() != 3 or str(p.get("key", "")) == "":
		return {}
	for n: Variant in at:
		if not (n is float or n is int) or not is_finite(float(n)):
			return {}
	return {"key": str(p["key"]), "id": id, "pos": Vector3(at[0], at[1], at[2]).clamp(Vector3(-6.5, 0, -20), Vector3(6.5, 5.8, 0)),
		"yaw": fposmod(_number(p.get("yaw"), Vector2(-3600, 3600), 0.0), 360.0), "scale": _number(p.get("scale"), SCALE, 1.0)}
