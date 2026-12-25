class_name Updater
extends Node
## Updates the game from its own GitHub releases.
##
## Every release carries update.json, which lists the files of each platform with their SHA-256.
## Only files that differ from the installed ones are downloaded. They are checked, then swapped in
## by renaming, with the old ones kept as *.old until the new version has started properly.

signal changed

enum {IDLE, CHECKING, CURRENT, AVAILABLE, DOWNLOADING, READY, FAILED}

const RELEASES := "https://github.com/saneDG/vrdarts/releases/"
const STAGING := ".update"
## launch.sh starts the game again when it ends with this code.
const RESTART_CODE := 42
## The only files an update may touch, whatever update.json says.
const FILES := {
	"windows": ["FrameDarts.exe", "FrameDarts.pck"],
	"steam-frame": ["frame-darts.arm64", "frame-darts.pck", "launch.sh", "vrpreferences.json"],
}
const PROGRAMS := ["frame-darts.arm64", "launch.sh"]

var state := IDLE
var version := ""
var progress := 0.0
var error := ""
## True when the last look for a new version got no answer.
var offline := false

# Tests point these somewhere else.
var platform := ""
var folder := ""
var source := ""

var _files: Array = []
var _executable := ""
var _http := HTTPRequest.new()
var _done_bytes := 0
var _checked := -100000
var _total_bytes := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_http)
	_http.use_threads = true
	_executable = OS.get_executable_path()
	if platform == "" and OS.has_feature("template"):
		if OS.has_feature("windows"):
			platform = "windows"
		elif OS.has_feature("linux") and OS.has_feature("arm64"):
			platform = "steam-frame"
		folder = _executable.get_base_dir()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--update-url="):
			source = a.trim_prefix("--update-url=")
		elif a == "--update-now": # Presses the button, for trying a whole update without hands.
			changed.connect(func() -> void:
				if state == AVAILABLE:
					update.call_deferred())
	if platform != "":
		# This version runs, so the one before it is no longer needed.
		get_tree().create_timer(5.0).timeout.connect(_clean)


func _process(_delta: float) -> void:
	if state == DOWNLOADING and _total_bytes > 0:
		var now := clampf(float(_done_bytes + _http.get_downloaded_bytes()) / _total_bytes, 0.0, 1.0)
		if int(now * 100) != int(progress * 100):
			progress = now
			changed.emit()


static func installed() -> String:
	return ProjectSettings.get_setting("application/config/version", "0")


## True when `a` is a later version than `b`. Compares numbers, so 1.10 is later than 1.9.
static func is_newer(a: String, b: String) -> bool:
	var x := a.trim_prefix("v").split(".")
	var y := b.trim_prefix("v").split(".")
	for i in maxi(x.size(), y.size()):
		var m := x[i].to_int() if i < x.size() else 0
		var n := y[i].to_int() if i < y.size() else 0
		if m != n:
			return m > n
	return false


## Looks for a newer version. Being offline is not an error worth showing.
func check() -> void:
	if platform == "" or not state in [IDLE, CURRENT, FAILED]:
		return
	_checked = Time.get_ticks_msec()
	_set_state(CHECKING)
	var base := source if source != "" else RELEASES + "latest/download/"
	_http.download_file = ""
	_http.timeout = 15.0
	var body := PackedByteArray()
	offline = true
	if _http.request(base + "update.json") == OK:
		var answer: Array = await _http.request_completed
		offline = answer[0] != HTTPRequest.RESULT_SUCCESS
		if not offline and answer[1] == 200:
			body = answer[3]
	var info: Variant = JSON.parse_string(body.get_string_from_utf8()) if not body.is_empty() else null
	if not _accept(info):
		_set_state(CURRENT)
		return
	_set_state(AVAILABLE)


## Looks again when the last time was a while ago. Called whenever the menu opens.
func check_again() -> void:
	if state == CURRENT and Time.get_ticks_msec() - _checked > 20000:
		check()


## Reads update.json. False when it holds nothing newer, or anything unexpected.
func _accept(info: Variant) -> bool:
	if not info is Dictionary or not info.get("version") is String:
		return false
	if not info.version.is_valid_filename() or not is_newer(info.version, installed()):
		return false
	var platforms: Variant = info.get("platforms")
	if not platforms is Dictionary or not platforms.get(platform) is Array:
		return false
	var files: Array = []
	for f: Variant in platforms[platform]:
		if not f is Dictionary or not f.get("name") in FILES[platform] or not f.get("asset") is String \
				or not f.get("sha256") is String or f.sha256.length() != 64 or not f.get("size") is float \
				or not f.asset.is_valid_filename():
			return false
		files.append(f)
	version = info.version
	_files = files
	return not files.is_empty()


## Downloads and installs. Ends in READY, or in FAILED with the installed version untouched.
func update() -> void:
	if state != AVAILABLE and not (state == FAILED and version != ""):
		return
	progress = 0.0
	_done_bytes = 0
	_total_bytes = 0
	_set_state(DOWNLOADING)
	var stage := folder.path_join(STAGING)
	_empty(stage)
	if DirAccess.make_dir_recursive_absolute(stage) != OK:
		_fail("The game folder can't be written to")
		return
	var wanted: Array = []
	for f: Dictionary in _files:
		if await _sha256(folder.path_join(f.name)) != f.sha256:
			wanted.append(f)
			_total_bytes += int(f.size)
	var base := source if source != "" else RELEASES + "download/v%s/" % version
	_http.timeout = 0.0
	for f: Dictionary in wanted:
		var path := stage.path_join(f.name)
		_http.download_file = path
		if _http.request(base + f.asset) != OK:
			_fail("Download failed")
			return
		var answer: Array = await _http.request_completed
		if answer[0] != HTTPRequest.RESULT_SUCCESS or answer[1] != 200:
			_fail("Download failed")
			return
		_done_bytes += int(f.size)
		if await _sha256(path) != f.sha256:
			_fail("Download was damaged")
			return
		if f.name in PROGRAMS and not OS.has_feature("windows"):
			FileAccess.set_unix_permissions(path, 0x1ED) # rwxr-xr-x
	if not _swap(wanted):
		_fail("The new files couldn't be installed")
		return
	_empty(stage)
	_set_state(READY)


## Puts every new file in place, or none of them.
func _swap(files: Array) -> bool:
	var moved: Array[String] = []
	for f: Dictionary in files:
		var path := folder.path_join(f.name)
		var old := path + ".old"
		if FileAccess.file_exists(old):
			DirAccess.remove_absolute(old)
		if FileAccess.file_exists(path) and DirAccess.rename_absolute(path, old) != OK:
			_put_back(moved)
			return false
		moved.append(path)
		if DirAccess.rename_absolute(folder.path_join(STAGING).path_join(f.name), path) != OK:
			_put_back(moved)
			return false
	return true


func _put_back(paths: Array[String]) -> void:
	for path in paths:
		if FileAccess.file_exists(path + ".old"):
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(path)
			DirAccess.rename_absolute(path + ".old", path)


## Ends this version and starts the new one.
func restart() -> void:
	if OS.get_environment("FRAME_DARTS_LAUNCHER") != "":
		get_tree().quit(RESTART_CODE)
		return
	OS.create_process(_executable, OS.get_cmdline_args())
	get_tree().quit()


func _clean() -> void:
	if state == READY or state == DOWNLOADING:
		return
	_empty(folder.path_join(STAGING))
	for id: String in FILES[platform]:
		var old := folder.path_join(id) + ".old"
		if FileAccess.file_exists(old):
			DirAccess.remove_absolute(old)


func _empty(path: String) -> void:
	for id in DirAccess.get_files_at(path) if DirAccess.dir_exists_absolute(path) else PackedStringArray():
		DirAccess.remove_absolute(path.path_join(id))
	if DirAccess.dir_exists_absolute(path):
		DirAccess.remove_absolute(path)


## Hashes away from the main thread, so the headset never misses a frame.
func _sha256(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var result := [""]
	var task := WorkerThreadPool.add_task(func() -> void: result[0] = FileAccess.get_sha256(path))
	while not WorkerThreadPool.is_task_completed(task):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	return result[0]


func _fail(why: String) -> void:
	_empty(folder.path_join(STAGING))
	error = why
	push_warning("Update to %s failed: %s" % [version, why])
	_set_state(FAILED)


func _set_state(next: int) -> void:
	state = next
	if next != CHECKING:
		print("Updater: ", ["idle", "checking", "up to date", "available", "downloading", "ready", "failed"][next], " ", version)
	changed.emit()
