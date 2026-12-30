class_name LentLetters
extends RefCounted
## Letters that our fonts do not have are borrowed.
## Arrows, ticks and dots: only the font of the terminals has them, and lends them to the others. Otherwise the system would, each its
## own ones, and a browser none at all.
## Chinese letters on a Mac: the system names PingFang for them, which Godot 4.8 cannot draw. They stayed empty, in terminals, on
## signs and in subtitles. So all our fonts get another one that every Mac has. Nothing happens on other machines.
## Never ask macOS for a font by a name that it may not have: it then stops the game with an offer to download it.

const LENDER := "/System/Library/Fonts/Hiragino Sans GB.ttc"     ## 22 MB, read in 40 ms
const MARKS := "res://assets/fonts/JetBrainsMonoNerdFontMono-Regular.ttf"
const OURS: Array[String] = [MARKS, "res://assets/fonts/JetBrainsMonoNerdFontMono-Bold.ttf",
	"res://assets/fonts/Rajdhani-Medium.ttf", "res://assets/fonts/Rajdhani-Bold.ttf", "res://assets/fonts/Cinzel.ttf", "res://assets/fonts/VT323.ttf",
	"res://level/fonts/KeepCapitals.ttf", "res://station/fonts/Kalam-Bold.ttf"]

static var _held: Array[Font] = []      ## as long as we hold them, everybody who loads one gets this one
static var _lender: Font

static func lend() -> void:
	if _held.is_empty():
		var marks: Font = load(MARKS)
		for one in OURS:
			var font: Font = load(one)
			if not "JetBrains" in one:
				_add(font, marks)
			_held.append(font)
	if OS.has_feature("macos"):
		lend_from(LENDER)

static func lend_from(path: String) -> void:
	if _lender or not FileAccess.file_exists(path):
		return
	var lender := FontFile.new()
	if lender.load_dynamic_font(path) != OK:
		return
	_lender = lender
	for font in _held:
		_add(font, lender)

static func _add(font: Font, lender: Font) -> void:
	var others := font.fallbacks
	others.append(lender)
	font.fallbacks = others

## For tests.
static func give_back() -> void:
	for font in _held:
		font.fallbacks = [] as Array[Font]
	_held.clear()
	_lender = null
