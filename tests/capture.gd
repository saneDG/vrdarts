extends SceneTree
## Saves a few pictures of the game. Needs a display:
## godot --xr-mode off --path . --fixed-fps 30 -s tests/capture.gd -- FOLDER

var main: Node3D
var folder := "."


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		folder = a
	_run.call_deferred()


func shot(id: String) -> void:
	main.menu_panel.refresh()
	main.score_panel.refresh()
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(id + ".png"))


func view(pos: Vector3, at: Vector3, fov: float) -> void:
	main.rig.camera.position = pos
	main.rig.camera.look_at(at)
	main.rig.camera.fov = fov


func _run() -> void:
	root.get_node("Settings").persist = false
	root.get_node("Settings").volume = 0.0
	root.get_node("Settings").apply_volume()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	await shot("menu")
	main.start_match()
	for bed: Vector2i in [Vector2i(20, 3), Vector2i(20, 1)]:
		var d: Dart = main._new_dart()
		var p := BoardMath.target_point(bed) + Vector2(0.004, 0.0)
		d.stick(p, Vector3(0.05, -0.12, -1).normalized(), main.bull())
		main.stuck.append(d)
		main.rules.add_dart(bed)
	main._refresh_score()
	main.rules.s.players[0].score = 121
	view(Vector3(0, 1.68, 2.26), Vector3(0, 1.55, 0), 78)
	await shot("throwing")
	main.held.visible = false
	view(Vector3(0.22, 1.80, 0.42), main.bull(), 60)
	await shot("close")
	view(Vector3(0, 1.75, 1.2), Vector3(0, 1.0, 7.0), 85)
	await shot("room")
	view(Vector3(0, 1.65, 3.6), Vector3(0, 1.9, 0), 95)
	await shot("hall")
	quit()
