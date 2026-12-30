extends Timer
## Makes every frame take as long as on a weak graphics card.

func _process(_delta: float) -> void:
	OS.delay_msec(100)
