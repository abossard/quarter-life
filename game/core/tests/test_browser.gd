extends Node
## What a browser does in another way.

func test_the_page_tells_what_the_keys_print() -> String:
	var german := Settings.page_keys("KeyY=z KeyZ=y KeyA=a Semicolon=ö Minus=ß Digit1=1 nonsense KeyQ=")
	if german.get(KEY_Y) != KEY_Z or german.get(KEY_Z) != KEY_Y:
		return "a German keyboard has Z where an American one has Y: %s" % german
	if german.get(KEY_A) != KEY_A or german.get(KEY_SEMICOLON) != "Ö".unicode_at(0):
		return "letters that stay, and letters that only some keyboards have: %s" % german
	if german.has(KEY_Q) or german.has(KEY_1):
		return "what cannot be read is left out: %s" % german
	return "" if Settings.page_keys("").is_empty() else "a browser that tells nothing"

func test_no_key_closes_the_page() -> String:
	var web: bool = Settings.web
	Settings.web = true
	var crouch: Array = Settings.default_keys()["crouch"]
	Settings.web = web
	return "Control with W would close the page while somebody walks" if KEY_CTRL in crouch else ""
