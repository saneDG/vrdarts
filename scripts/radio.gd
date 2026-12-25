class_name Radio
extends Node3D
## A radio on a barrel by the throwing line. Its keys are pressed by touching them, or with the
## trigger next to them, and its knob is held with the trigger and turned.
##
## It faces +Z. The origin is the middle of its underside.

signal touched(hand: int, strength: float)

const BOLD := preload("res://assets/fonts/barlow-condensed-latin-700-normal.woff2")
const MEDIUM := preload("res://assets/fonts/barlow-condensed-latin-500-normal.woff2")
## Title, file and composer. Licences are in assets/music/CREDITS.txt.
const TRACKS := [
	["Spinning Tavern", "spinning_tavern", "Jonathan Shaw"],
	["Night Town", "night_town", "Angus Macnaughton"],
	["Tavern in the Mist", "tavern_in_the_mist", "Wildfire Games"],
	["Mountain Idyll", "mountain_idyll", "Wildfire Games"],
	["Sylvan Waltz", "sylvan_waltz", "Otto Halmén"],
	["King's Feast", "kings_feast", "RandomMind"],
	["Hearthlight", "hearthlight", "Frame Darts"],
	["Moon over the Hall", "moon_over_the_hall", "Frame Darts"],
	["The Mage's Waltz", "the_mages_waltz", "Frame Darts"],
	["Northern Lights", "northern_lights", "Frame Darts"],
	["Last Round", "last_round", "Frame Darts"],
]
const SIZE := Vector3(0.34, 0.20, 0.13)
const KEY := Vector3(0.062, 0.020, 0.046)
const KEY_UP := 0.010 ## How far a key stands out of the lid.
const NEAR := 0.075 ## How close the trigger works, in metres.
const KNOB_TURN := 2.4 ## Radians from silent to the middle, and from there to full.

var music := AudioStreamPlayer3D.new()
var _settings: Node
var _static := AudioStreamPlayer3D.new()
var _keys: Array[Dictionary] = []
var _knob := Node3D.new()
var _needle: MeshInstance3D
var _title: Label3D
var _composer: Label3D
var _dial: StandardMaterial3D
var _held_by := -1
var _grip := 0.0
var _grip_volume := 0.0
var _wait := 0.0
var _last := [Vector3.INF, Vector3.INF]


func _ready() -> void:
	# Fetched by path, so that scripts which only mention the room load without the settings.
	_settings = get_node("/root/Settings")
	_build()
	for p: AudioStreamPlayer3D in [music, _static]:
		p.position = Vector3(0, 0.1, 0.05)
		p.unit_size = 4.0
		p.max_db = 0.0
		p.panning_strength = 0.6
		p.bus = &"Music"
		add_child(p)
	_static.stream = load("res://assets/sounds/static.wav")
	music.finished.connect(func() -> void: step(1, false))
	refresh()
	if _settings.music_on:
		_tune_in(1.5)


## The next track, or with -1 the one before.
func step(by: int, noise := true) -> void:
	_settings.music_track = posmod(_settings.music_track + by, TRACKS.size())
	_settings.music_on = true
	if noise:
		_static.play()
	_tune_in(0.35 if noise else 1.5)
	refresh()


func toggle() -> void:
	_settings.music_on = not _settings.music_on
	if _settings.music_on:
		_static.play()
		_tune_in(0.35)
	else:
		_wait = 0.0
		music.stop()
	refresh()


func _tune_in(seconds: float) -> void:
	music.stop()
	_wait = seconds


## Brings dial, title and knob in line with the settings.
func refresh() -> void:
	var on: bool = _settings.music_on
	var track: int = clampi(_settings.music_track, 0, TRACKS.size() - 1)
	_title.text = TRACKS[track][0] if on else "Off"
	_composer.text = "by " + TRACKS[track][2] if on else ""
	_title.modulate = Color(0.16, 0.07, 0.02) if on else Color(0.55, 0.45, 0.35)
	_dial.albedo_color = Color(1.0, 0.76, 0.40) if on else Color(0.12, 0.09, 0.07)
	_knob.rotation.z = (0.5 - _settings.music_volume) * 2.0 * KNOB_TURN


func _process(delta: float) -> void:
	if _wait > 0.0:
		_wait -= delta
		if _wait <= 0.0 and _settings.music_on:
			music.stream = load("res://assets/music/%s.ogg" % TRACKS[clampi(_settings.music_track, 0, TRACKS.size() - 1)][1])
			music.play()
	var at := lerpf(-0.075, 0.075, float(_settings.music_track) / (TRACKS.size() - 1))
	_needle.position.x = lerpf(_needle.position.x, at, 1.0 - exp(-delta * 9.0))
	for k in _keys:
		var down: bool = k.down[0] or k.down[1] or k.flash > 0.0
		k.flash = maxf(k.flash - delta, 0.0)
		var y := SIZE.y + (KEY_UP * 0.5 - KEY.y * 0.5 if not down else -KEY.y * 0.5 + 0.002)
		k.node.position.y = lerpf(k.node.position.y, y, 1.0 - exp(-delta * 40.0))


## Follows a hand that may touch the radio. `hold` is where it would hold a dart, in the room.
func touch(hand: int, hold: Transform3D, delta: float) -> void:
	var t := global_transform.affine_inverse() * hold
	if _held_by == hand:
		_turn(t)
	var speed := 0.0 if _last[hand] == Vector3.INF else t.origin.distance_to(_last[hand]) / maxf(delta, 0.001)
	_last[hand] = t.origin
	for k in _keys:
		var p: Vector3 = t.origin - k.at
		var over := absf(p.x) < KEY.x * 0.5 + 0.006 and absf(p.z) < KEY.z * 0.5 + 0.02
		if k.down[hand]:
			if not over or p.y > 0.022:
				k.down[hand] = false
		elif over and p.y < 0.008 and p.y > -0.05 and speed < 1.5 and _held_by != hand:
			k.down[hand] = true
			_press(k, hand)


func _press(k: Dictionary, hand: int) -> void:
	touched.emit(hand, 0.5)
	(k.action as Callable).call()


## The trigger was pulled at `hold`. True when the radio used it.
func grab(hand: int, hold: Transform3D) -> bool:
	var t := global_transform.affine_inverse() * hold
	if t.origin.distance_to(_knob.position) < NEAR:
		_held_by = hand
		_grip = _angle(t)
		_grip_volume = _settings.music_volume
		touched.emit(hand, 0.3)
		return true
	var best := {}
	for k in _keys:
		if t.origin.distance_to(k.at) < NEAR and (best.is_empty() or t.origin.distance_to(k.at) < t.origin.distance_to(best.at)):
			best = k
	if best.is_empty():
		return false
	if not best.down[hand]: # Touching it has already pressed it.
		best.flash = 0.12
		_press(best, hand)
	return true


func let_go(hand: int) -> bool:
	if _held_by != hand:
		return false
	_held_by = -1
	return true


## How far the hand is turned about the knob's axis.
func _angle(t: Transform3D) -> float:
	var x := t.basis.x
	return atan2(x.y, x.x)


func _turn(t: Transform3D) -> void:
	var turned := wrapf(_angle(t) - _grip, -PI, PI)
	# Clockwise is louder, as on any radio. The radio is seen from the front, so that is negative.
	var volume: float = clampf(_grip_volume - turned / 1.6, 0.0, 1.0)
	if int(volume * 20) != int(_settings.music_volume * 20):
		touched.emit(_held_by, 0.12)
	_settings.music_volume = volume
	_settings.apply_volume()
	refresh()


# --- What it looks like -------------------------------------------------------------------------

func _build() -> void:
	var wood := Pub.textured("panel", 0.30, 0.6, Color(1.25, 0.95, 0.75))
	var brass := Pub.material(Color(0.80, 0.56, 0.20), 0.8)
	brass.metallic_specular = 0.2
	var dark := Pub.material(Color(0.045, 0.030, 0.028), 1.0)
	Pub.add_mesh(self, _slab(SIZE.x, SIZE.y, SIZE.z, 0.035), wood, Vector3(0, SIZE.y / 2, 0))
	Pub.add_mesh(self, _slab(SIZE.x - 0.020, SIZE.y - 0.020, 0.004, 0.027), brass, Vector3(0, SIZE.y / 2, SIZE.z / 2 + 0.001))
	Pub.add_mesh(self, _slab(SIZE.x - 0.030, SIZE.y - 0.030, 0.004, 0.023), dark, Vector3(0, SIZE.y / 2, SIZE.z / 2 + 0.003))
	for x: float in [-0.12, 0.12]:
		for z: float in [-0.04, 0.04]:
			Pub.add_mesh(self, Pub.cylinder(0.012, 0.010, 0.012, 14), brass, Vector3(x, -0.005, z))
	var front := SIZE.z / 2 + 0.005
	# Loudspeaker: cloth behind brass bars.
	Pub.add_mesh(self, Pub.cylinder(0.052, 0.052, 0.004, 48), Pub.material(Color(0.42, 0.20, 0.13), 1.0),
			Vector3(-0.095, 0.082, front), Vector3(PI / 2, 0, 0))
	var rim := TorusMesh.new()
	rim.inner_radius = 0.049
	rim.outer_radius = 0.056
	rim.rings = 48
	rim.ring_segments = 8
	Pub.add_mesh(self, rim, brass, Vector3(-0.095, 0.082, front + 0.002), Vector3(PI / 2, 0, 0))
	for i in 5:
		var y := (i - 2) * 0.018
		Pub.add_mesh(self, Pub.box(Vector3(2.0 * sqrt(0.051 * 0.051 - y * y), 0.0045, 0.004)), brass,
				Vector3(-0.095, 0.082 + y, front + 0.004))
	# Dial with its needle and the name of the track.
	_dial = Pub.lit(Color.WHITE)
	Pub.add_mesh(self, _slab(0.180, 0.050, 0.004, 0.010), brass, Vector3(0.060, 0.143, front))
	Pub.add_mesh(self, _slab(0.172, 0.042, 0.004, 0.007), _dial, Vector3(0.060, 0.143, front + 0.0015))
	var scale_root := Node3D.new()
	scale_root.position = Vector3(0.060, 0.143, front + 0.004)
	add_child(scale_root)
	for i in 21:
		var tall := 0.009 if i % 5 == 0 else 0.005
		Pub.add_mesh(scale_root, Pub.box(Vector3(0.0009, tall, 0.0006)), Pub.lit(Color(0.30, 0.14, 0.05)),
				Vector3(-0.075 + i * 0.0075, 0.0165 - tall / 2, 0))
	_needle = Pub.add_mesh(scale_root, Pub.box(Vector3(0.0022, 0.016, 0.001)), Pub.lit(Color(0.85, 0.08, 0.05)), Vector3(0, 0.010, 0.0008))
	_title = Label3D.new()
	_title.font = BOLD
	_title.font_size = 96
	_title.pixel_size = 0.00020
	_title.outline_size = 0
	_title.position = Vector3(0, -0.0085, 0.001)
	_title.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	scale_root.add_child(_title)
	# Volume knob.
	_knob.position = Vector3(0.105, 0.062, front + 0.012)
	add_child(_knob)
	Pub.add_mesh(_knob, Pub.cylinder(0.024, 0.027, 0.024, 32), brass, Vector3.ZERO, Vector3(PI / 2, 0, 0))
	Pub.add_mesh(_knob, Pub.cylinder(0.018, 0.018, 0.003, 32), dark, Vector3(0, 0, 0.012), Vector3(PI / 2, 0, 0))
	Pub.add_mesh(_knob, Pub.box(Vector3(0.0035, 0.014, 0.003)), Pub.lit(Color(1.0, 0.85, 0.55)), Vector3(0, 0.010, 0.0135))
	_word("Volume", Vector3(0.036, 0.062, front + 0.001), 0.00016)
	_composer = _word("", Vector3(0.060, 0.1085, front + 0.001), 0.00013)
	# Keys in the lid.
	Pub.add_mesh(self, Pub.box(Vector3(0.232, 0.004, 0.058)), dark, Vector3(0, SIZE.y - 0.0008, 0.002))
	_key(-0.075, "back", func() -> void: step(-1))
	_key(0.0, "power", toggle)
	_key(0.075, "on", func() -> void: step(1))


func _word(text: String, pos: Vector3, size: float) -> Label3D:
	var l := Label3D.new()
	l.font = MEDIUM
	l.font_size = 96
	l.pixel_size = size
	l.outline_size = 0
	l.text = text
	l.modulate = Color(0.86, 0.72, 0.48)
	l.position = pos
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	add_child(l)
	return l


func _key(x: float, sign_id: String, action: Callable) -> void:
	var node := Node3D.new()
	node.position = Vector3(x, SIZE.y, 0.002)
	add_child(node)
	var cream := Pub.material(Color(0.90, 0.82, 0.66), 0.9)
	Pub.add_mesh(node, _slab(KEY.x, KEY.z, KEY.y, 0.007), cream, Vector3.ZERO, Vector3(-PI / 2, 0, 0))
	var ink := Pub.lit(Color(0.25, 0.10, 0.05))
	var top := KEY.y / 2 + 0.0006
	if sign_id == "power":
		var ring := TorusMesh.new()
		ring.inner_radius = 0.0075
		ring.outer_radius = 0.0105
		ring.rings = 32
		ring.ring_segments = 6
		Pub.add_mesh(node, ring, ink, Vector3(0, top - 0.0008, 0))
		Pub.add_mesh(node, Pub.box(Vector3(0.003, 0.0012, 0.011)), ink, Vector3(0, top + 0.0006, -0.008))
	else:
		var way := 1.0 if sign_id == "on" else -1.0
		for i in 2:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			st.set_normal(Vector3.UP)
			var from := (i - 1) * 0.011 * way
			var points: Array[Vector3] = [Vector3(from, 0, -0.009), Vector3(from + 0.012 * way, 0, 0), Vector3(from, 0, 0.009)]
			if way < 0.0:
				points.reverse()
			for q in points:
				st.add_vertex(q)
			Pub.add_mesh(node, st.commit(), ink, Vector3(0, top, 0))
	_keys.append({"node": node, "at": Vector3(x, SIZE.y + KEY_UP, 0.002), "action": action, "down": [false, false], "flash": 0.0})


## A board with rounded corners and softened edges, facing +Z.
static func _slab(w: float, h: float, d: float, r: float) -> ArrayMesh:
	var ease_in := minf(d * 0.25, 0.006)
	var outline := func(inset: float) -> PackedVector2Array:
		var out := PackedVector2Array()
		var rr := maxf(r - inset, 0.0005)
		for c in 4:
			var mid := Vector2((w / 2 - inset - rr) * (1 if c in [0, 3] else -1), (h / 2 - inset - rr) * (1 if c < 2 else -1))
			for i in 7:
				out.append(mid + Vector2.from_angle(c * PI / 2 + i * PI / 12) * rr)
		return out
	var full: PackedVector2Array = outline.call(0.0)
	var small: PackedVector2Array = outline.call(ease_in)
	var rings := [[small, d / 2], [full, d / 2 - ease_in], [full, -d / 2 + ease_in], [small, -d / 2]]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := full.size()
	for face in 2:
		var ring: PackedVector2Array = small
		var z := d / 2 if face == 0 else -d / 2
		st.set_normal(Vector3(0, 0, 1 if face == 0 else -1))
		for i in n:
			var a := Vector3(ring[i].x, ring[i].y, z)
			var b := Vector3(ring[(i + 1) % n].x, ring[(i + 1) % n].y, z)
			for q: Vector3 in [Vector3(0, 0, z), b, a] if face == 0 else [Vector3(0, 0, z), a, b]:
				st.add_vertex(q)
	for k in 3:
		for i in n:
			var j := (i + 1) % n
			var quad: Array[Vector3] = []
			var normals: Array[Vector3] = []
			for corner: Array in [[k, i], [k, j], [k + 1, i], [k + 1, j]]:
				var p: Vector2 = rings[corner[0]][0][corner[1]]
				quad.append(Vector3(p.x, p.y, rings[corner[0]][1]))
				var c := int(corner[1]) / 7
				var side := Vector2.from_angle(c * PI / 2 + (int(corner[1]) % 7) * PI / 12)
				normals.append(Vector3(side.x, side.y, [1.0, 0.0, -1.0][k]).normalized())
			for idx: int in [0, 1, 2, 2, 1, 3]:
				st.set_normal(normals[idx])
				st.add_vertex(quad[idx])
	return st.commit()
