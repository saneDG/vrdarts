class_name Dart
extends Node3D
## One dart. The origin is the balance point where it's held, and the tip points along -Z.

signal landed(dart: Dart)

const TIP := ThrowModel.TIP
const EMBED := 0.011
const WALL_Z := -0.05

enum {HELD, FLYING, STUCK, FALLING, RESTING}

static var _mesh_cache := {}

var state := HELD
var hit := Vector2.ZERO
var bed := Vector2i.ZERO
## Set when landed: "board", "surround" or "wall".
var surface := ""

var _tip0: Vector3
var _v: Vector3
var _t := 0.0
var _t_hit := 0.0
var _offset := Vector3.ZERO
var _q0 := Quaternion.IDENTITY
var _bull := Vector3.ZERO
var _spin := Vector3.ZERO
var _rest_vel := Vector3.ZERO
var _quiver := 0.0
var _stuck_basis := Basis.IDENTITY


func build(flight_color: Color) -> void:
	_part("point", Pub.material(Color(0.75, 0.76, 0.78), 0.22, 0.9),
			[[-0.066, 0.0003], [-0.060, 0.0011], [-0.031, 0.0012]])
	_part("barrel", Pub.material(Color(0.42, 0.43, 0.46), 0.33, 0.85), _barrel())
	_part("shaft", Pub.material(Color(0.03, 0.03, 0.035), 0.4),
			[[0.021, 0.0026], [0.024, 0.0031], [0.060, 0.0021], [0.088, 0.0017]])
	var node := MeshInstance3D.new()
	if not _mesh_cache.has("flight"):
		_mesh_cache["flight"] = _flights()
	node.mesh = _mesh_cache["flight"]
	var mat := Pub.material(flight_color, 0.45)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	node.material_override = mat
	add_child(node)


func _part(id: String, mat: Material, profile: Array) -> void:
	if not _mesh_cache.has(id):
		_mesh_cache[id] = _lathe(profile)
	var node := MeshInstance3D.new()
	node.mesh = _mesh_cache[id]
	node.material_override = mat
	add_child(node)


static func _barrel() -> Array:
	var p := [[-0.031, 0.0012], [-0.029, 0.0030]]
	for i in 11:
		var z := -0.026 + i * 0.0040
		p.append_array([[z, 0.00345], [z + 0.0022, 0.00345], [z + 0.0024, 0.0030], [z + 0.0038, 0.0030]])
	p.append([0.021, 0.0026])
	return p


## Turns a [z, radius] outline into a round mesh.
static func _lathe(profile: Array, sides := 14) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in profile.size() - 1:
		var z0: float = profile[i][0]
		var r0: float = profile[i][1]
		var z1: float = profile[i + 1][0]
		var r1: float = profile[i + 1][1]
		var slope := Vector2(z1 - z0, -(r1 - r0)).normalized()
		for k in sides:
			var quad: Array[Array] = []
			for a: float in [k * TAU / sides, (k + 1) * TAU / sides]:
				var out := Vector3(cos(a), sin(a), 0)
				var n := (out * slope.x + Vector3(0, 0, slope.y)).normalized()
				quad.append([out * r0 + Vector3(0, 0, z0), n])
				quad.append([out * r1 + Vector3(0, 0, z1), n])
			for idx: int in [0, 2, 1, 1, 2, 3]:
				st.set_normal(quad[idx][1])
				st.add_vertex(quad[idx][0])
	return st.commit()


static func _flights() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var shape: Array[Vector2] = [Vector2(0.0015, 0.050), Vector2(0.0175, 0.061), Vector2(0.0195, 0.070),
		Vector2(0.0190, 0.087), Vector2(0.0150, 0.092), Vector2(0.0015, 0.092)]
	for f in 4:
		var a := f * TAU / 4.0 + TAU / 8.0
		var out := Vector3(cos(a), sin(a), 0)
		st.set_normal(Vector3(-sin(a), cos(a), 0))
		for i in range(1, shape.size() - 1):
			for q: Vector2 in [shape[0], shape[i], shape[i + 1]]:
				st.add_vertex(out * q.x + Vector3(0, 0, q.y))
	return st.commit()


## Starts the flight. `from` is where the balance point was `age` seconds ago, when the throw
## really happened. The dart blends from the hand onto that path within a few frames.
func throw_from(from: Vector3, velocity: Vector3, age: float, bull: Vector3) -> void:
	var held := global_transform
	state = FLYING
	_bull = bull
	_v = velocity
	_tip0 = from + velocity.normalized() * TIP
	_t = age
	_t_hit = maxf((_bull.z - _tip0.z) / _v.z, 0.0) if _v.z < -0.01 else INF
	_q0 = held.basis.get_rotation_quaternion()
	_offset = held.origin - _path_origin(_t)
	if _t >= _t_hit:
		_t = maxf(_t_hit - 0.001, 0.0)


func _velocity(t: float) -> Vector3:
	return _v + Vector3.DOWN * ThrowModel.GRAVITY * t


func _path_origin(t: float) -> Vector3:
	return ThrowModel.position_at(_tip0, _v, t) - _velocity(t).normalized() * TIP


static func facing(dir: Vector3) -> Basis:
	return Basis.looking_at(dir, Vector3.UP if absf(dir.normalized().y) < 0.98 else Vector3.BACK)


func _process(delta: float) -> void:
	match state:
		FLYING:
			_fly(delta)
		STUCK:
			if _quiver > 0.0:
				_quiver = maxf(_quiver - delta, 0.0)
				var k := _quiver / 0.35
				global_basis = _stuck_basis * Basis(Vector3.RIGHT, sin(_quiver * 150.0) * 0.045 * k * k)
				global_position = _bull + Vector3(hit.x, hit.y, 0) + global_basis.z * (TIP - EMBED)
		FALLING:
			_rest_vel += Vector3.DOWN * ThrowModel.GRAVITY * delta
			global_position += _rest_vel * delta
			global_basis = global_basis.orthonormalized().rotated(_spin.normalized(), _spin.length() * delta)
			if global_position.y < 0.008:
				global_position.y = 0.008
				if _rest_vel.y < -1.0:
					_rest_vel = Vector3(_rest_vel.x * 0.4, -_rest_vel.y * 0.25, _rest_vel.z * 0.4)
					_spin *= 0.4
				else:
					state = RESTING
				var d := global_basis.z
				d.y = 0.0
				global_basis = facing(-d if d.length() > 0.05 else Vector3.FORWARD)


func _fly(delta: float) -> void:
	_t += delta
	if _t >= _t_hit:
		_impact()
		return
	var age := maxf(_t, 0.0)
	var settle := exp(-age * 22.0)
	var along := facing(_velocity(_t)).get_rotation_quaternion()
	var basis_now := Basis(along.slerp(_q0, settle))
	# A small fading wobble, as the flights pull the dart straight.
	basis_now = basis_now * Basis(Vector3.RIGHT, sin(age * 42.0) * 0.05 * exp(-age * 7.0))
	_offset *= exp(-delta * 26.0)
	global_transform = Transform3D(basis_now, _path_origin(_t) + _offset)
	if global_position.y < 0.01:
		surface = "floor"
		_rest_vel = _velocity(_t) * Vector3(0.3, -0.2, 0.3)
		_spin = Vector3(6, 2, 0)
		state = FALLING
		landed.emit(self)


func _impact() -> void:
	var at := ThrowModel.position_at(_tip0, _v, _t_hit)
	hit = Vector2(at.x - _bull.x, at.y - _bull.y)
	var r := hit.length()
	if at.y < 0.0 or r > BoardMath.R_SURROUND:
		surface = "wall"
		_rest_vel = Vector3(_v.x * 0.15, 0.3, 0.7)
		_spin = Vector3(-9, 1.5, 0)
		global_position = at + Vector3(0, 0, TIP)
		state = FALLING
	else:
		surface = "board" if r <= BoardMath.R_BOARD else "surround"
		bed = BoardMath.score_at(hit)
		var dir := _velocity(_t_hit).normalized()
		dir = Vector3(dir.x, dir.y * 0.45, dir.z).normalized()
		stick(hit, dir, _bull)
		_quiver = 0.35
	landed.emit(self)


## Puts the dart in the board directly. Also used when undo restores darts.
func stick(p: Vector2, dir: Vector3, bull: Vector3) -> void:
	state = STUCK
	hit = p
	bed = BoardMath.score_at(p)
	_bull = bull
	_stuck_basis = facing(dir)
	global_transform = Transform3D(_stuck_basis,
			_bull + Vector3(p.x, p.y, 0) + _stuck_basis.z * (TIP - EMBED))


func stuck_direction() -> Vector3:
	return -_stuck_basis.z
