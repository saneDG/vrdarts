extends SceneTree
## Plays with simulated controllers: Godot's own trackers get hand poses and trigger values, as a
## headset would send them. Run: godot --headless --xr-mode off --path . --fixed-fps 90 -s tests/test_hands.gd

## Frames a second. Must match --fixed-fps. Give another as an argument to try a slow headset.
var RATE := 90.0

var main: Node3D
var rig: XrRig
var settings: Node
var trackers: Array[XRControllerTracker] = []
var failed := 0


func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	if not ok:
		failed += 1


func _initialize() -> void:
	_run.call_deferred()


func frames(n: int) -> void:
	for i in n:
		await process_frame


func until(ready: Callable, limit := 2000) -> bool:
	for i in limit:
		if ready.call():
			return true
		await process_frame
	return false


## Moves the hand so a dart in it would be at `at`, in world space.
func pose(h: int, at: Vector3, pitch := 0.0) -> void:
	var world := Transform3D(Basis(Vector3.RIGHT, pitch), Vector3.ZERO)
	world.origin = at - world.basis * XrRig.HOLD_OFFSET
	var local := rig.global_transform.affine_inverse() * world
	for id: StringName in [&"aim", &"grip"]:
		trackers[h].set_pose(id, local, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)


## One full throw. The arm hinges at the elbow, and the trigger opens `late` seconds after the
## fastest moment, over about 40 ms like a finger does.
func throw_dart(h: int, late: float, power := 9.0, aim := 0.0) -> void:
	await until(func() -> bool: return main.held != null)
	var side := -1.0 if h == 0 else 1.0
	var elbow := Vector3(0.14 * side, 1.47 if main.bull().y > 1.5 else main.bull().y - 0.26, 2.12)
	var angle := 1.95 + aim
	var spot := func(a: float) -> Vector3:
		return elbow + Vector3(0, sin(a), -cos(a)) * 0.34 + Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)) * 0.0003
	pose(h, spot.call(angle))
	await frames(6)
	trackers[h].set_input(&"trigger", 1.0)
	for i in 20:
		pose(h, spot.call(angle))
		await process_frame
	var t := -0.14
	while t < 0.22:
		angle -= power * exp(-pow(t / 0.055, 2.0)) / RATE
		pose(h, spot.call(angle), angle - 1.4)
		trackers[h].set_input(&"trigger", clampf(1.0 - (t - late) / 0.04, 0.0, 1.0))
		await process_frame
		t += 1.0 / RATE
	trackers[h].set_input(&"trigger", 0.0)
	await until(func() -> bool: return main.flying == null)


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		RATE = float(a)
	seed(13)
	settings = root.get_node("Settings")
	settings.persist = false
	settings.reset_calibration()
	settings.aiming = 1
	settings.warmed_up = false
	settings.pick_up = false # The first part throws darts that come by themselves.
	settings.board_height = 0
	settings.last_hand = 1
	settings.volume = 0.0
	settings.apply_volume()
	settings.mode = "Practice"
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.rig.start_override = func(r: XrRig) -> void:
		r.flat = false
		# Standing off centre and turned away: the game has to put this right by itself.
		r.camera.transform = Transform3D(Basis(Vector3.UP, 0.9), Vector3(0.8, 1.66, -0.4))
		r.add_hands()
	for id: String in ["left_hand", "right_hand"]:
		var t := XRControllerTracker.new()
		t.name = id
		t.hand = XRPositionalTracker.TRACKER_HAND_LEFT if id == "left_hand" else XRPositionalTracker.TRACKER_HAND_RIGHT
		XRServer.add_tracker(t)
		trackers.append(t)
	root.add_child(main)
	rig = main.rig
	rig.focused = true
	await until(func() -> bool: return main.state == main.WARM_UP)
	check(rig.head().distance_to(Vector3(0, 1.66, XrRig.STAND_Z)) < 0.01, "player is put on the line")
	check((-rig.camera.global_basis.z).dot(Vector3.FORWARD) > 0.999, "player faces the board")

	# Squeezing and letting go without a throw keeps the dart.
	pose(1, Vector3(0.1, 1.5, 1.9))
	trackers[1].set_input(&"trigger", 1.0)
	await frames(20)
	trackers[1].set_input(&"trigger", 0.0)
	await frames(10)
	check(main.held != null and main.warm.is_empty(), "letting go without throwing keeps the dart")

	for i in 5:
		await throw_dart(1, randf_range(0.0, 0.06), randfn(9.0, 0.3))
	check(await until(func() -> bool: return main.menu_panel.visible), "five warm-up throws, then the menu")
	print("      tuned: gain %.2f, yaw %.1f, pitch %.1f degrees" % [settings.gain[1], rad_to_deg(settings.yaw[1]), rad_to_deg(settings.pitch[1])])

	if RATE < 60.0: # A headset that can't keep up: every throw must still leave the hand.
		for aiming in 4:
			settings.aiming = aiming
			main.open_menu()
			await frames(3)
			main.start_match()
			var before: int = main.rules.s.players[0].darts
			for i in 12:
				await throw_dart(1, randf_range(0.0, 0.06), randfn(9.0, 0.4))
			var left: int = main.rules.s.players[0].darts - before
			check(left == 12, "%d of 12 throws leave the hand at %d frames a second, aiming %d" % [left, RATE, aiming])
		print("%d failed" % failed)
		quit(1 if failed else 0)
		return

	# Start a game with the laser and trigger.
	for b: Button in main.menu.find_children("*", "Button", true, false):
		if b.text.begins_with("Start"):
			var c: Vector2 = b.get_global_rect().get_center() / Vector2(main.menu_panel.view.size)
			var size: Vector2 = main.menu_panel.size_m
			var at: Vector3 = main.menu_panel.global_transform * Vector3((c.x - 0.5) * size.x, (0.5 - c.y) * size.y, 0)
			var from := Vector3(0.2, 1.2, 2.0)
			var world := Transform3D(Basis.looking_at(at - from), from)
			trackers[1].set_pose(&"aim", rig.global_transform.affine_inverse() * world, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	await frames(4)
	trackers[1].set_input(&"trigger", 1.0)
	await frames(4)
	trackers[1].set_input(&"trigger", 0.0)
	await frames(4)
	check(main.playing and not main.menu_panel.visible, "start pressed with the laser")

	# Changing the flight, or how the dart sits, must not need new tuning.
	for combo: Array in [[0, 0, 0], [1, 0, 0], [1, 1, 0], [1, 2, 0], [2, 1, 40]]:
		var assist: int = combo[0]
		settings.aiming = assist
		settings.flight = combo[1]
		settings.dart_up = combo[2]
		settings.dart_out = combo[2] / 2
		var hits: Array[Vector2] = []
		var on_board := 0
		for i in 30:
			await throw_dart(1, randf_range(0.0, 0.06), randfn(9.0, 0.2), randfn(0, 0.006))
			var d: Dart = main.stuck[-1]
			if d.surface == "board":
				on_board += 1
			hits.append(d.hit)
		var mean := Vector2.ZERO
		for p in hits:
			mean += p / hits.size()
		var spread := 0.0
		for p in hits:
			spread += p.distance_squared_to(mean) / hits.size()
		print("      assist %d, flight %d, dart turned %d: %d of 30 on the board, centre %.0f mm off, spread %.0f mm" % [assist, combo[1], combo[2], on_board, mean.length() * 1000, sqrt(spread) * 1000])
		check(on_board >= 28 and mean.length() < 0.02, "throws land where they were tuned to, assist %d" % assist)

	# The other hand takes over just by squeezing.
	var thrown: int = main.rules.s.players[0].darts
	await throw_dart(0, 0.03)
	check(main.hand == 0 and main.rules.s.players[0].darts == thrown + 1, "left hand can throw without a setting")

	# Buttons, stick and a lost controller.
	await until(func() -> bool: return main.held != null)
	thrown = main.rules.s.players[0].darts
	trackers[0].set_input(&"undo", true)
	await frames(3)
	trackers[0].set_input(&"undo", false)
	check(main.rules.s.players[0].darts == thrown - 1, "undo button")
	trackers[1].set_input(&"menu", true)
	await frames(3)
	trackers[1].set_input(&"menu", false)
	check(main.menu_panel.visible, "menu button")
	main.close_menu()
	trackers[0].invalidate_pose(&"aim")
	await frames(5)
	check(main.held != null and not main.held.visible, "dart hides while its controller is lost")
	pose(0, Vector3(-0.1, 1.5, 1.9))
	await frames(5)
	check(main.held.visible, "and comes back")
	trackers[0].set_input(&"stick", Vector2(1, 0))
	await frames(30)
	trackers[0].set_input(&"stick", Vector2.ZERO)
	check(rig.head().x > 0.1, "stick steps sideways")
	rig.camera.position.y = 1.15
	trackers[0].set_input(&"stick_click", true)
	await frames(3)
	check(absf(rig.head().x) < 0.01 and absf(main.bull().y - 1.15) < 0.01, "recentring seated puts the bull at eye level")
	rig.camera.position.y = 1.66
	rig.recentre()
	await _fun()
	await _pick_up()
	await _radio()
	print("%d failed" % failed)
	quit(1 if failed else 0)


## Fun aiming: point at a bed, swing wildly, and the dart still goes there.
func _fun() -> void:
	settings.pick_up = false
	settings.aiming = 3
	settings.dart_up = 0
	settings.dart_out = 0
	main.open_menu()
	await frames(3)
	main.start_match()
	var good := 0
	var beds: Array[Vector2i] = [Vector2i(20, 3), Vector2i(19, 3), Vector2i(25, 2), Vector2i(6, 2), Vector2i(11, 3)]
	var far := 0.0
	var tipped := 0.0
	var turned := 0.0
	var careful := 0
	for n in 60:
		var sloppy := 0.14 if n >= 30 else 0.02 # The first thirty throws are careful ones.
		if n == 30:
			careful = good
		await until(func() -> bool: return main.held != null)
		var bed := beds[n % 5]
		var goal: Vector3 = main.bull() + Vector3(BoardMath.target_point(bed).x, BoardMath.target_point(bed).y, 0)
		var at := Vector3(0.15, 1.45, 1.95)
		trackers[1].set_input(&"trigger", 1.0)
		for i in 50: # Point at the bed with a trembling hand.
			var p := at + Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)) * 0.0006
			var turn := Basis.looking_at(goal - p) * Basis.from_euler(Vector3(randfn(0, 0.004), randfn(0, 0.004), 0))
			aim_pose(1, p, turn)
			await process_frame
		if n == 0:
			check(main.aimer.locked and main.aimer.target.distance_to(BoardMath.target_point(bed)) < 0.01, "marker locks where the dart points")
		# Pull back while the dart tips up, stop for a moment, and throw in a rough direction.
		var from := at
		var tip := 0.0
		for i in 18:
			tip += randf_range(0.02, 0.05)
			from += Vector3(0, 0.003, 0.009)
			aim_pose(1, from, Basis(Vector3.RIGHT, tip))
			await process_frame
		for i in 8:
			aim_pose(1, from, Basis(Vector3.RIGHT, tip))
			await process_frame
		var dart: Vector3 = -main.held.global_basis.z
		var off := rad_to_deg(dart.angle_to(goal - main.held.global_position))
		tipped = maxf(tipped, rad_to_deg(tip))
		turned = maxf(turned, off)
		var way := Vector3(randfn(0, sloppy), randfn(0.1, sloppy), -1).normalized()
		var t := -0.12
		var top := randf_range(2.0, 4.5) if n >= 30 else randfn(3.2, 0.2)
		while t < 0.12:
			from += way * top * exp(-pow(t / 0.05, 2.0)) / RATE
			aim_pose(1, from, Basis(Vector3.RIGHT, tip - (t + 0.12) * 4.0))
			trackers[1].set_input(&"trigger", clampf(1.0 - (t - 0.02) / 0.04, 0.0, 1.0))
			await process_frame
			t += 1.0 / RATE
		trackers[1].set_input(&"trigger", 0.0)
		await until(func() -> bool: return main.held == null and main.flying == null, 300)
		var d: Dart = main.stuck[-1]
		far = maxf(far, d.hit.distance_to(BoardMath.target_point(bed)))
		good += int(d.bed == bed)
	print("      usual miss %s, spread %.0f mm" % [settings.habit[1], settings.habit_spread[1] * 1000])
	print("      fun: careful throws hit %d of 30, sloppy ones %d, worst %.0f mm off" % [careful, good - careful, far * 1000])
	print("      controller tipped up to %.0f degrees, dart stayed within %.1f degrees of the target" % [tipped, turned])
	check(turned < 3.0, "the dart keeps facing the target while the hand swings")
	check(careful >= 12 and good - careful < careful - 3, "careful throws pay off")


func aim_pose(h: int, at: Vector3, turn: Basis) -> void:
	var world := Transform3D(turn, at - turn * XrRig.HOLD_OFFSET)
	var local := rig.global_transform.affine_inverse() * world
	for id: StringName in [&"aim", &"grip"]:
		trackers[h].set_pose(id, local, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)


func shown() -> int:
	var n := 0
	for d: Dart in main.bunch:
		n += int(d.visible)
	return n


## Darts wait in the other hand and are taken with the throwing hand.
func _pick_up() -> void:
	settings.pick_up = true
	settings.aiming = 1
	for h in 2:
		trackers[h].set_input(&"trigger", 0.0)
	var other := Vector3(-0.15, 1.3, 1.95)
	pose(0, other)
	pose(1, Vector3(0.25, 1.4, 1.95))
	main.hand = 1
	main.open_menu()
	await frames(3)
	main.start_match()
	await frames(10)
	check(main.held == null and shown() == 3, "three darts wait in the other hand")
	check(main.bunch[0].global_position.distance_to(other) < 0.05, "and stay with it")
	pose(0, other + Vector3(0, 0.2, 0))
	await frames(3)
	check(main.bunch[1].global_position.distance_to(other + Vector3(0, 0.2, 0)) < 0.05, "and follow it")
	pose(0, other)
	trackers[1].set_input(&"trigger", 1.0)
	await frames(4)
	check(main.held == null, "squeezing far away takes nothing")
	trackers[1].set_input(&"trigger", 0.0)
	await frames(4)
	trackers[0].set_input(&"trigger", 1.0)
	await frames(4)
	trackers[0].set_input(&"trigger", 0.0)
	await frames(4)
	check(main.hand == 1 and shown() == 3, "squeezing the hand with the darts does nothing")
	for n in 3:
		await until(func() -> bool: return main.flying == null)
		var before: int = main.rules.s.players[0].darts
		pose(1, other + Vector3(0.06, 0.02, 0))
		await frames(4)
		trackers[1].set_input(&"trigger", 1.0)
		await frames(4)
		check(main.held != null and shown() == 2 - n, "dart %d is taken" % (n + 1))
		await throw_dart(1, 0.03)
		check(main.held == null and main.rules.s.players[0].darts == before + 1 and main.stuck[-1].surface == "board", "and thrown")
	check(shown() == 0, "the other hand is empty after three")
	check(await until(func() -> bool: return shown() == 3), "and full again for the next visit")
	# A click takes a dart too. It then waits in the hand.
	pose(1, other + Vector3(0.06, 0.02, 0))
	trackers[1].set_input(&"trigger", 1.0)
	await frames(3)
	trackers[1].set_input(&"trigger", 0.0)
	await frames(5)
	check(main.held != null and shown() == 2, "a quick click takes a dart as well")
	main.undo()
	await frames(5)
	check(main.held == null and shown() == 1 and main.stuck.size() == 2, "undo puts the dart back")
	trackers[0].invalidate_pose(&"aim")
	check(await until(func() -> bool: return main.held != null, 300), "without the other hand, darts come by themselves")


## Presses the radio's keys and turns its knob, as a hand would.
func _radio() -> void:
	settings.pick_up = false
	main.open_menu()
	await frames(3)
	main.start_match()
	var radio: Node3D = main.pub.radio
	settings.music_on = true
	settings.music_track = 0
	radio.refresh()
	var at := func(p: Vector3) -> Vector3: return radio.global_transform * p
	var thrown: int = main.rules.s.players[0].darts
	var next := Vector3(0.075, 0.21, 0.002)
	pose(0, at.call(next + Vector3(0, 0.12, 0)))
	await frames(5)
	for i in 12: # Down onto the key, and up again.
		pose(0, at.call(next + Vector3(0, 0.12 - 0.011 * i, 0)))
		await process_frame
	await frames(10)
	check(settings.music_track == 1, "touching a key changes the track once")
	pose(0, at.call(next + Vector3(0, 0.12, 0)))
	await frames(5)
	await until(func() -> bool: return radio.music.playing, 200)
	check(radio.music.playing and "night_town" in radio.music.stream.resource_path, "and the new track plays")
	pose(0, at.call(Vector3(-0.075, 0.26, 0.002)))
	await frames(3)
	trackers[0].set_input(&"trigger", 1.0)
	await frames(3)
	trackers[0].set_input(&"trigger", 0.0)
	await frames(3)
	check(settings.music_track == 0, "the trigger next to a key works too")
	pose(0, at.call(Vector3(0.0, 0.26, 0.002)))
	await frames(3)
	trackers[0].set_input(&"trigger", 1.0)
	await frames(3)
	trackers[0].set_input(&"trigger", 0.0)
	await frames(3)
	check(not settings.music_on and not radio.music.playing, "the middle key turns it off")
	# The knob: hold it and roll the hand clockwise, as seen by the player.
	settings.music_volume = 0.4
	var knob: Vector3 = at.call(Vector3(0.105, 0.062, 0.09))
	var front: Basis = radio.global_basis
	aim_pose(0, knob, front)
	await frames(3)
	trackers[0].set_input(&"trigger", 1.0)
	await frames(3)
	for i in 20:
		aim_pose(0, knob, front * Basis(Vector3.BACK, -0.02 * i))
		await process_frame
	check(settings.music_volume > 0.55 and settings.music_volume < 0.75, "turning the knob clockwise is louder (%.2f)" % settings.music_volume)
	trackers[0].set_input(&"trigger", 0.0)
	await frames(3)
	aim_pose(0, knob, front)
	await frames(3)
	check(settings.music_volume > 0.55, "and stays there when let go")
	check(main.rules.s.players[0].darts == thrown and main.held != null, "none of it threw a dart")
	pose(0, Vector3(-0.15, 1.3, 1.95))
	await frames(3)
