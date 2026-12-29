extends Camera3D
## A camera on rails, for films: slow, smooth, and with an eye for whoever it looks at.

const SWAY := 0.012

var focus: Variant = null       ## what is sharp: Vector3, Node3D or Character; null when everything is
var blur := 0.0                 ## how soft the rest is, 0 to 1
var sway := 1.0                 ## of a hand; 0 on a crane
var body: Player                ## goes along below, so that doors open and rooms wake up as for a person; null: nobody

var _from := Vector3.ZERO
var _aim := Vector3.FORWARD
var _turn := 0                  ## counts moves: a new one ends the last
var _clock := 0.0
var _sharp := 3.0

func _init() -> void:
	near = 0.05
	far = 260.0
	attributes = CameraAttributesPractical.new()

## Stands somewhere at once.
func cut(at: Vector3, look: Variant, angle := 50.0) -> void:
	_turn += 1
	_from = at
	fov = angle
	_aim = (spot(look) - at).normalized()
	_sharp = at.distance_to(spot(focus if focus != null else look))
	_put()

## Moves through points in so many seconds. looks: what it turns to on the way, evenly spread. start and stop are the shares
## of the time that it needs to get up to speed and to come to rest; 0 is a cut into the middle of the move. Await it.
func glide(seconds: float, points: Array, looks: Array, angle := 0.0, start := 0.35, stop := 0.35) -> void:
	_turn += 1
	var turn := _turn
	var curve := _curve([_from] + points)
	var length := curve.get_baked_length()
	var was := fov
	var before := _from + _aim * 4.0
	var goals: Array = looks if looks.size() > 1 else [before] + looks
	var t := 0.0
	while t < seconds and turn == _turn:
		await get_tree().process_frame
		if turn != _turn:
			return
		t = minf(t + get_process_delta_time(), seconds)
		var s := eased(t / seconds, start, stop)
		_from = curve.sample_baked(s * length, true) if length > 0.01 else _from
		var at := s * (goals.size() - 1)
		var i := mini(int(at), goals.size() - 2)
		var a := (spot(goals[i]) - _from).normalized()
		var b := (spot(goals[i + 1]) - _from).normalized()
		var part := at - i
		part = part * part * (3.0 - 2.0 * part) if goals.size() > 2 else part
		_aim = a.slerp(b, part).normalized() if a.dot(b) > -0.99 else b
		if angle > 0.0:
			fov = lerpf(was, angle, s)

## Stays, and keeps its eyes on somebody who moves. Await it.
func stay(seconds: float, look: Variant = null) -> void:
	_turn += 1
	var turn := _turn
	while seconds > 0.0 and turn == _turn:
		await get_tree().process_frame
		var delta := get_process_delta_time()
		seconds -= delta
		if look != null and turn == _turn:
			_aim = _aim.slerp((spot(look) - _from).normalized(), 1.0 - exp(-3.0 * delta)).normalized()

## A distance over time that begins and ends at rest, with an even pace in between.
static func eased(t: float, start: float, stop: float) -> float:
	var top := 1.0 / (1.0 - start / 2.0 - stop / 2.0)
	if t < start:
		return top * t * t / (2.0 * start)
	if t > 1.0 - stop:
		return 1.0 - top * (1.0 - t) * (1.0 - t) / (2.0 * stop)
	return top * (t - start / 2.0)

## The eyes of a person, the middle of a thing, or the place itself.
static func spot(what: Variant) -> Vector3:
	if what is Vector3:
		return what
	if not is_instance_valid(what):
		return Vector3.ZERO
	if what is Character:
		return (what as Character).head_position()
	return (what as Node3D).global_position

static func _curve(points: Array) -> Curve3D:
	var c := Curve3D.new()
	c.bake_interval = 0.05
	for i in points.size():
		var p: Vector3 = points[i]
		var a: Vector3 = points[maxi(i - 1, 0)]
		var b: Vector3 = points[mini(i + 1, points.size() - 1)]
		var along := (b - a).normalized()
		var bend := along if i > 0 and i < points.size() - 1 else Vector3.ZERO
		c.add_point(p, -bend * p.distance_to(a) * 0.33, bend * p.distance_to(b) * 0.33)
	return c

func _process(delta: float) -> void:
	_clock += delta
	if current:
		_put(delta)

func _put(delta := 0.0) -> void:
	var up := Vector3.UP if absf(_aim.y) < 0.98 else Vector3.FORWARD
	var t := Transform3D(Basis.looking_at(_aim, up), _from)
	t.origin += (t.basis.x * sin(_clock * 0.83) + t.basis.y * sin(_clock * 1.27) * 0.6) * SWAY * sway
	global_transform = t
	if body:
		body.place(Transform3D(Basis(Vector3.UP, t.basis.get_euler().y), _from - Vector3(0, 1.66, 0)))
	var lens := attributes as CameraAttributesPractical
	lens.dof_blur_far_enabled = blur > 0.0 and focus != null and RenderingServer.get_current_rendering_method() != "gl_compatibility"
	lens.dof_blur_near_enabled = lens.dof_blur_far_enabled
	if lens.dof_blur_far_enabled:
		_sharp = lerpf(_sharp, _from.distance_to(spot(focus)), 1.0 - exp(-4.0 * delta)) if delta > 0.0 else _sharp
		lens.dof_blur_amount = blur * 0.12
		lens.dof_blur_far_distance = _sharp + 0.35
		lens.dof_blur_far_transition = maxf(_sharp * 1.6, 1.0)
		lens.dof_blur_near_distance = maxf(_sharp - 0.45, 0.1)
		lens.dof_blur_near_transition = _sharp * 0.5
