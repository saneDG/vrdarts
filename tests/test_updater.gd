extends SceneTree
## Updates a pretend install from a local web server.
## Run: godot --headless --xr-mode off --path . -s tests/test_updater.gd

const PORT := 18437

var failed := 0
var server := TCPServer.new()
var served := {}
var asked: Array[String] = []
var clients: Array[StreamPeerTCP] = []
var dir := OS.get_user_data_dir().path_join("updater-test")


func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	if not ok:
		failed += 1


func _initialize() -> void:
	_run.call_deferred()


## A few lines of web server: one request per connection.
func _process(_delta: float) -> bool:
	while server.is_connection_available():
		clients.append(server.take_connection())
	for c in clients.duplicate():
		c.poll()
		if c.get_status() == StreamPeerTCP.STATUS_CONNECTED and c.get_available_bytes() > 0:
			var path: String = c.get_utf8_string(c.get_available_bytes()).get_slice(" ", 1).trim_prefix("/")
			asked.append(path)
			var body: PackedByteArray = served.get(path, PackedByteArray())
			c.put_data(("HTTP/1.1 %s\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % [
					"200 OK" if served.has(path) else "404 Not Found", body.size()]).to_utf8_buffer())
			c.put_data(body)
			clients.erase(c)
	return false


func write(id: String, text: String) -> void:
	var f := FileAccess.open(dir.path_join(id), FileAccess.WRITE)
	f.store_string(text)


func read(id: String) -> String:
	return FileAccess.get_file_as_string(dir.path_join(id)) if FileAccess.file_exists(dir.path_join(id)) else ""


func publish(version: String, files: Dictionary) -> void:
	served.clear()
	asked.clear()
	var list := []
	for id: String in files:
		var data: PackedByteArray = files[id].to_utf8_buffer()
		served["update-" + id] = data
		list.append({"name": id, "asset": "update-" + id, "size": data.size(), "sha256": (files[id] as String).sha256_text()})
	served["update.json"] = JSON.stringify({"version": version, "platforms": {"steam-frame": list}}).to_utf8_buffer()


func updater() -> Updater:
	var u := Updater.new()
	u.platform = "steam-frame"
	u.folder = dir
	u.source = "http://127.0.0.1:%d/" % PORT
	root.add_child(u)
	return u


func _run() -> void:
	server.listen(PORT, "127.0.0.1")
	DirAccess.make_dir_recursive_absolute(dir)
	for id in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(id))
	check(Updater.is_newer("1.10.0", "1.9.3") and Updater.is_newer("v2.0", "1.9.9"), "later versions are newer")
	check(not Updater.is_newer("1.0.0", "1.0") and not Updater.is_newer("0.9", "1.0"), "same and earlier versions are not")

	write("frame-darts.arm64", "engine")
	write("frame-darts.pck", "old game")
	publish("99.1.0", {"frame-darts.arm64": "engine", "frame-darts.pck": "new game"})
	var u := updater()
	await u.check()
	check(u.state == Updater.AVAILABLE and u.version == "99.1.0", "new version is found")
	await u.update()
	check(u.state == Updater.READY and read("frame-darts.pck") == "new game", "new version is installed")
	check(not "update-frame-darts.arm64" in asked, "unchanged files are not downloaded")
	check(read("frame-darts.pck.old") == "old game", "previous version is kept for now")
	u.free()
	u = updater()
	u._clean()
	check(read("frame-darts.pck.old") == "", "and removed once the new one runs")

	served["update-frame-darts.pck"] = "tampered".to_utf8_buffer()
	write("frame-darts.pck", "old game")
	await u.check()
	await u.update()
	check(u.state == Updater.FAILED and read("frame-darts.pck") == "old game", "damaged download changes nothing")
	served.erase("update-frame-darts.pck")
	await u.update()
	check(u.state == Updater.FAILED and read("frame-darts.pck") == "old game", "missing download changes nothing")
	publish("99.1.0", {"frame-darts.pck": "new game"})
	await u.update()
	check(u.state == Updater.READY and read("frame-darts.pck") == "new game", "trying again works")
	u.free()

	publish("99.1.0", {"../../evil.sh": "x"})
	u = updater()
	await u.check()
	check(u.state == Updater.CURRENT, "files outside the game are refused")
	publish("0.0.1", {"frame-darts.pck": "ancient"})
	await u.check()
	check(u.state == Updater.CURRENT, "older versions are ignored")
	served.clear()
	await u.check()
	check(u.state == Updater.CURRENT and not u.offline, "no release is not an error")
	u.source = "http://127.0.0.1:1/"
	await u.check()
	check(u.state == Updater.CURRENT and u.offline, "being offline is not an error, but is noticed")
	print("%d failed" % failed)
	quit(1 if failed else 0)
