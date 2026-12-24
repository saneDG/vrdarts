class_name Aimer
extends Node3D
## Fun aiming. Point the dart at the board and a ring shows where it will go. A throw has three parts:
##
## AIMING  The ring follows the dart. Holding the dart still locks it.
## LOCKED  The hand is still where it aimed. Trembling changes nothing, but turning the dart towards
##         another place aims again.
## DRAWN   The hand has gone back for the throw. That always tips a controller, so tipping no longer
##         counts. A hand that has come to rest can still nudge the ring a little.
##
## It also keeps the dart itself steady. Fingers turn a real dart while the arm swings, so that it
## keeps facing the board. A controller can't do that, so the game does.
##
## It belongs to the board: x and y are positions on its face, and z is the distance from it.

signal locked_on

enum {AIMING, LOCKED, DRAWN}

const REACH := 0.30 ## Pointing further than this from the bull is not aiming at the board.
const TURN := 16.0 ## How quickly the dart turns to where it should point.

const DWELL := 0.22 ## Seconds of holding still that lock the ring,
const STEADY := 0.028 ## and how far it may wander meanwhile, in metres on the board.
const LEAVE := 0.035 ## Pointing this far from a locked ring may be a new aim,
const LEAVE_TIME := 0.16 ## if the hand hasn't started to draw back by then.

const DRAW := 0.035 ## The hand has gone this far back, in metres: a throw has begun.
const AWAY := 0.09 ## Or this far in any direction.
const FAST := 0.45 ## Or it moves this quickly, in m/s.
const HOME := 0.045 ## Back to within this of where it aimed, the hand is aiming again.

const NUDGE := 0.12 ## How much of a turn counts while drawn,
const NUDGE_MAX := 0.045 ## and how far it can move the ring in all, in metres.
const REST := 0.12 ## Slower than this, in m/s, a drawn hand is at rest.
const GIVE_UP := 0.8 ## Resting this long while pointing elsewhere on the board is a new aim.

var state := AIMING
var target := Vector2.ZERO
## Steadies the dart without showing the ring, for the more realistic ways of aiming.
var quiet := false
var locked: bool:
	get:
		return state != AIMING

var _point := Vector2.ZERO ## Where the dart points, smoothed.
var _seen := false ## It points at the board.
var _anchor := Vector2.ZERO
var _still := 0.0
var _leaving := 0.0
var _home := Vector3.ZERO ## Where the hand was when it aimed.
var _lock := Vector2.ZERO ## The ring before any nudge.
var _start := Vector2.ZERO ## Where it first locked.
var _rest := 0.0
var _rest_point := Vector2.INF
var _nudge := Vector2.ZERO
var _back := 0.0
var _past: Array[Dictionary] = []
var _velocity := Vector3.ZERO
var _speed := 0.0
var _last := Vector3.INF
var _time := 0.0
var _shown := Vector2.INF
var _facing := Quaternion.IDENTITY
var _fresh := true
var _ring: MeshInstance3D
var _dot: MeshInstance3D
var _material: StandardMaterial3D


func _ready() -> void:
	_material = Pub.lit(Color.WHITE)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.0130
	torus.outer_radius = 0.0172
	torus.rings = 40
	torus.ring_segments = 8
	_ring = Pub.add_mesh(self, torus, _material, Vector3.ZERO, Vector3(PI / 2, 0, 0))
	var ball := SphereMesh.new()
	ball.radius = 0.0034
	ball.height = 0.0068
	ball.radial_segments = 14
	ball.rings = 7
	_dot = Pub.add_mesh(self, ball, _material, Vector3.ZERO)
	visible = false


func reset() -> void:
	state = AIMING
	_seen = false
	_still = 0.0
	_leaving = 0.0
	_speed = 0.0
	_velocity = Vector3.ZERO
	_last = Vector3.INF
	_past.clear()
	_shown = Vector2.INF
	_fresh = true
	visible = false


## Follows a dart held at `from`, pointing along `dir`, both seen from the board.
func track(from: Vector3, dir: Vector3, delta: float) -> void:
	if delta <= 0.0:
		return
	_time += delta
	if _last != Vector3.INF:
		# Averaged as a direction first, so that trembling on the spot doesn't count as moving.
		_velocity = _velocity.lerp((from - _last) / delta, 1.0 - exp(-delta * 18.0))
		_speed = _velocity.length()
	_last = from
	var raw := _pointed(from, dir)
	# Small movements are smoothed a lot, so a trembling hand still aims well. Big ones pass.
	if not _seen:
		_point = raw
	else:
		var far := clampf(_point.distance_to(raw) / 0.08, 0.0, 1.0)
		_point = _point.lerp(raw, 1.0 - exp(-delta * lerpf(6.0, 30.0, far)))
	_seen = raw != Vector2.INF and raw.length() < REACH
	if not _seen:
		_point = raw if raw != Vector2.INF else Vector2(9, 9)
	_remember(from)
	match state:
		AIMING:
			_aim(from, delta)
		LOCKED:
			_hold(from, delta)
		DRAWN:
			_draw_back(from, raw, delta)
	_show(delta)


## Where the dart points on the plane of the board, or INF when it points away from it.
func _pointed(from: Vector3, dir: Vector3) -> Vector2:
	if dir.z > -0.05 or from.z < 0.05:
		return Vector2.INF
	var p := from + dir * (from.z / -dir.z)
	return Vector2(p.x, p.y)


func _remember(from: Vector3) -> void:
	_past.append({"time": _time, "from": from, "point": _point, "seen": _seen})
	while _time - (_past[0].time as float) > 0.6:
		_past.pop_front()


func _aim(from: Vector3, delta: float) -> void:
	# A throw that begins before the ring has locked uses the aim from just before the hand moved.
	var start := _ready_moment(from)
	if not start.is_empty():
		_lock_at(start.point, start.from)
		state = DRAWN
		return
	if _seen and _speed < FAST:
		if _still == 0.0 or _point.distance_to(_anchor) > STEADY:
			_anchor = _point
			_still = 0.0
		_still += delta
		_anchor = _anchor.lerp(_point, 1.0 - exp(-delta * 4.0))
		if _still >= DWELL:
			_lock_at(_point, from)
	else:
		_still = 0.0


## The last moment before the hand set off backwards, if it has just done so. {} if not.
func _ready_moment(from: Vector3) -> Dictionary:
	var front := -1
	for i in range(_past.size() - 1, -1, -1):
		if front < 0 or (_past[i].from as Vector3).z < (_past[front].from as Vector3).z - 0.004:
			front = i
	if front < 0 or from.z - (_past[front].from as Vector3).z < DRAW:
		return {}
	# The dart tips a little before the hand visibly moves, so look slightly further back.
	var wanted: float = _past[front].time - 0.08
	for i in range(front, -1, -1):
		if _past[i].time <= wanted or i == 0:
			return _past[i] if _past[i].seen else {}
	return {}


func _hold(from: Vector3, delta: float) -> void:
	var away := from - _home
	if away.z > DRAW or away.length() > AWAY or _speed > FAST:
		state = DRAWN
		_rest = 0.0
		_rest_point = Vector2.INF
		_nudge = Vector2.ZERO
		_back = 0.0
		return
	if _speed < 0.08:
		_home = _home.lerp(from, 1.0 - exp(-delta * 2.0))
	var off := _point.distance_to(_lock)
	if off < LEAVE:
		_leaving = 0.0
		if off < 0.018 and _speed < 0.08: # Settle gently onto what the player really points at.
			_lock = _lock.lerp(_point, 1.0 - exp(-delta * 1.2))
			target = _lock
		return
	# The dart has turned away. Wait a moment: at the start of a throw the hand is about to go back.
	_leaving += delta
	if _leaving > LEAVE_TIME and _speed < 0.25:
		state = AIMING
		_still = 0.0


func _draw_back(from: Vector3, raw: Vector2, delta: float) -> void:
	if _speed > REST:
		_rest = 0.0
		_back = 0.0
		if _rest_point != Vector2.INF: # Moving on. Keep the nudge, and measure the next one afresh.
			_lock += _nudge
			_lock = _start + (_lock - _start).limit_length(NUDGE_MAX)
			_nudge = Vector2.ZERO
			_rest_point = Vector2.INF
		return
	_rest += delta
	if from.distance_to(_home) < HOME:
		# The throw was called off, and the hand is back where it aims.
		_back += delta
		if _back > 0.2:
			state = LOCKED
			_leaving = 0.0
			_home = from
		return
	_back = 0.0
	if raw == Vector2.INF or _rest < 0.12:
		return
	if _rest_point == Vector2.INF:
		_rest_point = _point
		_nudge = Vector2.ZERO
	var turned := (_point - _rest_point) * NUDGE
	_nudge = turned.limit_length(NUDGE_MAX)
	target = _start + (_lock + _nudge - _start).limit_length(NUDGE_MAX)
	if _rest > GIVE_UP and _seen and _point.distance_to(target) > 0.10 and _point.distance_to(_rest_point) < 0.05 \
			and _point.length() < BoardMath.R_BOARD:
		state = AIMING
		_still = 0.0
		_past.clear()


func _lock_at(point: Vector2, from: Vector3) -> void:
	state = LOCKED
	target = point
	_lock = point
	_start = point
	_home = from
	_still = 0.0
	_leaving = 0.0
	_rest = 0.0
	_rest_point = Vector2.INF
	_nudge = Vector2.ZERO
	locked_on.emit()


## A fresh squeeze of the trigger says "there", without waiting.
func lock_now() -> void:
	if state == AIMING and _seen and _last != Vector3.INF:
		_lock_at(_point, _last)


## Which way the dart should face, seen from the board. `raw` is how the controller holds it.
func steady(raw: Transform3D, delta: float) -> Basis:
	var want := raw.basis.orthonormalized().get_rotation_quaternion()
	if locked or _seen:
		var at := target if locked else _point
		want = Dart.facing(Vector3(at.x, at.y, 0.0) - raw.origin).get_rotation_quaternion()
	_facing = want if _fresh else _facing.slerp(want, 1.0 - exp(-delta * TURN))
	_fresh = false
	return Basis(_facing)


func _show(delta: float) -> void:
	visible = (locked or _seen) and not quiet
	if not visible:
		_shown = Vector2.INF
		return
	var at := target if locked else _point
	_shown = at if _shown == Vector2.INF else _shown.lerp(at, 1.0 - exp(-delta * 22.0))
	position = Vector3(_shown.x, _shown.y, 0.006)
	_material.albedo_color = Color(0.35, 1.0, 0.75) if locked else Color(1.0, 0.95, 0.8)
	var size := 1.6
	if locked:
		size = 1.0 + 0.05 * sin(_time * 7.0)
	else: # Closes in while the dart is held still, to show that it's about to lock.
		size = lerpf(1.7, 1.1, clampf(_still / DWELL, 0.0, 1.0))
	_ring.scale = Vector3.ONE * size


## Where the dart lands: the ring, eased towards a treble, double or bull right next to it, plus a
## little of how the throw really went.
static func landing(aim: Vector2, thrown: Vector2) -> Vector2:
	return BoardMath.magnet(aim, 0.7, 0.014) + (thrown - aim).limit_length(0.10) * 0.045
