class_name Ambience
extends Node3D
## What the hall sounds like when nobody throws: a fire, guests at the far end, and the night outside.
## All of it is quiet, and has its own loudness in the menu.


func _ready() -> void:
	_loop("fire", Vector3(-1.8, 2.4, 0.4), 0.0, 4.0)
	# Two pieces of different length, so that together they hardly ever repeat.
	_loop("guests_a", Vector3(-1.6, 1.3, 7.4), -1.0, 5.0)
	_loop("guests_b", Vector3(2.2, 1.3, 6.8), -4.0, 5.0)
	_loop("night", Vector3(0.0, 6.0, -3.0), -4.0, 7.0)


func _loop(id: String, at: Vector3, db: float, reach: float) -> void:
	var p := AudioStreamPlayer3D.new()
	var stream: AudioStreamOggVorbis = load("res://assets/sounds/%s.ogg" % id)
	stream.loop = true
	p.stream = stream
	p.position = at
	p.volume_db = db
	p.max_db = 0.0
	p.unit_size = reach
	p.bus = &"Hall"
	add_child(p)
	p.play(randf() * stream.get_length())
