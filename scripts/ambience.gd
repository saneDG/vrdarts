class_name Ambience
extends Node3D
## What the hall sounds like when nobody throws: fire, people talking at the far end, and small noises
## here and there.

## Sound, where it may come from, and how loud, in decibels.
const NOISES := [
	["clink0", [Vector3(-3.2, 0.8, 4.4), Vector3(3.3, 0.8, 4.7), Vector3(0.4, 0.8, 7.3)], -9.0],
	["clink1", [Vector3(-3.2, 0.8, 4.4), Vector3(1.2, 0.8, 7.3), Vector3(1.36, 0.6, 0.42)], -10.0],
	["creak", [Vector3(2.35, 0.3, 4.2), Vector3(-3.2, 0.2, 3.5), Vector3(-1.5, 0.0, 6.5)], -13.0],
	["coins", [Vector3(3.05, 0.4, 0.3), Vector3(-0.8, 0.8, 7.3)], -12.0],
	["owl", [Vector3(-6.0, 4.5, 2.0), Vector3(6.5, 4.5, -2.0), Vector3(3.0, 5.0, 11.0)], -7.0],
	["bones1", [Vector3(2.35, 0.8, 4.2)], -13.0],
]

var _wait := 5.0
var _noise := AudioStreamPlayer3D.new()
var _last := -1


func _ready() -> void:
	_loop("murmur", Vector3(0, 1.4, 7.4), -11.0, 7.0)
	_loop("fire", Vector3(-1.8, 2.6, 0.3), -13.0, 4.0)
	_loop("fire", Vector3(1.8, 2.6, 0.3), -13.0, 4.0)
	_noise.max_db = 0.0
	_noise.unit_size = 5.0
	add_child(_noise)


func _loop(id: String, at: Vector3, db: float, reach: float) -> void:
	var p := AudioStreamPlayer3D.new()
	var stream: AudioStreamOggVorbis = load("res://assets/sounds/%s.ogg" % id)
	stream.loop = true
	p.stream = stream
	p.position = at
	p.volume_db = db
	p.max_db = 0.0
	p.unit_size = reach
	add_child(p)
	p.play(randf() * stream.get_length()) # So two fires don't crackle together.


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or _noise.playing:
		return
	_wait = randf_range(4.0, 13.0)
	var i := randi() % NOISES.size()
	if i == _last: # Never the same noise twice in a row.
		i = (i + 1) % NOISES.size()
	_last = i
	_noise.stream = load("res://assets/sounds/%s.wav" % NOISES[i][0])
	_noise.position = (NOISES[i][1] as Array).pick_random()
	_noise.volume_db = NOISES[i][2] + randf_range(-3.0, 1.0)
	_noise.pitch_scale = randf_range(0.92, 1.08)
	_noise.play()
