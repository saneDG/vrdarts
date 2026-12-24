class_name Pub
extends Node3D
## The room, and the board with its surround. Everything that moves with the board height is
## under `board`, whose origin is the centre of the bull on the face of the board.

const FONT_BOLD := preload("res://assets/fonts/barlow-condensed-latin-700-normal.woff2")
const AMBER := Color(1.0, 0.66, 0.36)

var board := Node3D.new()
var crowd := Crowd.new()

var _packs := {}
var _time := 0.0
var _floating: Array[Node3D] = []
var _flames: Array[Node3D] = []
var _flame_mesh: Mesh
var _flame_material: StandardMaterial3D


func _ready() -> void:
	_environment()
	_hall()
	_furniture()
	_candles()
	add_child(crowd)
	add_child(board)
	board.position.y = BoardMath.BULL_HEIGHT
	_board()


func _process(delta: float) -> void:
	_time += delta
	for i in _floating.size():
		var c := _floating[i]
		c.position.y = (c.get_meta("y") as float) + sin(_time * 0.7 + i * 1.9) * 0.05
	for i in _flames.size():
		var k := 1.0 + 0.10 * sin(_time * 9.0 + i * 2.3) + 0.06 * sin(_time * 23.0 + i)
		_flames[i].scale = Vector3(1.0 / k, k, 1.0 / k)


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
	var sky := Sky.new()
	var panorama := PanoramaSkyMaterial.new()
	panorama.panorama = load("res://assets/textures/sky.jpg")
	sky.sky_material = panorama
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	# Cool moonlight everywhere, warm light from the flames.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.60, 1.0)
	env.ambient_light_energy = 0.42
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 1.8
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-43, 153, 0)
	moon.light_color = Color(0.70, 0.76, 1.0)
	moon.light_energy = 0.30
	moon.light_specular = 0.0
	add_child(moon)


func _light(pos: Vector3, color: Color, energy: float, reach: float) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	l.omni_attenuation = 1.2
	l.light_specular = 0.0
	add_child(l)


## A KayKit model. All props of a pack share one small picture of colours, so they draw quickly.
func _prop(id: String, pos: Vector3, turn := 0.0, size := 0.55, shadow := 0.0) -> Node3D:
	var node: Node3D = (load("res://assets/kaykit/props/%s.glb" % id) as PackedScene).instantiate()
	var pack := "halloween" if id in ["pumpkin_orange_jackolantern", "skull_candle"] else "dungeon"
	if not _packs.has(pack):
		var m := material(Color.WHITE, 1.0)
		m.albedo_texture = load("res://assets/kaykit/%s.png" % pack)
		m.metallic_specular = 0.15
		_packs[pack] = m
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = _packs[pack]
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = pos
	node.rotation.y = deg_to_rad(turn)
	node.scale = Vector3.ONE * size
	add_child(node)
	if shadow > 0.0:
		soft_shadow(self, Vector3(pos.x, 0.004, pos.z), shadow)
	return node


## A soft dark spot on the floor. It makes things stand on the ground without real shadows.
static func soft_shadow(parent: Node3D, pos: Vector3, radius: float) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * radius * 2.0
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = load("res://assets/textures/glow.png")
	m.albedo_color = Color(0.02, 0.01, 0.05, 0.75)
	m.render_priority = -1
	add_mesh(parent, quad, m, pos, Vector3(-PI / 2, 0, 0))


static func halo(color: Color, size: float) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_texture = load("res://assets/textures/glow.png")
	m.albedo_color = color
	var node := MeshInstance3D.new()
	node.mesh = quad
	node.material_override = m
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


func _flame(pos: Vector3, size: float) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	add_child(root)
	var flame := MeshInstance3D.new()
	if _flame_mesh == null:
		_flame_mesh = Dart._lathe([[0.0, 0.0], [0.10, 0.17], [0.26, 0.24], [0.48, 0.20], [0.78, 0.08], [1.0, 0.0]], 10)
		_flame_material = StandardMaterial3D.new()
		_flame_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flame_material.albedo_color = Color(1.0, 0.78, 0.30)
	flame.mesh = _flame_mesh
	flame.material_override = _flame_material
	flame.rotation.x = -PI / 2
	flame.scale = Vector3.ONE * size
	var holder := Node3D.new()
	holder.add_child(flame)
	root.add_child(holder)
	_flames.append(holder)
	var glow_node := halo(Color(1.0, 0.50, 0.16, 0.55), size * 5.5)
	glow_node.position.y = size * 0.45
	root.add_child(glow_node)
	return root


func _hall() -> void:
	const S := 0.75 # The walls are four units wide and high. This makes them three metres.
	for x in [-3.0, 0.0, 3.0]:
		_prop("wall" if x == 0.0 else "wall_arched", Vector3(x, 0, -0.475), 0, S)
		_prop("wall_arched" if x == 0.0 else "wall", Vector3(x, 0, 9.275), 180, S)
		for z in [1.4, 4.4, 7.4]:
			var tile := _prop("floor_wood_large", Vector3(x, -0.0385, z), 0, S)
			tile.scale = Vector3(S, S, S * 1.0001)
	for z in [1.4, 4.4, 7.4]:
		var open: bool = z == 4.4
		_prop("wall_archedwindow_open" if open else "wall", Vector3(-4.875, 0, z), 90, S)
		_prop("wall_archedwindow_open" if open else "wall", Vector3(4.875, 0, z), -90, S)
	for corner: Array in [[-4.5, 0.0, 45.0], [4.5, 0.0, -45.0], [-4.5, 8.8, 135.0], [4.5, 8.8, -135.0]]:
		_prop("pillar", Vector3(corner[0], 0, corner[1]), corner[2], S)
	_prop("banner_shield_blue", Vector3(-3.0, 0, -0.475), 0, S)
	_prop("banner_shield_red", Vector3(3.0, 0, -0.475), 0, S)
	for side: float in [-1.0, 1.0]:
		_prop("banner_patternB_yellow", Vector3(side * 4.875, 0, 1.4), -side * 90, S)
		_prop("banner_triple_green", Vector3(side * 4.875, 0, 7.4), -side * 90, S)
		_prop("torch_mounted", Vector3(side * 1.80, 2.32, -0.09), 0, 0.6)
		_flame(Vector3(side * 1.80, 2.66, 0.10), 0.26)
		_prop("torch_mounted", Vector3(side * 4.49, 2.15, 2.9), -side * 90, 0.6)
		_flame(Vector3(side * 4.30, 2.49, 2.9), 0.26)
	_prop("sword_shield_gold", Vector3(0, 2.35, 8.86), 180, 0.8)
	# Dark ground under everything, so no sky shows through the seams.
	add_mesh(self, box(Vector3(11.0, 0.05, 11.0)), material(Color(0.07, 0.035, 0.04), 1.0), Vector3(0, -0.045, 4.4))
	# Mat and throw line. The far edge of the line is 2.37 m from the face of the board.
	add_mesh(self, box(Vector3(0.80, 0.006, 3.0)), material(Color(0.16, 0.05, 0.22), 1.0), Vector3(0, 0.003, 1.45))
	for x: float in [-0.385, 0.385]:
		add_mesh(self, box(Vector3(0.03, 0.007, 3.0)), material(Color(0.75, 0.52, 0.16), 0.8), Vector3(x, 0.0035, 1.45))
	add_mesh(self, box(Vector3(0.74, 0.012, 0.038)), glow(Color(1.0, 0.68, 0.22), 1.6),
			Vector3(0, 0.008, BoardMath.OCHE - 0.019))
	_light(Vector3(-1.9, 2.5, 0.9), AMBER, 1.9, 5.0)
	_light(Vector3(1.9, 2.5, 0.9), AMBER, 1.9, 5.0)
	_light(Vector3(-3.7, 2.3, 3.2), AMBER, 1.5, 4.5)
	_light(Vector3(3.7, 2.3, 3.2), AMBER, 1.5, 4.5)
	_light(Vector3(0.0, 2.4, 7.0), Color(1.0, 0.62, 0.34), 2.0, 5.5)


func _furniture() -> void:
	# By the board: treasure on one side, barrels on the other.
	_prop("chest_gold", Vector3(3.75, 0, 0.55), -35, 0.5, 0.75)
	_prop("coin_stack_large", Vector3(3.05, 0, 0.30), 20, 0.36, 0.40)
	_prop("barrel_large_decorated", Vector3(-3.85, 0, 0.55), 30, 0.46, 0.70)
	_prop("barrel_large", Vector3(-3.10, 0, 0.28), 0, 0.36, 0.52)
	_prop("pumpkin_orange_jackolantern", Vector3(-3.10, 0.92, 0.30), 15, 0.26)
	# Tables at both sides, a little behind the line.
	_prop("table_medium_tablecloth_decorated_B", Vector3(-3.25, 0, 4.4), 10, 0.60, 1.0)
	_prop("chair", Vector3(-3.25, 0, 3.55), 180, 0.62, 0.40)
	_prop("stool", Vector3(-2.45, 0, 4.75), 0, 0.62, 0.38)
	_prop("table_long_decorated_A", Vector3(3.30, 0, 4.7), 0, 0.60, 1.3)
	_prop("chair", Vector3(2.35, 0, 4.2), 90, 0.62, 0.40)
	_prop("stool", Vector3(2.45, 0, 5.2), 0, 0.62, 0.38)
	# The bar at the far end.
	for x: float in [-1.25, 1.25]:
		_prop("table_long", Vector3(x, 0, 7.3), 90, 0.625, 1.5)
	_prop("keg_decorated", Vector3(-2.9, 0, 8.2), 180, 0.62, 1.2)
	_prop("keg", Vector3(2.9, 0, 8.2), 180, 0.62, 1.0)
	_prop("skull_candle", Vector3(0.35, 0.62, 7.3), 180, 0.24)
	_flame(Vector3(0.36, 0.91, 7.31), 0.05)
	_prop("candle_triple", Vector3(-1.9, 0.62, 7.25), 0, 0.30)
	var bottles: Array[String] = ["bottle_A_green", "bottle_A_brown", "bottle_B_green", "bottle_C_brown"]
	for shelf: float in [-1.0, 1.0]:
		_prop("shelves", Vector3(shelf * 1.5, 0.35, 9.275), 180, 0.75)
		for i in 6:
			_prop(bottles[(i * 3 + int(shelf)) % 4], Vector3(shelf * 1.5 - 0.6 + i * 0.24, 1.04 if i % 2 else 1.04, 8.94), i * 50, 0.42)
	_prop("barrel_small_stack", Vector3(4.0, 0, 7.4), -90, 0.55, 0.9)
	_prop("box_stacked", Vector3(-4.0, 0, 6.9), 80, 0.55, 0.9)


func _candles() -> void:
	# Candles hang in the air over the hall, well above and behind the darts' path.
	var r := RandomNumberGenerator.new()
	r.seed = 4
	for i in 22:
		var a := i * TAU / 22.0
		var ring := 1.0 if i % 2 else 0.68
		var pos := Vector3(cos(a) * 3.5 * ring, r.randf_range(2.75, 3.5), 4.3 + sin(a) * 3.7 * ring)
		if absf(pos.x) < 1.0 and pos.z < 2.8:
			continue
		var candle := _flame(pos + Vector3.UP * 0.02, 0.065)
		candle.set_meta("y", candle.position.y)
		_floating.append(candle)
		var wax := _prop("candle_thin", Vector3.ZERO, r.randf() * 360, 0.34)
		remove_child(wax)
		var top := 0.0
		for mesh: MeshInstance3D in wax.find_children("*", "MeshInstance3D", true, false):
			top = maxf(top, mesh.get_aabb().end.y)
		wax.position = Vector3(0, -top * 0.34, 0)
		candle.add_child(wax)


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
