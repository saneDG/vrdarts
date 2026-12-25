extends SceneTree
## Drives the real game without a headset: menus by ray, full matches, undo, and captures.
## godot --xr-mode off --path . -s tests/play_through.gd -- [folder for pictures]

var main: Node3D
var folder := ""
var failed := 0


func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	if not ok:
		failed += 1


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		folder = a
	_run.call_deferred()


func frames(n: int) -> void:
	for i in n:
		await process_frame


func until(ready: Callable, limit := 3000) -> bool:
	for i in limit:
		if ready.call():
			return true
		await process_frame
	return false


func shot(id: String) -> void:
	if folder == "":
		return
	# Drawing on a CPU is slow, so only the pictures themselves are drawn.
	main.menu_panel.refresh()
	main.score_panel.refresh()
	RenderingServer.render_loop_enabled = true
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	RenderingServer.render_loop_enabled = false
	root.get_texture().get_image().save_png(folder.path_join(id + ".png"))


## Throws the held dart at a bed, exactly as a controller throw would.
func throw_at(bed: Vector2i, off := Vector2.ZERO) -> void:
	await until(func() -> bool: return main.held != null)
	var p := BoardMath.target_point(bed) + off
	var from: Vector3 = main.rig.hold(1).origin
	var to: Vector3 = main.bull() + Vector3(p.x, p.y, 0)
	var v := ThrowModel.solve(from, to, 0.34)
	for i in 6: # the tip leads the balance point
		v = ThrowModel.solve(from + v.normalized() * Dart.TIP, to, 0.34)
	main.launch_held(from, v, 0.0)
	await until(func() -> bool: return main.flying == null)


## Presses a menu button the way a laser does, through the 3D panel.
func press(text: String) -> bool:
	for b: Button in main.menu.find_children("*", "Button", true, false):
		if b.text == text and b.is_visible_in_tree():
			var c := b.get_global_rect().get_center() / Vector2(main.menu_panel.view.size)
			var size: Vector2 = main.menu_panel.size_m
			var at: Vector3 = main.menu_panel.global_transform * Vector3((c.x - 0.5) * size.x, (0.5 - c.y) * size.y, 0)
			var eye: Vector3 = main.rig.head()
			main.rig._mouse = main.rig.camera.unproject_position(at)
			await frames(3)
			main._on_pinched(1)
			await frames(2)
			main._on_released(1)
			await frames(3)
			return true
	return false


func _run() -> void:
	var settings := root.get_node("Settings")
	settings.persist = false
	settings.volume = 0.0
	settings.apply_volume()
	settings.aiming = 1
	seed(3)
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	if folder != "":
		RenderingServer.render_loop_enabled = false
	await frames(10)
	check(main.menu_panel.visible, "menu opens at the start")
	await shot("menu")

	check(await press("+") and settings.dart_up == 5 and await press("5°") and settings.dart_up == 0, "dart angle buttons")
	check(await press("High arc") and settings.flight == 2 and await press("Medium"), "flight buttons")
	check(await press("501") and await press("Start game"), "menu buttons found")
	check(not main.menu_panel.visible and main.rules.mode == "501" and main.rules.s.players.size() == 1, "501 starts")
	await until(func() -> bool: return main.held != null)
	await shot("ready")
	await throw_at(Vector2i(20, 3), Vector2(-0.006, 0.001))
	await throw_at(Vector2i(20, 3))
	check(main.rules.s.players[0].score == 381, "two treble 20s leave 381")
	main.undo()
	await frames(3)
	check(main.rules.s.players[0].score == 441 and main.stuck.size() == 1, "undo takes one dart back")
	await throw_at(Vector2i(20, 3))
	await throw_at(Vector2i(20, 3), Vector2(0.007, -0.001))
	await frames(6)
	await shot("180")
	check(main.rules.s.players[0].score == 321, "180 scored")
	var minion: Dictionary = main.pub.crowd.people[1]
	check(await until(func() -> bool: return minion.player.current_animation == "Death_C_Skeletons"), "the skeleton falls apart")
	# His bones fly 1.35 m backwards. The wall is at z = -0.1.
	check(minion.node.position.z > 1.3, "well clear of the wall")
	check(await until(func() -> bool: return minion.player.current_animation == "Idle" and minion.node.position.distance_to(minion.home) < 0.02), "and goes back to his place")
	check(await until(func() -> bool: return main.rules.s.round == 2 and main.held != null and main.stuck.is_empty()), "darts clear for the next visit")

	# A quick finish, and the menu returns with the result.
	main.rules.s.players[0].score = 100
	main.rules.s.visit_start = 100
	main._refresh_score()
	await shot("checkout")
	await throw_at(Vector2i(20, 3))
	await throw_at(Vector2i(20, 2))
	check(main.rules.over(), "100 checked out")
	check(await until(func() -> bool: return main.menu_panel.visible), "menu returns after the match")
	await shot("won")

	# Cricket, a bounce-out, and pausing in the menu.
	check(await press("Cricket") and await press("Play again"), "cricket starts")
	await throw_at(Vector2i(20, 3))
	await throw_at(Vector2i(19, 2))
	main.toggle_menu()
	await frames(3)
	check(main.menu_panel.visible and main.held == null, "menu pauses the game")
	check(await press("Resume"), "resume")
	await throw_at(Vector2i(20, 1), Vector2(0.0, 0.33))
	check(main.rules.s.players[0].marks[20] == 3 and main.rules.s.visit[-1].value == 0, "a miss scores nothing")
	await until(func() -> bool: return main.rules.s.round == 2 and main.held != null)
	await throw_at(Vector2i(18, 3))
	await shot("cricket")
	main.toggle_menu()

	for mode: String in ["301", "Around the Clock", "High Score", "Practice"]:
		await frames(2)
		await press(mode)
		check(await press("Start new game"), mode + " starts")
		for i in 3:
			await throw_at(Vector2i(i + 1, 1))
		check(await until(func() -> bool: return main.held != null and main.rules.s.round == 2), mode + " goes round")
		main.toggle_menu()

	# The warm-up flow, with simulated raw hand speeds.
	settings.warmed_up = false
	await frames(2)
	main.start_warm_up()
	await frames(3)
	await shot("warmup")
	for i in 5:
		await until(func() -> bool: return main.held != null)
		await throw_at(Vector2i(25, 2))
	check(await until(func() -> bool: return main.menu_panel.visible), "warm-up ends in the menu")

	if folder != "":
		main.menu_panel.visible = false
		var cam: Camera3D = main.rig.camera
		cam.fov = 80
		cam.position = Vector3(2.4, 1.9, 0.6)
		cam.look_at(Vector3(-0.6, 1.0, 4.4))
		await shot("room")
		cam.position = Vector3(0.25, 1.78, 0.42)
		cam.look_at(main.bull())
		cam.fov = 55
		main.start_match()
		await throw_at(Vector2i(20, 3))
		await throw_at(Vector2i(25, 2))
		await shot("close")
	print("%d failed" % failed)
	quit(1 if failed else 0)
