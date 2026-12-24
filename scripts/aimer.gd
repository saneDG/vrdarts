class_name Aimer
extends Node3D
## Fun aiming. Point the dart at the board and a marker shows where it will go. Holding it there for
## a moment locks the marker, and the throw then only has to be a throw.
##
## It also keeps the dart itself steady. Fingers turn a real dart while the arm swings, so that it
## keeps facing the board. A controller can't do that, so the game does.
##
## It belongs to the board: x and y are positions on its face.

const DWELL := 0.18 ## Seconds of steady pointing that lock the marker.
const TURN := 16.0 ## How quickly the dart turns to where it should point.
const STEADY := 0.030 ## How far the marker may wander meanwhile, in metres.
const REACH := 0.30 ## Pointing further than this from the bull is not aiming at the board.
const STILL := 0.55 ## A hand faster than this, in m/s, is throwing and not aiming.

var locked := false
var target := Vector2.ZERO
## Steadies the dart without showing the marker, for the more realistic ways of aiming.
var quiet := false

var _point := Vector2.ZERO
var _anchor := Vector2.ZERO
var _steady := 0.0
var _seen := false
var _last := Vector3.INF
var _time := 0.0
var _ring: MeshInstance3D
var _dot: MeshInstance3D
var _facing := Quaternion.IDENTITY
var _fresh := true
var _material: StandardMaterial3D


func _ready() -> void:
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var torus := TorusMesh.new()
	torus.inner_radius = 0.0135
	torus.outer_radius = 0.0170
	torus.rings = 32
	torus.ring_segments = 6
	_ring = Pub.add_mesh(self, torus, _material, Vector3.ZERO, Vector3(PI / 2, 0, 0))
	var ball := SphereMesh.new()
	ball.radius = 0.0032
	ball.height = 0.0064
	ball.radial_segments = 12
	ball.rings = 6
	_dot = Pub.add_mesh(self, ball, _material, Vector3.ZERO)
	visible = false


func reset() -> void:
	locked = false
	_steady = 0.0
	_seen = false
	_last = Vector3.INF
	_fresh = true
	visible = false


## Follows a dart held at `from`, pointing along `dir`, both seen from the board.
func track(from: Vector3, dir: Vector3, delta: float) -> void:
	_time += delta
	var speed := 0.0 if _last == Vector3.INF or delta <= 0.0 else from.distance_to(_last) / delta
	_last = from
	var hit := Vector2.INF
	if dir.z < -0.05 and from.z > 0.05:
		var p := from + dir * (from.z / -dir.z)
		if Vector2(p.x, p.y).length() < REACH:
			hit = Vector2(p.x, p.y)
	if hit != Vector2.INF and speed < STILL:
		if not _seen:
			_seen = true
			_point = hit
			_anchor = hit
			_steady = 0.0
		# Small movements are smoothed a lot, so a trembling hand still aims well. Big ones pass.
		var far := _point.distance_to(hit)
		_point = _point.lerp(hit, 1.0 - exp(-delta * lerpf(5.0, 30.0, clampf(far / 0.08, 0.0, 1.0))))
		if _point.distance_to(_anchor) < STEADY:
			_steady += delta
			_anchor = _anchor.lerp(_point, 1.0 - exp(-delta * 4.0))
		else:
			_anchor = _point
			_steady = 0.0
		if _steady >= DWELL:
			locked = true
			target = _point
	else:
		# Swinging the arm. Whatever was locked stays.
		_seen = false
		_steady = 0.0
	_show()


## A fresh squeeze of the trigger says "there", without waiting.
func lock_now() -> void:
	if _seen:
		locked = true
		target = _point


## Which way the dart should face, seen from the board. `raw` is how the controller holds it.
func steady(raw: Transform3D, delta: float) -> Basis:
	var want := raw.basis.orthonormalized().get_rotation_quaternion()
	if locked or _seen:
		var at := target if locked else _point
		want = Dart.facing(Vector3(at.x, at.y, 0.0) - raw.origin).get_rotation_quaternion()
	_facing = want if _fresh else _facing.slerp(want, 1.0 - exp(-delta * TURN))
	_fresh = false
	return Basis(_facing)


func _show() -> void:
	visible = (locked or _seen) and not quiet
	if not visible:
		return
	# Once locked, the marker stays until the dart points steadily somewhere else. Tipping the hand
	# back for the throw only sweeps past, so it changes nothing.
	var at := target if locked else _point
	if position != Vector3.ZERO:
		at = at.lerp(Vector2(position.x, position.y), 0.5)
	position = Vector3(at.x, at.y, 0.004)
	var on := locked
	_material.albedo_color = Color(0.35, 1.0, 0.75) if on else Color(1.0, 0.95, 0.8)
	var size := (1.0 + 0.06 * sin(_time * 7.0)) if on else 1.7
	_ring.scale = Vector3.ONE * size


## Where the dart lands: the marker, eased towards a treble, double or bull right next to it, plus a
## little of how the throw really went.
static func landing(aim: Vector2, thrown: Vector2) -> Vector2:
	return BoardMath.magnet(aim, 0.7, 0.014) + (thrown - aim).limit_length(0.10) * 0.045
