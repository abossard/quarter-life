class_name LentLetters
extends RefCounted
## Chinese letters on a Mac. The system names PingFang for them, which Godot 4.8 cannot draw: they stayed empty, in terminals, on
## signs and in subtitles. This lends all our fonts another one that every Mac has. Nothing happens on other machines.
## Never ask macOS for a font by a name that it may not have: it then stops the game with an offer to download it.

const LENDER := "/System/Library/Fonts/Hiragino Sans GB.ttc"     ## 22 MB, read in 40 ms
const OURS: Array[String] = ["res://assets/fonts/JetBrainsMonoNerdFontMono-Regular.ttf", "res://assets/fonts/JetBrainsMonoNerdFontMono-Bold.ttf",
	"res://assets/fonts/Rajdhani-Medium.ttf", "res://assets/fonts/Rajdhani-Bold.ttf", "res://assets/fonts/Cinzel.ttf", "res://assets/fonts/VT323.ttf",
	"res://level/fonts/KeepCapitals.ttf", "res://station/fonts/Kalam-Bold.ttf"]

static var _held: Array[Font] = []      ## as long as we hold them, everybody who loads one gets this one

static func lend() -> void:
	if OS.has_feature("macos"):
		lend_from(LENDER)

static func lend_from(path: String) -> void:
	if not _held.is_empty() or not FileAccess.file_exists(path):
		return
	var lender := FontFile.new()
	if lender.load_dynamic_font(path) != OK:
		return
	for one in OURS:
		var font: Font = load(one)
		var others := font.fallbacks
		others.append(lender)
		font.fallbacks = others
		_held.append(font)

## For tests.
static func give_back() -> void:
	for font in _held:
		var others := font.fallbacks
		others.pop_back()
		font.fallbacks = others
	_held.clear()
