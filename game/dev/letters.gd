extends SceneTree
## Says where this machine takes the letters from that our fonts do not have, and whether they can be drawn. Boxes in a terminal? Then:
##   $GODOT --headless --path game --script res://dev/letters.gd

const SAMPLES := {"Chinese": "漢", "simplified": "汉", "Japanese": "あ", "Korean": "한", "Arabic": "ع", "Hebrew": "א", "Thai": "ไ", "Hindi": "ह", "emoji": "😀", "Claude": "✻", "record": "⏺", "arrow": "⎿"}
const SPARE := ["Hiragino Sans GB", "Hiragino Sans", "Apple SD Gothic Neo", "Arial Unicode MS", "STHeiti", "Heiti SC", "Songti SC", "Apple Symbols", "Noto Sans CJK SC"]

func _initialize() -> void:
	_look.call_deferred()

func _look() -> void:
	var atlas: GDScript = load("res://station/term/glyph_atlas.gd")
	atlas.call("ensure")
	for what: String in SAMPLES:
		var text: String = SAMPLES[what]
		print("LETTER %s?" % what)
		var from := Time.get_ticks_usec()
		var drawn: Image = atlas.call("_typeset", text, false, 2)
		var took := Time.get_ticks_usec() - from
		print("LETTER %s %s: %s in %d ms, the system names %s" % [what, text, "nothing" if drawn == null else "%d of ink" % _ink(drawn), took / 1000,
			", ".join(OS.get_system_font_path_for_text("JetBrainsMono Nerd Font Mono", text).slice(0, 3))])
	for font: String in SPARE:
		print("FONT %s?" % font)
		var path := OS.get_system_font_path(font)
		if path == "":
			print("FONT %s: not here" % font)
			continue
		var from := Time.get_ticks_usec()
		var f := FontFile.new()
		var err := f.load_dynamic_font(path)
		var has := SAMPLES.keys().filter(func(k: String) -> bool: return f.has_char((SAMPLES[k] as String).unicode_at(0)))
		print("FONT %s: %s, error %d, %d MB in %d ms, has %s" % [font, path, err, f.data.size() / 1048576, (Time.get_ticks_usec() - from) / 1000, ", ".join(has)])
	quit()

func _ink(img: Image) -> int:
	var sum := 0
	for b in img.get_data():
		sum += b
	return sum / 255
