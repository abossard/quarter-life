class_name Pace
extends Node
## Keeps the picture fluid. Settings.quality decides about shadows and air; this decides how many pixels the keep is drawn with
## (letters and signs of the screen are always sharp), and with Settings.auto_quality also about the quality itself: it goes
## down when frames take too long, and tries the next better step once it has been fluid for a while.
##
## Only with OpenGL, which is what browsers and old machines have. Elsewhere everything stays as the person set it.

const LADDER: Array[Dictionary] = [        ## from the best to the least; megapixels of the picture of the keep
	{"quality": 2, "pixels": 2.6},
	{"quality": 1, "pixels": 1.9},
	{"quality": 1, "pixels": 1.35},
	{"quality": 1, "pixels": 0.95},
	{"quality": 0, "pixels": 0.95},
	{"quality": 0, "pixels": 0.6},
	{"quality": 0, "pixels": 0.4},
]
const FIRST := 2                 ## where a new visitor starts
const FIXED: Array[int] = [5, 1, 0]      ## the step for LOW, MEDIUM and HIGH, when the person has chosen
const SAMPLE := 1.5              ## seconds that are judged together
const SLOW := 1.0 / 43.0         ## a frame longer than this is too long
const FLUID := 1.0 / 56.0
const CALM_FOR := 20.0           ## seconds of fluid pictures before it tries a better step
const LONGEST_WAIT := 320.0      ## each better step that was too much makes the next wait longer, up to this
const PROVEN := 60.0             ## seconds after which a better step has shown that it is not too much
const TURTLE := 1.0 / 24.0       ## slower than this, every pixel less is welcome
const PAUSE := 0.4               ## a longer frame is a hidden tab or a loading room, and says nothing by itself
const CRAWL := 4                 ## that many of them one after the other: a browser that draws without a graphics card

static var current: Pace         ## null where nothing has to be watched

var step := FIRST
var awake := false               ## false while the keep is built

var _times := PackedFloat32Array()
var _sum := 0.0
var _fluid := 0.0
var _slow := 0
var _pauses := 0
var _wait := CALM_FOR
var _tried := -1                 ## the better step that was tried last
var _held := 0.0                 ## seconds on this step
var _way := {}                   ## step -> seconds of a frame there, on the way down
var _limit := SLOW               ## a frame longer than this is too long here

func _ready() -> void:
	name = "Pace"
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(Moods.plain())
	if not Moods.plain():
		return
	current = self
	Settings.changed.connect(_on_setting)
	get_window().size_changed.connect(_draw_size)
	begin()

func _exit_tree() -> void:
	if current == self:
		current = null

func begin() -> void:
	step = _first() if Settings.auto_quality else FIXED[clampi(Settings.quality, 0, 2)]
	_apply()

## The quality that did well the last time.
func _first() -> int:
	for i in range(FIRST, LADDER.size()):
		if LADDER[i]["quality"] <= Settings.quality:
			return i
	return FIRST

func _process(delta: float) -> void:
	if not awake or not Settings.auto_quality:
		return
	if delta > PAUSE:
		_pauses += 1
		if _pauses >= CRAWL:
			_pauses = 0
			judge(delta, SAMPLE)
		return
	_pauses = 0
	_times.append(delta)
	_sum += delta
	if _sum < SAMPLE:
		return
	_times.sort()
	var usual := _times[_times.size() >> 1]
	var enough := _times.size() >= 8
	_times.clear()
	_sum = 0.0
	judge(usual if enough else 1.0, SAMPLE)

## usual: seconds of the usual frame in the last while.
func judge(usual: float, seconds: float) -> void:
	_held += seconds
	if usual > _limit:
		_too_slow(usual)
		return
	_slow = 0
	_fluid = _fluid + seconds if usual < FLUID else 0.0
	if _fluid > CALM_FOR:
		_way.clear()
		_limit = SLOW
	if _fluid > PROVEN and _tried == step:
		_tried = -1
		_wait = maxf(_wait * 0.5, CALM_FOR)
	if _fluid > _wait and step > 0:
		_tried = step - 1
		_go(step - 1)

func _too_slow(usual: float) -> void:
	_slow += 1
	_fluid = 0.0
	# One slow while can be a room that opens. A very slow one is not discussed.
	if _slow < 2 and usual <= _limit * 1.8:
		return
	if step == LADDER.size() - 1:
		_was_it_the_pixels(usual)
		return
	if _tried == step:
		# The better step was too much, at once or in a dearer place. It is tried again, but more and more seldom.
		_wait = minf(_wait * (4.0 if _held < CALM_FOR else 2.0), LONGEST_WAIT)
		_tried = -1
	_way[step] = usual
	_go(mini(step + (2 if usual > _limit * 2.5 else 1), LADDER.size() - 1))

## A browser that saves power gives 30 pictures a second, however little there is to draw. When the least picture takes as long
## as a better one, back to the best one of which that is true.
func _was_it_the_pixels(usual: float) -> void:
	if usual > TURTLE:
		return
	for better in LADDER.size() - 1:
		if _way.has(better) and _way[better] <= usual * 1.1:
			_limit = usual * 1.2
			_way.clear()
			_go(better)
			return

func _go(to: int) -> void:
	step = clampi(to, 0, LADDER.size() - 1)
	_slow = 0
	_fluid = 0.0
	_held = 0.0
	_apply()

func _on_setting(key: String) -> void:
	if key == "auto_quality":
		_wait = CALM_FOR
		_limit = SLOW
		_tried = -1
		_way.clear()
		begin()
	elif key == "quality" and not Settings.auto_quality:
		step = FIXED[clampi(Settings.quality, 0, 2)]
		_apply()

func _apply() -> void:
	var quality: int = LADDER[step]["quality"]
	if Settings.quality != quality:
		Settings.quality = quality
		if Settings.auto_quality:
			Settings.changed.emit("quality")
	var view := get_viewport()
	view.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][quality]
	var air := view.find_world_3d().environment if view.find_world_3d() else null
	if air:
		Moods.tune(air)
	Shades.tune(get_tree())
	_draw_size()

func _draw_size() -> void:
	get_viewport().scaling_3d_scale = scale_for(LADDER[step]["pixels"], Vector2(get_window().size))

## Never more than one pixel for each of the window, and never so few that nothing can be told apart.
static func scale_for(megapixels: float, window: Vector2) -> float:
	var there := maxf(window.x * window.y, 1.0)
	return clampf(snappedf(sqrt(megapixels * 1000000.0 / there), 0.05), 0.4, 1.0)

## One line for the settings.
func says() -> String:
	var share := roundi(get_viewport().scaling_3d_scale * 100.0)
	var now := "%s, drawn with %d%% of the window's height." % [["Low", "Medium", "High"][clampi(Settings.quality, 0, 2)], share]
	return "Now: " + now + " It goes down when pictures take too long, and up again when there is time." if Settings.auto_quality else now
