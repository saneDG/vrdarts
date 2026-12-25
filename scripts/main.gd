extends Node3D
## Runs the game: who throws, what a dart scored, when to move on, and the menu.

enum {MENU, THROW, WAIT, WARM_UP}

const FLIGHTS := Color(0.85, 0.10, 0.08)
const WARM_UP_DARTS := 5
const HELP := "Hold the trigger, throw,\nand let go."
const HELP_PICK := "Your other hand holds the darts.\nReach over and hold the trigger to take one.\nThen throw and let go."
const HELP_AIM := "Hold the trigger and point at the board\nuntil the ring turns green.\nThen draw back and throw."
const REACH := 0.18 ## How near the darts the throwing hand has to be, in metres.

var pub := Pub.new()
var rig := XrRig.new()
var rules := MatchRules.new()
var menu := MenuUi.new()
var updater := Updater.new()
var aimer := Aimer.new()
var sparks := Sparks.new()
var menu_panel := Panel3D.new()
var score := ScoreUi.new()
var score_panel := Panel3D.new()
var cursor: MeshInstance3D
var banner: Label3D
var lost: Label3D

var state := MENU
var hand := 1
var armed := false
var held: Dart
var bunch: Array[Dart] = [] ## Darts waiting in the other hand.
var near_bunch := false
var idle := 0.0
var preview: Dart ## Shown in the free hand while the menu is open.
var flying: Dart
var stuck: Array[Dart] = []
var timer := 0.0
var next_step := Callable()
var playing := false
var warm: Array[Dictionary] = []
var pending_raw := {}
var ui_hand := 1
var players_audio := {}
var _banner_time := 0.0
var _smooth_head := 1.6


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(pub)
	add_child(rig)
	rig.start()
	rig.set_picture(Settings.picture, Settings.drawing)
	rig.connect_buttons()
	hand = Settings.last_hand
	ui_hand = hand
	_build_panels()
	_load_sounds()
	rig.pinched.connect(_on_pinched)
	rig.released.connect(_on_released)
	rig.undo_pressed.connect(undo)
	rig.menu_pressed.connect(toggle_menu)
	rig.recentred.connect(_on_recentred)
	pub.radio.touched.connect(func(h: int, strength: float) -> void:
		rig.pulse(h, strength, 0.02)
		if strength > 0.4:
			play("click", pub.radio.global_position))
	rig.session_ready.connect(_begin)
	menu.start_match.connect(start_match)
	menu.resume.connect(close_menu)
	menu.warm_up.connect(start_warm_up)
	menu.recentre.connect(func() -> void: rig.recentre())
	menu.height_changed.connect(set_board_height)
	menu.hand_changed.connect(func() -> void: hand = Settings.last_hand)
	menu.picture_changed.connect(func() -> void: rig.set_picture(Settings.picture, Settings.drawing))
	menu.music_changed.connect(func() -> void:
		if (Settings.music_volume > 0.0) != Settings.music_on:
			pub.radio.toggle()
		pub.radio.refresh())
	menu.quit.connect(func() -> void:
		Settings.save()
		get_tree().quit())
	menu.update.connect(_on_update)
	updater.changed.connect(_on_update_changed)
	add_child(updater)
	menu.show_update(updater)
	updater.check()
	menu.hovered.connect(func() -> void: play("hover", ui_position()))
	menu.clicked.connect(func() -> void:
		play("click", ui_position())
		rig.pulse(ui_hand, 0.3, 0.02))
	_refresh_score()
	if rig.flat:
		_begin.call_deferred()


func _begin() -> void:
	if Settings.warmed_up or rig.flat:
		open_menu()
	else:
		start_warm_up()


func _build_panels() -> void:
	add_child(menu_panel)
	menu_panel.setup(menu, Vector2i(1500, 1260), Vector2(1.5, 1.26))
	menu_panel.visible = false
	pub.board.add_child(score_panel)
	score_panel.setup(score, Vector2i(int(ScoreUi.W), int(ScoreUi.H)), Vector2(0.95, 1.15))
	score_panel.position = Vector3(-1.10, 0.0, 0.10)
	score_panel.rotation.y = deg_to_rad(24)
	Pub.add_mesh(score_panel, Pub.box(Vector3(1.0, 1.2, 0.03)), pub.textured("panel", 0.85, 0.45), Vector3(0, 0, -0.022))
	cursor = Pub.add_mesh(self, SphereMesh.new(), Pub.glow(Color(1.0, 0.8, 0.5), 1.5), Vector3.ZERO)
	(cursor.mesh as SphereMesh).radius = 0.006
	(cursor.mesh as SphereMesh).height = 0.012
	cursor.visible = false
	pub.board.add_child(aimer)
	aimer.locked_on.connect(func() -> void:
		if not aimer.quiet:
			rig.pulse(hand, 0.2, 0.012))
	add_child(sparks)
	banner = _wall_text(pub.board, 150, Vector3(0, 0.53, 0.02))
	banner.text = ""
	for i in WARM_UP_DARTS:
		var d := Dart.new()
		d.build(FLIGHTS)
		d.visible = false
		add_child(d)
		bunch.append(d)
	preview = Dart.new()
	preview.build(FLIGHTS)
	preview.visible = false
	add_child(preview)
	lost = _wall_text(pub.board, 80, Vector3(0, -0.56, 0.03))
	lost.text = "Can't find your controllers.\nPick them up and press a button."
	lost.modulate = MenuUi.ACCENT
	lost.visible = false
	# Controls, on a small board to the right.
	var card := Node3D.new()
	card.position = Vector3(1.05, 0.0, 0.08)
	card.rotation.y = deg_to_rad(-24)
	pub.board.add_child(card)
	Pub.add_mesh(card, Pub.box(Vector3(0.72, 0.86, 0.03)), pub.textured("panel", 0.85, 0.45), Vector3(0, 0, -0.022))
	Pub.add_mesh(card, Pub.box(Vector3(0.66, 0.80, 0.004)), Pub.material(Color(0.03, 0.038, 0.04), 0.9), Vector3(0, 0, -0.004))
	var lines: Array = [["Take a dart", "Trigger at other hand"], ["Throw", "Let the trigger go"], ["Undo a dart", "A  or  D-pad down"],
		["Menu", "B  or  D-pad up"], ["Back to the line", "Press a stick"]]
	if rig.flat:
		lines = [["Throw", "Click where to aim"], ["Undo a dart", "U"], ["Menu", "Esc"]]
	for i in lines.size():
		var y := 0.345 - i * 0.15
		var a := _wall_text(card, 78, Vector3(-0.29, y, 0.004))
		a.text = lines[i][0]
		a.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		a.modulate = MenuUi.DIM
		var b := _wall_text(card, 92, Vector3(-0.29, y - 0.061, 0.004))
		b.text = lines[i][1]
		b.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT


func _wall_text(parent: Node3D, px: int, pos: Vector3) -> Label3D:
	var l := Label3D.new()
	l.font = MenuUi.BOLD
	l.font_size = px
	l.pixel_size = 0.0007
	l.outline_size = 0
	l.modulate = MenuUi.INK
	l.position = pos
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	parent.add_child(l)
	return l


func _load_sounds() -> void:
	for id: String in ["thunk0", "thunk1", "thunk2", "thunk3", "wood", "floor", "throw", "grab", "click",
			"hover", "good", "double", "treble", "treble20", "bull25", "bull", "lowscore", "crowd_cheer", "crowd_ooh",
			"crowd_aww", "bust", "score100", "score140", "score180", "matchwon", "applause"]:
		var p := AudioStreamPlayer3D.new()
		var file := "res://assets/sounds/%s.wav" % id
		p.stream = load(file if ResourceLoader.exists(file) else file.replace(".wav", ".ogg"))
		p.unit_size = 5.0
		p.max_polyphony = 3
		add_child(p)
		players_audio[id] = p


func play(id: String, at: Vector3, pitch := 1.0) -> void:
	var p: AudioStreamPlayer3D = players_audio[id]
	p.global_position = at
	p.pitch_scale = pitch
	p.play()


func ui_position() -> Vector3:
	return menu_panel.global_position


func bull() -> Vector3:
	return pub.board.global_position


func _process(delta: float) -> void:
	if menu_panel.visible:
		rig.bare = [ui_hand == 1, ui_hand == 0]
	else:
		rig.bare[hand] = held != null
		rig.bare[1 - hand] = waiting() > 0 and picking()
	rig.dart_up = Settings.dart_up
	rig.dart_out = Settings.dart_out
	rig.tick(delta)
	lost.visible = rig.hands_lost()
	if menu_panel.visible:
		_point_at_menu()
		menu.show_status(rig.picture_status())
		preview.visible = not rig.flat and rig.hands[1 - ui_hand].tracked
		if preview.visible:
			preview.global_transform = rig.hold(1 - ui_hand)
	if not rig.flat and not menu_panel.visible:
		for i in 2:
			if rig.hands[i].tracked:
				pub.radio.touch(i, rig.hold(i), delta)
	_tick_bunch(delta)
	if held != null:
		held.global_transform = rig.hold(hand)
		held.visible = rig.flat or rig.hands[hand].tracked
	_tick_aim(delta)
	sparks.follow(flying)
	pub.crowd.watch(flying != null or (held != null and armed))
	if _banner_time > 0.0:
		_banner_time -= delta
		banner.modulate.a = clampf(_banner_time * 3.0, 0.0, 1.0)
		var k := 1.0 + 0.25 * clampf(_banner_time - (banner.get_meta("time") as float) + 0.18, 0.0, 0.18) / 0.18
		banner.scale = Vector3.ONE * k
	# The step that comes next waits while the menu is open.
	if next_step.is_valid() and not menu_panel.visible:
		timer -= delta
		if timer <= 0.0:
			var step := next_step
			next_step = Callable()
			step.call()


## True when darts are taken from the other hand. Without that hand they come by themselves.
func picking() -> bool:
	return Settings.pick_up and not rig.flat and rig.hands[1 - hand].lost_for < 1.0


## How many darts are still in the other hand.
func waiting() -> int:
	var n := 0
	if state == THROW:
		n = rules.darts_left()
	elif state == WARM_UP:
		n = WARM_UP_DARTS - warm.size()
	return maxi(n - int(held != null) - int(flying != null), 0)


func _tick_bunch(delta: float) -> void:
	var count := waiting() if picking() and not menu_panel.visible else 0
	var at := rig.hold(1 - hand)
	var was_near := near_bunch
	near_bunch = count > 0 and held == null and rig.hands[hand].tracked \
			and rig.hold(hand).origin.distance_to(at.origin) < REACH
	if near_bunch and not was_near:
		rig.pulse(hand, 0.2, 0.012)
	for i in bunch.size():
		var d := bunch[i]
		d.visible = i < count and rig.hands[1 - hand].tracked
		if d.visible:
			# A loose fan. The next dart to go stands out while the throwing hand is near.
			var side := i - (count - 1) * 0.5
			var place := Transform3D(Basis(Vector3.UP, -side * 0.10) * Basis(Vector3.BACK, i * 0.7),
					Vector3(side * 0.013, 0.006 * (i % 2), 0.0))
			if near_bunch and i == count - 1:
				place = place.translated_local(Vector3(0, 0.012, -0.025))
			d.global_transform = at * place
	# A squeeze that began just before the hands met counts too.
	if near_bunch and rig.hands[hand].down:
		_take()
	idle = idle + delta if count > 0 and held == null and state == THROW and not Settings.knows_pick_up else 0.0
	if idle > 3.0:
		idle = -20.0
		say(HELP_PICK, 12.0)
	if held == null and flying == null and not picking() and not next_step.is_valid():
		ready_dart()


func _take() -> void:
	held = _new_dart()
	held.global_transform = rig.hold(hand)
	near_bunch = false
	armed = true
	if state == THROW:
		Settings.knows_pick_up = true
		if banner.text == HELP_PICK:
			_banner_time = minf(_banner_time, 0.3)
	if state == THROW and Settings.aiming == 3 and not Settings.knows_aim:
		Settings.knows_aim = true
		say(HELP_AIM, 15.0)
	rig.pulse(hand, 0.5, 0.025)
	play("grab", rig.hold(hand).origin)


func _tick_aim(delta: float) -> void:
	if held == null or rig.flat or not held.visible:
		aimer.reset()
		return
	aimer.quiet = Settings.aiming != 3 or state != THROW
	aimer.gripped = armed
	var room := pub.board.global_transform
	var raw := room.affine_inverse() * held.global_transform # Still as the controller holds it.
	aimer.track(raw.origin, -raw.basis.z.normalized(), delta)
	held.global_basis = room.basis * aimer.steady(raw, delta)


func after(seconds: float, step: Callable) -> void:
	timer = seconds
	next_step = step


func say(text: String, seconds := 1.6, color := MenuUi.INK) -> void:
	banner.text = text
	banner.modulate = color
	banner.font_size = 150 if text.length() < 14 and not "\n" in text else 96
	banner.position.y = 0.53 + 0.055 * text.count("\n")
	banner.set_meta("time", seconds)
	_banner_time = seconds


# --- Menu -------------------------------------------------------------------------------------

func open_menu(headline := "Frame Darts", again := false) -> void:
	if menu_panel.visible:
		return
	updater.check_again()
	menu.open(headline, playing and not rules.over(), again)
	menu_panel.view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	menu_panel.visible = true
	cursor.visible = false
	armed = false
	if held != null:
		held.queue_free()
		held = null
	var eye := rig.head()
	menu_panel.global_position = Vector3(eye.x * 0.6, maxf(eye.y - 0.06, 0.6), eye.z - 1.35)
	menu_panel.rotation = Vector3.ZERO


func close_menu() -> void:
	if not menu_panel.visible:
		return
	menu_panel.visible = false
	preview.visible = false
	menu_panel.view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	cursor.visible = false
	for i in 2:
		rig.show_laser(i, 0.0)
	Settings.save()
	if state == THROW or state == WARM_UP:
		ready_dart()


func toggle_menu() -> void:
	if menu_panel.visible:
		if playing and not rules.over():
			close_menu()
		return
	if state == WARM_UP:
		_finish_warm_up(false)
	open_menu()


func _point_at_menu() -> void:
	if not rig.flat and not rig.hands[ui_hand].tracked and rig.hands[1 - ui_hand].tracked:
		ui_hand = 1 - ui_hand
	var r := rig.ray(ui_hand)
	var t := menu_panel.cast(r[0], r[1])
	menu_panel.pointer(r[0], r[1])
	cursor.visible = t > 0.0
	if t > 0.0:
		cursor.global_position = r[0] + r[1] * t
	rig.show_laser(ui_hand, t if t > 0.0 else 1.2)
	rig.show_laser(1 - ui_hand, 0.0)


func _on_recentred() -> void:
	set_board_height()
	if menu_panel.visible:
		var eye := rig.head()
		menu_panel.global_position = Vector3(eye.x * 0.6, maxf(eye.y - 0.06, 0.6), eye.z - 1.35)


## Regulation height when standing. Seated players get the bull at eye level.
func set_board_height() -> void:
	var eye := rig.head().y
	var y := BoardMath.BULL_HEIGHT
	if Settings.board_height == 2 or (Settings.board_height == 0 and eye < 1.35):
		y = clampf(eye, 0.75, 2.0)
	if is_equal_approx(y, pub.board.position.y):
		return
	if flying == null:
		pub.board.position.y = y
		for d in stuck:
			if d.state == Dart.STUCK:
				d.stick(d.hit, d.stuck_direction(), bull())


func _on_update() -> void:
	if updater.state == Updater.READY:
		_restart()
	else:
		updater.update()


## Restarts by itself unless that would cut a game short. Then the button waits for the player.
func _on_update_changed() -> void:
	menu.show_update(updater)
	if updater.state == Updater.READY and menu_panel.visible and not (playing and not rules.over()):
		_restart()


func _restart() -> void:
	Settings.save()
	updater.restart()


# --- Match ------------------------------------------------------------------------------------

func start_match() -> void:
	rules.setup(Settings.mode, ["You"], Settings.double_out)
	playing = true
	next_step = Callable()
	clear_darts()
	set_board_height()
	state = WAIT
	close_menu()
	begin_visit()


func begin_visit() -> void:
	clear_darts()
	state = THROW
	ready_dart()
	_refresh_score()


func ready_dart() -> void:
	if held != null or menu_panel.visible or picking() or not (state == THROW or state == WARM_UP):
		return
	held = _new_dart()
	held.global_transform = rig.hold(hand)


func _new_dart() -> Dart:
	var d := Dart.new()
	d.build(FLIGHTS)
	add_child(d)
	d.landed.connect(_on_landed)
	return d


func clear_darts() -> void:
	for d in stuck:
		d.queue_free()
	stuck.clear()
	if flying != null:
		flying.queue_free()
		flying = null


func _on_pinched(h: int) -> void:
	if menu_panel.visible:
		if h != ui_hand:
			ui_hand = h
			_point_at_menu()
		menu_panel.click(true)
		return
	if not rig.flat and pub.radio.grab(h, rig.hold(h)):
		return
	if picking():
		if h == hand:
			armed = held != null # Taking a dart from the other hand happens in _tick_bunch.
			if armed:
				rig.pulse(h, 0.25, 0.015)
				aimer.lock_now()
		elif state == WARM_UP and warm.is_empty() and held == null and flying == null:
			# Before the first throw, squeezing the hand with the darts makes it the throwing hand.
			hand = h
			ui_hand = h
			Settings.last_hand = h
		return
	if held == null:
		return
	# Whichever hand squeezes gets the dart, so left-handers need no setting.
	hand = h
	ui_hand = h
	armed = true
	aimer.lock_now()
	rig.pulse(h, 0.25, 0.015)
	play("grab", rig.hold(h).origin)


func _on_released(h: int) -> void:
	if menu_panel.visible:
		if h == ui_hand:
			menu_panel.click(false)
		return
	if pub.radio.let_go(h):
		Settings.save()
		return
	if not armed or h != hand or held == null or flying != null:
		return
	armed = false
	if rig.flat:
		_throw_with_mouse()
		return
	var e := ThrowModel.estimate(rig.hands[h].samples)
	if e.is_empty():
		aimer.unlock() # Not a throw. The dart stays in the hand, free to aim again.
		return
	var v := ThrowModel.launch(e.velocity, e.position, bull(), Settings.gain[h], Settings.yaw[h],
			Settings.pitch[h], 1 if Settings.aiming == 3 and aimer.locked else mini(Settings.aiming, 2), Settings.flight)
	if Settings.aiming == 3 and state != WARM_UP and aimer.locked:
		v = _to_marker(e.position, v)
	pending_raw = {"raw": e.velocity, "from": e.position}
	rig.pulse(h, 0.6, 0.03)
	launch_held(e.position, v, e.age)


## Sends the dart to the marker, on a flight of the chosen speed.
func _to_marker(from: Vector3, v: Vector3) -> Vector3:
	var tip := from + v.normalized() * ThrowModel.TIP
	var thrown := aimer.target
	if v.z < -0.5:
		var at := ThrowModel.position_at(tip, v, (bull().z - tip.z) / v.z) - bull()
		thrown = Vector2(at.x, at.y)
	# Everyone throws a bit high, low or to one side. What counts is how this throw differs from that.
	var off := thrown - aimer.target
	var n: int = Settings.habit_throws[hand]
	Settings.habit[hand] = (Settings.habit[hand] as Vector2).lerp(off.limit_length(0.40), maxf(1.0 / (n + 1), 0.12))
	Settings.habit_throws[hand] = n + 1
	off -= Settings.habit[hand]
	var land := Aimer.landing(aimer.target, off, Settings.habit_spread[hand])
	if n > 0:
		Settings.habit_spread[hand] = lerpf(Settings.habit_spread[hand], minf(off.length(), 0.3), 0.10)
	var to := bull() + Vector3(land.x, land.y, 0)
	var time := from.distance_to(to) / (ThrowModel.FLIGHT_SPEED[Settings.flight] * 0.92)
	for i in 4: # The tip leads the balance point, by an amount that depends on the launch.
		v = ThrowModel.solve(from + v.normalized() * ThrowModel.TIP, to, time)
	return v


func _throw_with_mouse() -> void:
	var r := rig.ray(1)
	if r[1].z > -0.05:
		return
	var at := r[0] + r[1] * ((bull().z - r[0].z) / r[1].z) + Vector3(randfn(0, 0.008), randfn(0, 0.008), 0)
	var from := rig.hold(1).origin
	launch_held(from, ThrowModel.solve(from, at, [0.34, 0.42, 0.48][Settings.flight]), 0.0)


func launch_held(from: Vector3, v: Vector3, age: float) -> void:
	flying = held
	held = null
	Settings.last_hand = hand
	play("throw", from, randf_range(0.9, 1.1))
	flying.throw_from(from, v, age, bull())
	if banner.text == HELP_AIM:
		_banner_time = minf(_banner_time, 0.3)


func _on_landed(d: Dart) -> void:
	if d != flying:
		return
	flying = null
	stuck.append(d)
	match d.surface:
		"board":
			play("thunk%d" % (randi() % 4), d.global_position, randf_range(0.94, 1.07))
		"surround":
			play("thunk0", d.global_position, 0.7)
		"wall":
			play("wood", d.global_position)
		_:
			play("floor", d.global_position)
	if state == WARM_UP:
		_warm_up_landed()
		return
	if d.state == Dart.STUCK and state == THROW:
		rig.pulse(hand, 0.15, 0.02)
	var bed := d.bed if d.surface == "board" else Vector2i.ZERO
	var where: Variant = {"hit": d.hit, "dir": d.stuck_direction()} if d.state == Dart.STUCK else null
	var result := rules.add_dart(bed, where)
	if result.is_empty():
		return
	_announce(result)
	_celebrate(d, result)
	_refresh_score()
	if not rules.s.visit_done:
		after(0.18, ready_dart)
		return
	state = WAIT
	if held != null: # Taken early, but the visit is over.
		held.queue_free()
		held = null
	match result.event:
		"match":
			after(3.2, _match_over)
		"leg":
			after(2.8, _next_visit)
		_:
			after(1.4, _next_visit)


## Sparks for the dart, a sound for its bed, and an answer from the room.
func _celebrate(d: Dart, result: Dictionary) -> void:
	var bed: Vector2i = result.bed
	var color := Color(1.0, 0.85, 0.55)
	var sound := ""
	if bed.x == 25:
		color = Color(1.0, 0.35, 0.75)
		sound = "bull" if bed.y == 2 else "bull25"
	elif bed.y == 3:
		color = Color(0.45, 0.85, 1.0)
		sound = "treble20" if bed.x == 20 else "treble"
	elif bed.y == 2:
		color = Color(0.55, 1.0, 0.55)
		sound = "double"
	if d.state == Dart.STUCK:
		sparks.burst(bull() + Vector3(d.hit.x, d.hit.y, 0.02), color, 1.0 if sound != "" else 0.45)
	# Good darts in a row sound higher and higher.
	if sound != "" and result.event != "bust":
		var streak := 0
		for v: Dictionary in rules.s.visit.slice(0, -1):
			streak += int(v.bed.y >= 2)
		play(sound, bull(), pow(2.0, streak * 2.0 / 12.0))
	elif (rules.mode == "Cricket" or rules.mode == "Around the Clock") and rules.s.visit[-1].used > 0:
		play("good", bull())

	var room := pub.crowd
	var total := rules.visit_total()
	var counts: bool = rules.s.visit_done and rules.mode in ["501", "301", "High Score", "Practice"]
	var hall := Vector3(0, 1.5, 4.0)
	if result.event == "match":
		_after_dart("matchwon", bull())
		play("applause", hall)
		play("crowd_cheer", hall)
		room.react(Crowd.WILD, 1.0, "What a game!")
		sparks.show_off(10)
	elif result.event == "bust":
		_after_dart("bust", bull())
		play("crowd_aww", hall)
		room.react(Crowd.SAD, 0.7, "Bust!")
	elif result.event == "leg":
		_after_dart("score140", bull())
		play("crowd_cheer", hall)
		room.react(Crowd.WILD, 0.9)
		sparks.show_off(4)
	elif counts and total == 180:
		_after_dart("score180", bull())
		play("applause", hall)
		play("crowd_cheer", hall)
		room.react(Crowd.WILD, 1.0, "ONE HUNDRED AND EIGHTY!")
		sparks.show_off(10)
	elif counts and total >= 140:
		_after_dart("score140", bull())
		play("crowd_cheer", hall)
		room.react(Crowd.WILD, 1.0, "%d!" % total)
		sparks.show_off(5)
	elif counts and total >= 100:
		_after_dart("score100", bull())
		play("crowd_cheer", hall)
		room.react(Crowd.WILD, 0.8, "%d!" % total)
		sparks.show_off(3)
	elif counts and total >= 60:
		room.react(Crowd.HAPPY, 0.7, "%d, not bad!" % total)
	elif counts and total <= 12:
		_after_dart("lowscore", bull())
		room.react(Crowd.SAD, 0.6, "Only %d?" % total if total > 0 else "Nothing at all!")
	elif bed == Vector2i(25, 2):
		play("crowd_cheer", hall)
		room.react(Crowd.HAPPY, 0.9, "Bullseye!")
	elif bed == Vector2i(20, 3):
		room.react(Crowd.HAPPY, 0.7, "Treble twenty!")
	elif bed.y == 0:
		room.react(Crowd.SAD, 0.5)
	elif bed.y == 3 or bed.x == 25:
		room.react(Crowd.HAPPY, 0.45)
	elif _just_missed(d.hit):
		play("crowd_ooh", hall)
		room.react(Crowd.NEAR, 0.4)
	elif bed.y == 2:
		room.react(Crowd.HAPPY, 0.3)


## Within a few millimetres of a treble or the bull, but not in it.
func _just_missed(p: Vector2) -> bool:
	var r := p.length()
	return (r > BoardMath.R_OUTER_BULL and r < 0.024) or (r > 0.093 and r < BoardMath.R_TREBLE_IN) \
			or (r > BoardMath.R_TREBLE_OUT and r < 0.113)


## Fanfares wait until the sound of the dart itself has had its moment.
func _after_dart(sound: String, at: Vector3) -> void:
	get_tree().create_timer(0.4).timeout.connect(play.bind(sound, at))


func _announce(result: Dictionary) -> void:
	var total := rules.visit_total()
	match result.event:
		"match":
			say(_winner_line(), 3.2, MenuUi.ACCENT)
			return
		"leg":
			say("Leg won", 2.6, MenuUi.ACCENT)
			return
		"bust":
			say("Bust", 1.4, Color(1.0, 0.42, 0.34))
			return
	if rules.s.visit_done and rules.mode != "Around the Clock" and rules.mode != "Cricket":
		if total == 180:
			say("180!", 2.4, MenuUi.ACCENT)
		else:
			say(str(total), 1.4, MenuUi.ACCENT if total >= 100 else MenuUi.INK)
		return
	say(BoardMath.bed_name(result.bed), 0.9)


func _winner_line() -> String:
	var p: Dictionary = rules.s.players[0]
	return "%d points" % p.score if rules.mode == "High Score" else "%d darts" % p.darts


func _next_visit() -> void:
	rules.end_visit()
	begin_visit()


func _match_over() -> void:
	playing = false
	open_menu(_winner_line(), true)


func undo() -> void:
	if menu_panel.visible or flying != null or not playing or state == WARM_UP or not rules.can_undo():
		return
	next_step = Callable()
	rules.undo()
	clear_darts()
	for d: Dictionary in rules.s.visit:
		if d.pos != null:
			var dart := _new_dart()
			dart.stick(d.pos.hit, d.pos.dir, bull())
			stuck.append(dart)
	if held != null:
		held.queue_free()
		held = null
	state = THROW
	say("Undone", 0.9)
	play("click", bull())
	ready_dart()
	_refresh_score()


func _refresh_score() -> void:
	var message := ""
	if state == WARM_UP:
		score.update_board(null, "Warm-up: %d of %d" % [mini(warm.size() + 1, WARM_UP_DARTS), WARM_UP_DARTS])
	else:
		if playing and rules.over():
			message = _winner_line()
		score.update_board(rules if playing else null, message)
	score_panel.refresh()


# --- Warm-up: learns how this player throws ---------------------------------------------------

func start_warm_up() -> void:
	playing = false
	next_step = Callable()
	clear_darts()
	warm.clear()
	state = WARM_UP
	if menu_panel.visible:
		close_menu()
	set_board_height()
	say("Throw five at the bull.\n" + (HELP_PICK if Settings.pick_up and not rig.flat else HELP), 9999.0)
	ready_dart()
	_refresh_score()


func _warm_up_landed() -> void:
	if not pending_raw.is_empty():
		warm.append(pending_raw)
		pending_raw = {}
	elif rig.flat:
		warm.append({})
	if warm.size() < WARM_UP_DARTS:
		_refresh_score()
		after(0.25, ready_dart)
	else:
		after(0.9, _finish_warm_up.bind(true))


func _finish_warm_up(complete: bool) -> void:
	if complete and not rig.flat:
		var cal := ThrowModel.calibrate(warm, bull())
		Settings.gain[hand] = cal.gain
		Settings.yaw[hand] = cal.yaw
		Settings.pitch[hand] = cal.pitch
		Settings.habit[hand] = Vector2.ZERO
		Settings.habit_throws[hand] = 0
		Settings.habit_spread[hand] = 0.09
		print("Throw tuned for hand %d: %s" % [hand, cal])
	Settings.warmed_up = true
	Settings.save()
	state = MENU
	next_step = Callable()
	clear_darts()
	say("Throw tuned" if complete else "", 1.6)
	_refresh_score()
	if complete:
		play("good", bull())
		open_menu("You're ready")
