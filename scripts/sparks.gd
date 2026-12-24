class_name Sparks
extends Node3D
## Bursts, dart trails and fireworks. All are made when the game starts, so none causes a hitch.

var _bursts: Array[CPUParticles3D] = []
var _turn := 0
var _shells: Array[CPUParticles3D] = []
var _next := 0
var _trail: CPUParticles3D


func _ready() -> void:
	for i in 10:
		_bursts.append(_make(36, 0.06))
	for i in 5:
		var p := _make(90, 0.30)
		p.spread = 180.0
		p.lifetime = 1.5
		p.initial_velocity_min = 1.9
		p.initial_velocity_max = 2.3
		p.damping_min = 0.8
		p.damping_max = 1.2
		p.gravity = Vector3(0, -0.9, 0)
		p.hue_variation_min = -0.05
		p.hue_variation_max = 0.05
		_shells.append(p)
	_trail = _make(60, 0.028)
	_trail.one_shot = false
	_trail.explosiveness = 0.0
	_trail.lifetime = 0.45
	_trail.local_coords = false
	_trail.gravity = Vector3(0, -0.3, 0)
	_trail.initial_velocity_min = 0.02
	_trail.initial_velocity_max = 0.12
	_trail.color = Color(1.0, 0.75, 0.35)
	# Once out of sight, so that everything needed is loaded before the first dart.
	burst(Vector3(0, -3, 0), Color.WHITE, 1.0)
	firework(Vector3(0, -6, 0))


func _make(amount: int, size: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = amount
	p.lifetime = 0.8
	p.spread = 180.0
	var template := Pub.halo(Color.WHITE, size)
	var m: StandardMaterial3D = template.material_override
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	template.mesh.surface_set_material(0, m)
	p.mesh = template.mesh
	template.free()
	var fade := Curve.new()
	fade.add_point(Vector2(0, 1))
	fade.add_point(Vector2(0.6, 0.8))
	fade.add_point(Vector2(1, 0))
	p.scale_amount_curve = fade
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.3
	add_child(p)
	return p


func burst(at: Vector3, color: Color, power := 1.0) -> void:
	var p := _bursts[_turn]
	_turn = (_turn + 1) % _bursts.size()
	p.global_position = at
	p.direction = Vector3(0, 0.3, 1)
	p.spread = 85.0
	p.lifetime = 0.6 + 0.2 * power
	p.initial_velocity_min = 0.3 * power
	p.initial_velocity_max = 1.5 * power
	p.gravity = Vector3(0, -2.2, 0)
	p.scale_amount_max = 0.8 + 0.5 * power
	p.color = color
	p.restart()


## A shell high over the wall behind the board.
func firework(at: Vector3) -> void:
	var p := _shells[_next]
	_next = (_next + 1) % _shells.size()
	p.global_position = at
	p.color = Color.from_hsv(randf(), 0.65, 1.0)
	p.restart()


func show_off(count: int) -> void:
	for i in count:
		get_tree().create_timer(0.3 + i * 0.38).timeout.connect(func() -> void:
			firework(Vector3(randf_range(-3.6, 3.6), randf_range(4.6, 5.8), -2.6)))


## Follows a flying dart. Call with null when it has landed.
func follow(dart: Node3D) -> void:
	_trail.emitting = dart != null
	if dart != null:
		_trail.global_position = dart.global_transform * Vector3(0, 0, 0.08)
