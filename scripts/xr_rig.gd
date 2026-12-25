class_name XrRig
extends XROrigin3D
## Headset, controllers and their input. Without a headset it falls back to a mouse, so the game
## can also be tried on a flat screen. `tick` is called by main so the order within a frame is fixed.

signal pinched(hand: int)
signal released(hand: int)
signal undo_pressed
signal menu_pressed
signal recentred
signal session_ready

const STAND_Z := 2.26 ## Where the head goes: a little over the line, as when leaning in to throw.
const PRESS := 0.55
const HOLD_OFFSET := Vector3(0.0, 0.010, -0.035)
## Pixels across, per eye. The first is what the Steam Frame gives games by default. Its screens have
## 2160, but the lenses enlarge the middle, so a sharp middle takes more than that.
const PICTURE: Array[float] = [1728.0, 2160.0, 2700.0]

## Ways of drawing. Fast works around a Godot bug that slows the Steam Frame down (split_pass.gd).
## Foveated also draws less detail away from where the eyes look.
enum {SAFE, FAST, FOVEATED}

const MOVE_SPEED := 0.7


class Hand:
	var aim: XRController3D
	var grip: XRController3D
	var stand_in: Node3D
	var laser: MeshInstance3D
	var samples: Array[Vector4] = []
	var down := false
	var peak := 0.0
	var tracked := false
	var lost_for := 100.0
	var last := Vector3.INF


var xr: OpenXRInterface
var flat := true
var focused := false
var camera := XRCamera3D.new()
var hands: Array[Hand] = [Hand.new(), Hand.new()]

## Tests set this to stand in for a headset.
var start_override := Callable()

## Hands that show only their darts. A controller in the same place would hide them.
var bare: Array[bool] = [false, false]
## How the dart sits in the hand, in degrees. Main copies these from the settings.
var dart_up := 0
var dart_out := 0

var _models: Array[OpenXRRenderModelManager] = []
var _clock := 0.0
var _picture := 0
var _drawing := SAFE
var _width := 1728.0
var _rate := 0.0
var _settle := 5.0
var _frames := 0
var _since := 0.0
var _slow := 0
var _api: OpenXRAPIExtension
var _placed := false
var _place_wait := 0.0
var _mouse := Vector2.ZERO


func start() -> void:
	add_child(camera)
	camera.near = 0.03
	camera.far = 30.0
	if start_override.is_valid():
		start_override.call(self)
		return
	xr = XRServer.find_interface("OpenXR") as OpenXRInterface
	if xr != null and xr.is_initialized():
		flat = false
		_start_xr()
	else:
		print("No headset runtime found: running on the flat screen with the mouse.")
		focused = true
		camera.fov = 48.0
		camera.position = Vector3(0, 1.68, STAND_Z)


func _start_xr() -> void:
	get_viewport().use_xr = true
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_api = OpenXRAPIExtension.new()
	position.z = STAND_Z # Close enough until the headset says where the player stands.
	xr.session_begun.connect(_on_session_begun)
	xr.session_focussed.connect(func() -> void:
		focused = true
		get_tree().paused = false)
	xr.session_visible.connect(func() -> void:
		focused = false
		get_tree().paused = true)
	xr.session_stopping.connect(func() -> void: focused = false)
	xr.instance_exiting.connect(func() -> void: get_tree().quit())
	xr.session_loss_pending.connect(func() -> void: get_tree().quit())
	xr.pose_recentered.connect(recentre)
	add_hands()
	# The runtime's own controller models, when it offers them.
	for i in 2:
		var models := OpenXRRenderModelManager.new()
		models.tracker = [OpenXRRenderModelManager.RENDER_MODEL_TRACKER_LEFT_HAND,
				OpenXRRenderModelManager.RENDER_MODEL_TRACKER_RIGHT_HAND][i]
		add_child(models)
		_models.append(models)
	print("OpenXR runtime: ", xr.get_system_info())


func add_hands() -> void:
	for i in 2:
		var h := hands[i]
		h.aim = _controller(i, &"aim")
		h.grip = _controller(i, &"grip")
		h.stand_in = _stand_in()
		h.grip.add_child(h.stand_in)
		h.laser = Pub.add_mesh(h.aim, Pub.cylinder(0.0012, 0.0012, 1.0, 6),
				_laser_material(), Vector3.ZERO, Vector3(PI / 2, 0, 0))
		h.laser.visible = false


func _on_session_begun() -> void:
	# More frames mean more samples of the throw. The headset itself aims for 90, a PC for 120.
	var want := 90.0 if OS.has_feature("arm64") else 120.0
	var rate := xr.display_refresh_rate
	var best := rate
	for r: float in xr.get_available_display_refresh_rates():
		if r > best and r <= want + 0.5:
			best = r
	if best > rate:
		xr.display_refresh_rate = best
	_apply_picture()
	print("OpenXR refresh rate: %s Hz, chosen from %s" % [best, xr.get_available_display_refresh_rates()])


## Godot drops "_pose" from the names in the action map: the action aim_pose arrives as "aim".
func _controller(i: int, pose: StringName) -> XRController3D:
	var c := XRController3D.new()
	c.tracker = [&"left_hand", &"right_hand"][i]
	c.pose = pose
	add_child(c)
	return c


## A plain grip shape for runtimes that provide no controller model.
func _stand_in() -> Node3D:
	var root := Node3D.new()
	var body := CapsuleMesh.new()
	body.radius = 0.017
	body.height = 0.115
	Pub.add_mesh(root, body, Pub.material(Color(0.07, 0.075, 0.085), 0.6), Vector3(0, 0, 0.015), Vector3(PI / 2, 0, 0))
	Pub.add_mesh(root, Pub.cylinder(0.022, 0.024, 0.012, 24), Pub.material(Color(0.12, 0.125, 0.14), 0.5),
			Vector3(0, 0.014, -0.035))
	return root


func _laser_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 0.80, 0.5, 0.55)
	return m


func head() -> Vector3:
	return camera.global_position


## Balance point of a dart held in this hand.
func hold(hand: int) -> Transform3D:
	if flat:
		var at := camera.global_transform * Vector3(0.10, -0.12, -0.42)
		return Transform3D(Dart.facing(ray(hand)[1]), at)
	# Turning the dart about its balance point changes how it looks and feels, not where it goes.
	var outwards := deg_to_rad(dart_out) * (1.0 if hand == 0 else -1.0)
	var turn := Basis(Vector3.UP, outwards) * Basis(Vector3.RIGHT, deg_to_rad(dart_up))
	return hands[hand].aim.global_transform.orthonormalized() * Transform3D(turn, HOLD_OFFSET)


## [origin, direction] for pointing at menus.
func ray(hand: int) -> Array[Vector3]:
	if flat:
		return [camera.project_ray_origin(_mouse), camera.project_ray_normal(_mouse)]
	var t := hands[hand].aim.global_transform
	return [t.origin, -t.basis.z.normalized()]


func show_laser(hand: int, length: float) -> void:
	if flat:
		return
	var laser := hands[hand].laser
	laser.visible = length > 0.0 and hands[hand].tracked
	if laser.visible:
		laser.scale = Vector3(1, length, 1)
		laser.position = Vector3(0, 0, -length * 0.5)


func pulse(hand: int, strength: float, seconds: float) -> void:
	if not flat:
		hands[hand].aim.trigger_haptic_pulse("haptic", 0.0, strength, seconds, 0.0)


## Puts the player on the line, facing the board, whatever way the room is turned.
func recentre() -> void:
	if flat:
		recentred.emit()
		return
	var forward := -camera.transform.basis.z
	if Vector2(forward.x, forward.z).length() < 0.2:
		forward = camera.transform.basis.y
	var turn := atan2(forward.x, -forward.z)
	var facing := Basis(Vector3.UP, turn)
	var local := facing * camera.transform.origin
	global_transform = Transform3D(facing, Vector3(-local.x, 0.0, STAND_Z - local.z))
	for h in hands:
		h.samples.clear()
	_placed = true
	recentred.emit()


func tick(delta: float) -> void:
	if flat:
		return
	_clock += delta
	var now := _clock
	# The runtime's own time for the poses is steadier than frame timing.
	var predicted := _api.get_predicted_display_time() if _api != null else 0
	if predicted > 0:
		now = fmod(predicted / 1.0e9, 100000.0)
	if not _placed and focused and camera.transform.origin != Vector3.ZERO:
		_place_wait += delta
		if _place_wait > 0.4:
			recentre()
			session_ready.emit()
	for i in 2:
		_tick_hand(i, now, delta)
	_watch_speed(now, delta)
	_move(delta)


## Picture is an index into PICTURE. Drawing is one of SAFE, FAST and FOVEATED.
func set_picture(picture: int, drawing: int) -> void:
	_picture = picture
	_drawing = drawing
	_width = PICTURE[picture]
	_apply_picture()


func _apply_picture() -> void:
	if flat or xr == null or not xr.is_initialized():
		return
	_settle = 2.0
	_slow = 0
	_frames = 0
	var foveated := _drawing == FOVEATED and xr.is_foveation_supported()
	# Safe leaves Godot's drawing completely alone. The other two are still being tried out.
	if (_drawing != SAFE) != (camera.compositor != null):
		camera.compositor = null
		if _drawing != SAFE:
			camera.compositor = Compositor.new()
			camera.compositor.compositor_effects = [SplitPass.new()]
	var level := 3 if foveated else 0
	var remake := xr.foveation_level != level
	if remake:
		xr.foveation_level = level
	var mode := Viewport.VRS_XR if foveated else Viewport.VRS_DISABLED
	if get_viewport().vrs_mode != mode:
		get_viewport().vrs_mode = mode
	var suggested := xr.get_render_target_size().x / xr.render_target_size_multiplier
	if suggested >= 1.0:
		var scale_now := clampf(_width / suggested, 0.5, 2.0)
		if remake and is_equal_approx(scale_now, xr.render_target_size_multiplier):
			scale_now *= 0.99 # The headset's images only take on foveation when they are made again.
		xr.render_target_size_multiplier = scale_now
	print("Picture: %s per eye, drawing %s" % [xr.get_render_target_size(), ["safe", "fast", "foveated"][_drawing]])


## What is really being drawn, for the menu.
func picture_status() -> String:
	if flat or xr == null:
		return ""
	var size := xr.get_render_target_size()
	var text := "Drawing %d × %d per eye" % [size.x, size.y]
	if _rate > 0.0:
		text += ", %d of %d frames a second" % [roundi(_rate), roundi(xr.display_refresh_rate)]
	if _drawing == FOVEATED:
		if not xr.is_foveation_supported():
			text += ", no foveation here"
		else:
			text += ", sharpest where you look" if xr.is_eye_gaze_interaction_supported() else ", sharpest in the middle"
	if _width < PICTURE[_picture]:
		text += ". Lowered to stay smooth"
	return text


## A smooth picture matters more than a sharp one. When frames keep arriving late, this draws a
## little less sharply.
func _watch_speed(now: float, delta: float) -> void:
	if xr == null or not focused:
		_frames = 0
		return
	_settle -= delta
	if _settle > 0.0:
		return
	if _frames == 0:
		_since = now
	_frames += 1
	if now - _since < 1.0:
		return
	_rate = (_frames - 1) / (now - _since)
	_frames = 0
	var full := xr.display_refresh_rate if xr.display_refresh_rate > 1.0 else 72.0
	_slow = _slow + 1 if _rate < full * 0.88 else 0
	if _slow < 2:
		return
	if _width <= PICTURE[0]:
		return
	# A headset that misses its beat drops to half the frames, so there is a long way to go.
	_width = maxf(_width * (0.80 if _rate < full * 0.7 else 0.88), PICTURE[0])
	print("Only %.0f of %.0f frames a second, so drawing less." % [_rate, full])
	_apply_picture()


## True when no controller has been tracked for a while.
func hands_lost() -> bool:
	return not flat and _clock > 2.0 and hands[0].lost_for > 2.0 and hands[1].lost_for > 2.0


func _tick_hand(i: int, now: float, delta: float) -> void:
	var h := hands[i]
	var was := h.tracked
	h.tracked = h.aim.get_is_active() and h.aim.get_has_tracking_data()
	var has_model := not _models.is_empty() and _models[i].get_child_count() > 0
	h.lost_for = 0.0 if h.tracked else h.lost_for + delta
	h.stand_in.visible = h.tracked and not has_model and not bare[i]
	if not _models.is_empty():
		_models[i].visible = not bare[i]
	if not h.tracked:
		h.samples.clear()
		if was:
			h.laser.visible = false
	else:
		var p := hold(i).origin
		# A repeated pose is a dropped tracking update, not a hand that stopped.
		if p != h.last and (h.samples.is_empty() or now > h.samples[-1].w):
			h.samples.append(Vector4(p.x, p.y, p.z, now))
			h.last = p
		while not h.samples.is_empty() and now - h.samples[0].w > ThrowModel.HISTORY:
			h.samples.remove_at(0)
	_squeeze(i, maxf(h.aim.get_float(&"trigger"), h.aim.get_float(&"grip")))


## Press at just over half way. Release as soon as the finger clearly eases off, not when the
## trigger is all the way out, which would be several frames later.
func _squeeze(i: int, value: float) -> void:
	var h := hands[i]
	if h.down:
		h.peak = maxf(h.peak, value)
		if value < maxf(h.peak - 0.30, 0.20):
			h.down = false
			released.emit(i)
	elif value > PRESS and (h.peak == 0.0 or value > h.peak):
		h.down = true
		h.peak = value
		pinched.emit(i)
	elif value < 0.35:
		h.peak = 0.0


func _move(delta: float) -> void:
	for h in hands:
		var stick := h.aim.get_vector2(&"stick")
		if stick.length() > 0.25:
			var at := head()
			var to := Vector2(clampf(at.x + stick.x * MOVE_SPEED * delta, -1.2, 1.2),
					clampf(at.z - stick.y * MOVE_SPEED * delta, 1.0, 3.6))
			var step := Vector3(to.x - at.x, 0, to.y - at.z)
			global_position += step
			h.samples.clear()


func connect_buttons() -> void:
	if flat:
		return
	for h in hands:
		h.aim.button_pressed.connect(_on_button)


func _on_button(action: String) -> void:
	match action:
		"undo":
			undo_pressed.emit()
		"menu":
			menu_pressed.emit()
		"stick_click":
			recentre()


func _unhandled_input(event: InputEvent) -> void:
	if not flat:
		return
	if event is InputEventMouse:
		_mouse = (event as InputEventMouse).position
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			pinched.emit(1)
		else:
			released.emit(1)
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			menu_pressed.emit()
		elif event.keycode == KEY_U:
			undo_pressed.emit()
