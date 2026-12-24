extends SceneTree
## Checks the game against a real OpenXR runtime with tracked controllers, such as Monado's simulated
## devices. The other tests use stand-in controllers and can't notice a wrong name in the action map.
## Run through tools/test_openxr.sh.

var failed := 0


func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	if not ok:
		failed += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var settings := root.get_node("Settings")
	settings.persist = false
	settings.warmed_up = false
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	var rig: XrRig = main.rig
	if rig.flat:
		quit(3)
		return
	print("ok    OpenXR started")
	# Draw tiny pictures, so a computer without a graphics card keeps up.
	rig.xr.render_target_size_multiplier = 0.1
	var end := Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < end and not (main.waiting() > 0 and rig.hands[0].tracked and rig.hands[1].tracked):
		await process_frame
	# The clock must count in the right unit, or thrown darts get the wrong speed.
	var ticks := Time.get_ticks_usec()
	var clock := rig._api.get_predicted_display_time()
	for frame in 40:
		await process_frame
	var ratio := (rig._api.get_predicted_display_time() - clock) / 1000.0 / (Time.get_ticks_usec() - ticks)
	print("      clock ratio %.2f, %.0f frames a second" % [ratio, 40.0e6 / (Time.get_ticks_usec() - ticks)])
	check(ratio > 0.5 and ratio < 1.5, "pose times match real time") # Rough: test machines draw a few frames a second.
	for i in 2:
		var id: String = ["left", "right"][i]
		var tracker := XRServer.get_tracker([&"left_hand", &"right_hand"][i]) as XRControllerTracker
		check(rig.hands[i].tracked, id + " hand is tracked")
		# Simulated controllers hold still, and only movement is recorded, so look for the first pose.
		check(rig.hands[i].last != Vector3.INF, id + " hand's positions reach the throw")
		check(tracker != null and tracker.get_input(&"trigger") != null, id + " trigger is bound")
	check(main.bunch[0].visible, "the darts are in the other hand")
	check(main.bunch[0].global_position.distance_to(rig.hold(1 - main.hand).origin) < 0.05, "and follow it")
	main._take()
	for i in 3:
		await process_frame
	check(main.held.visible and main.held.global_position.distance_to(rig.hold(main.hand).origin) < 0.05, "a dart follows the throwing hand")
	main.toggle_menu()
	for i in 3:
		await process_frame
	check(main.menu_panel.visible and rig.hands[main.ui_hand].laser.visible, "the menu has a pointer")
	print("%d failed" % failed)
	quit(1 if failed else 0)
