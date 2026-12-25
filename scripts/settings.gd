extends Node
## Player settings and throw calibration, saved to user://settings.cfg.

const PATH := "user://settings.cfg"

## 0 = off, 1 = light, 2 = strong, 3 = fun: darts go to the marker you aim (aimer.gd).
var aiming := 3
## 0 = automatic (eye level when seated), 1 = regulation 1.73 m, 2 = always eye level.
var board_height := 0
## Flight: 0 = flat, 1 = medium, 2 = high arc.
var flight := 1
## How the dart sits in the hand, in degrees: up, and towards the outside of the hand.
var dart_up := 0
var dart_out := 0
## Take each dart from the other hand. When off, the next dart appears in the throwing hand.
var pick_up := true
## Set once the player has taken a dart, so the hint stays away.
var knows_pick_up := false
var knows_aim := false
## 0 = normal, 1 = sharp, 2 = sharpest.
var picture := 1
## XrRig.SAFE, FAST or FOVEATED.
var drawing := 0
var volume := 0.8
## The radio.
var music_on := true
var music_track := 0
var music_volume := 0.6
## Fire, guests and the night: how loud the hall itself is.
var hall_volume := 0.4
var warmed_up := false
var last_hand := 1
## Throw calibration per hand (0 = left, 1 = right).
var gain: Array = [1.5, 1.5]
var yaw: Array = [0.0, 0.0]
var pitch: Array = [0.05, 0.05]
## How this player usually misses the ring in fun aiming, per hand, and from how many throws.
var habit: Array = [Vector2.ZERO, Vector2.ZERO]
var habit_throws: Array = [0, 0]
var habit_spread: Array = [0.09, 0.09]
## Last match setup.
var mode := "501"
var double_out := true

## Tests switch this off so they never touch the player's file.
var persist := true

const KEYS := ["aiming", "board_height", "flight", "dart_up", "dart_out", "pick_up", "knows_pick_up", "knows_aim", "picture", "drawing", "volume", "music_on", "music_track", "music_volume", "hall_volume", "warmed_up", "last_hand", "habit", "habit_throws", "habit_spread", "gain", "yaw",
	"pitch", "mode", "double_out"]


func _ready() -> void:
	AudioServer.add_bus(1)
	AudioServer.set_bus_name(1, "Music")
	AudioServer.add_bus(2)
	AudioServer.set_bus_name(2, "Hall")
	process_mode = Node.PROCESS_MODE_ALWAYS
	var file := ConfigFile.new()
	if file.load(PATH) == OK:
		for key: String in KEYS:
			var value: Variant = file.get_value("settings", key, get(key))
			if typeof(value) == typeof(get(key)):
				set(key, value)
	if gain.size() != 2 or yaw.size() != 2 or pitch.size() != 2:
		reset_calibration()
	apply_volume()


func save() -> void:
	if not persist:
		return
	var file := ConfigFile.new()
	for key: String in KEYS:
		file.set_value("settings", key, get(key))
	file.save(PATH)


func reset_calibration() -> void:
	gain = [1.5, 1.5]
	yaw = [0.0, 0.0]
	pitch = [0.05, 0.05]
	habit = [Vector2.ZERO, Vector2.ZERO]
	habit_throws = [0, 0]
	habit_spread = [0.09, 0.09]


func apply_volume() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))
	# Loudness is felt in steps, not in numbers, so the square makes the knob feel even.
	AudioServer.set_bus_volume_db(1, linear_to_db(maxf(music_volume * music_volume, 0.00001)))
	AudioServer.set_bus_volume_db(2, linear_to_db(maxf(hall_volume * hall_volume, 0.00001)))
