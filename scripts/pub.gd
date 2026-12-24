class_name Pub
extends Node3D
## The room, and the board with its surround. Everything that moves with the board height is
## under `board`, whose origin is the centre of the bull on the face of the board.

const FONT_BOLD := preload("res://assets/fonts/barlow-condensed-latin-700-normal.woff2")
const AMBER := Color(1.0, 0.72, 0.42)

var board := Node3D.new()


func _ready() -> void:
	_environment()
	_room()
	_furniture()
	add_child(board)
	board.position.y = BoardMath.BULL_HEIGHT
	_board()


static func material(color: Color, rough := 0.7, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m


static func glow(color: Color, energy := 2.0) -> StandardMaterial3D:
	var m := material(color)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


static func textured(tex: String, tile: float, rough: float, tint := Color.WHITE) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/room.gdshader")
	m.set_shader_parameter("albedo_map", load("res://assets/textures/%s.png" % tex))
	m.set_shader_parameter("normal_map", load("res://assets/textures/%s_n.png" % tex))
	m.set_shader_parameter("tile", tile)
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("tint", tint)
	return m


static func add_mesh(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO,
		shadow := false) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	node.rotation = rot
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


static func box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


static func cylinder(r_top: float, r_bottom: float, h: float, sides := 32) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = r_top
	m.bottom_radius = r_bottom
	m.height = h
	m.radial_segments = sides
	m.rings = 1
	return m


func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.01, 0.008, 0.006)
	# A small warm sky that is only used for reflections on metal and varnish.
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.75, 0.55, 0.36)
	sky_mat.sky_horizon_color = Color(0.20, 0.12, 0.07)
	sky_mat.ground_horizon_color = Color(0.16, 0.09, 0.05)
	sky_mat.ground_bottom_color = Color(0.03, 0.02, 0.015)
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1.0, 0.82, 0.66)
	env.ambient_light_energy = 0.32
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 1.6
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)


func _light(pos: Vector3, color: Color, energy: float, reach: float) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	l.omni_attenuation = 1.3
	l.light_specular = 0.4
	add_child(l)


func _room() -> void:
	var brick := textured("brick", 1.15, 0.92, Color(0.46, 0.43, 0.44))
	var wood := textured("panel", 0.85, 0.5)
	var floor_mat := textured("floor", 1.3, 0.42)
	var paint := material(Color(0.075, 0.15, 0.13), 0.85)
	add_mesh(self, box(Vector3(6.4, 0.1, 6.4)), floor_mat, Vector3(0, -0.05, 2.4))
	add_mesh(self, box(Vector3(6.4, 0.1, 6.4)), material(Color(0.05, 0.04, 0.035), 0.95), Vector3(0, 2.95, 2.4))
	add_mesh(self, box(Vector3(6.4, 3, 0.1)), brick, Vector3(0, 1.45, -0.15))
	add_mesh(self, box(Vector3(6.4, 3, 0.1)), paint, Vector3(0, 1.45, 5.55))
	for side: float in [-1.0, 1.0]:
		add_mesh(self, box(Vector3(0.1, 3, 6.4)), paint, Vector3(side * 3.2, 1.45, 2.4))
		add_mesh(self, box(Vector3(0.04, 1.05, 6.4)), wood, Vector3(side * 3.14, 0.525, 2.4))
		add_mesh(self, box(Vector3(0.08, 0.05, 6.4)), wood, Vector3(side * 3.12, 1.07, 2.4))
	for z: float in [0.6, 2.4, 4.2]:
		add_mesh(self, box(Vector3(6.4, 0.16, 0.18)), wood, Vector3(0, 2.83, z))
	# Mat and throw line. The far edge of the bar is 2.37 m from the face of the board.
	add_mesh(self, box(Vector3(0.75, 0.006, 3.0)), material(Color(0.022, 0.024, 0.026), 0.95), Vector3(0, 0.003, 1.5))
	add_mesh(self, box(Vector3(0.75, 0.012, 0.038)), glow(Color(1.0, 0.62, 0.22), 1.2),
			Vector3(0, 0.008, BoardMath.OCHE - 0.019))
	_light(Vector3(-1.9, 2.25, 1.9), AMBER, 2.4, 5.2)
	_light(Vector3(1.9, 2.25, 1.9), AMBER, 2.4, 5.2)
	_light(Vector3(0.0, 2.3, 4.3), AMBER, 2.2, 5.0)
	for x: float in [-1.9, 1.9]:
		_pendant(Vector3(x, 2.25, 1.9))
	_pendant(Vector3(0, 2.3, 4.3))


func _pendant(pos: Vector3) -> void:
	add_mesh(self, cylinder(0.05, 0.19, 0.16), material(Color(0.03, 0.09, 0.07), 0.35, 0.3), pos + Vector3.UP * 0.1)
	add_mesh(self, cylinder(0.004, 0.004, 0.55, 6), material(Color.BLACK), pos + Vector3.UP * 0.45)
	var bulb := SphereMesh.new()
	bulb.radius = 0.045
	bulb.height = 0.09
	bulb.radial_segments = 16
	bulb.rings = 8
	add_mesh(self, bulb, glow(Color(1.0, 0.80, 0.52), 3.0), pos + Vector3.UP * 0.02)


func _furniture() -> void:
	var wood := textured("panel", 0.85, 0.4)
	var iron := material(Color(0.03, 0.03, 0.032), 0.45, 0.6)
	# Two tall tables with stools, clear of the throwing lane.
	for side: float in [-1.0, 1.0]:
		var at := Vector3(side * 2.35, 0, 2.7)
		add_mesh(self, cylinder(0.32, 0.32, 0.04, 40), wood, at + Vector3.UP * 1.05)
		add_mesh(self, cylinder(0.03, 0.03, 1.03, 12), iron, at + Vector3.UP * 0.52)
		add_mesh(self, cylinder(0.22, 0.24, 0.03, 32), iron, at + Vector3.UP * 0.015)
		for z: float in [-0.62, 0.62]:
			var stool := at + Vector3(side * 0.1, 0, z)
			add_mesh(self, cylinder(0.17, 0.16, 0.06, 32), material(Color(0.20, 0.035, 0.03), 0.5), stool + Vector3.UP * 0.75)
			add_mesh(self, cylinder(0.02, 0.02, 0.72, 10), iron, stool + Vector3.UP * 0.36)
			add_mesh(self, cylinder(0.17, 0.18, 0.02, 28), iron, stool + Vector3.UP * 0.01)
		_glass(at + Vector3(side * -0.1, 1.07, 0.06))
	# Bar along the back wall.
	add_mesh(self, box(Vector3(4.2, 1.05, 0.45)), wood, Vector3(0, 0.525, 5.1))
	add_mesh(self, box(Vector3(4.4, 0.05, 0.6)), textured("floor", 1.3, 0.25), Vector3(0, 1.075, 5.08))
	var colors: Array[Color] = [Color(0.10, 0.22, 0.08), Color(0.30, 0.13, 0.03), Color(0.35, 0.26, 0.10),
		Color(0.05, 0.13, 0.16), Color(0.22, 0.05, 0.04)]
	for shelf in 2:
		var y := 1.55 + shelf * 0.45
		add_mesh(self, box(Vector3(3.4, 0.03, 0.2)), wood, Vector3(0, y, 5.4))
		for i in 15:
			var x := -1.5 + i * 0.214
			var h := 0.20 + 0.05 * ((i * 7 + shelf * 3) % 3)
			var glass := material(colors[(i * 3 + shelf) % 5], 0.12)
			add_mesh(self, cylinder(0.034, 0.036, h, 14), glass, Vector3(x, y + 0.015 + h / 2, 5.4))
			add_mesh(self, cylinder(0.012, 0.016, 0.09, 10), glass, Vector3(x, y + 0.055 + h, 5.4))


func _glass(pos: Vector3) -> void:
	add_mesh(self, cylinder(0.040, 0.031, 0.115, 24), material(Color(0.62, 0.27, 0.04), 0.1), pos + Vector3.UP * 0.058)
	add_mesh(self, cylinder(0.042, 0.040, 0.022, 24), material(Color(0.95, 0.90, 0.78), 0.9), pos + Vector3.UP * 0.126)


func _board() -> void:
	# Wooden back panel, soft surround, then the board. The faces of the surround and the board
	# both sit at z = 0.
	var back := add_mesh(board, box(Vector3(0.96, 0.96, 0.05)), textured("panel", 0.85, 0.45), Vector3(0, 0, -0.075))
	back.name = "Back"
	add_mesh(board, cylinder(BoardMath.R_SURROUND, BoardMath.R_SURROUND, 0.045, 96),
			material(Color(0.016, 0.017, 0.019), 0.95), Vector3(0, 0, -0.0245), Vector3(PI / 2, 0, 0))
	var disc := _disc(BoardMath.R_BOARD, 96)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/board.gdshader")
	mat.set_shader_parameter("sisal", load("res://assets/textures/sisal.png"))
	add_mesh(board, disc, mat, Vector3.ZERO)
	var band := TorusMesh.new()
	band.inner_radius = BoardMath.R_BOARD - 0.002
	band.outer_radius = BoardMath.R_BOARD + 0.003
	band.rings = 96
	band.ring_segments = 8
	add_mesh(board, band, material(Color(0.6, 0.6, 0.62), 0.3, 0.8), Vector3.ZERO, Vector3(PI / 2, 0, 0))
	for i in 20:
		var label := Label3D.new()
		label.text = str(BoardMath.ORDER[i])
		label.font = FONT_BOLD
		label.font_size = 96
		label.pixel_size = 0.00036
		label.outline_size = 0
		label.modulate = Color(0.92, 0.91, 0.88)
		label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		var a := i * TAU / 20.0
		label.position = Vector3(sin(a), cos(a), 0) * 0.198 + Vector3(0, 0, 0.0015)
		# Lower numbers are turned so none of them reads upside down.
		label.rotation.z = -a + (PI if i > 5 and i < 15 else 0.0)
		board.add_child(label)
	# Halo light around the surround, and one shadow-casting spot for the darts.
	var halo := TorusMesh.new()
	halo.inner_radius = 0.352
	halo.outer_radius = 0.366
	halo.rings = 96
	halo.ring_segments = 8
	add_mesh(board, halo, glow(Color(1.0, 0.86, 0.66), 2.2), Vector3(0, 0, -0.035), Vector3(PI / 2, 0, 0))
	var spot := SpotLight3D.new()
	spot.position = Vector3(0.28, 1.0, 1.25)
	board.add_child(spot)
	spot.basis = Basis.looking_at(-spot.position, Vector3.UP)
	spot.light_color = Color(1.0, 0.93, 0.82)
	spot.light_energy = 1.25
	spot.spot_range = 3.2
	spot.spot_angle = 24.0
	spot.spot_angle_attenuation = 0.7
	spot.shadow_enabled = true
	spot.shadow_bias = 0.012
	spot.shadow_normal_bias = 0.3
	spot.shadow_blur = 0.8


static func _disc(radius: float, sides: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3(0, 0, 1))
	for i in sides:
		var a := i * TAU / sides
		var b := (i + 1) * TAU / sides
		st.add_vertex(Vector3.ZERO)
		st.add_vertex(Vector3(sin(a), cos(a), 0) * radius)
		st.add_vertex(Vector3(sin(b), cos(b), 0) * radius)
	return st.commit()
