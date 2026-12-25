class_name Crowd
extends Node3D
## The regulars. They stand around, watch the darts, comment on them, and never quite sit still.

enum {CALM, HAPPY, WILD, SAD, NEAR}

## name, position, turn in degrees, size, resting move, parts of the model to show (the rest of its
## gear is left out), and how high its voice is. 0 means bones that rattle.
const PEOPLE := [
	["Knight", Vector3(-1.42, 0, 0.42), 24, 0.44, "Idle", ["Badge_Shield"], 0.95],
	["Skeleton_Minion", Vector3(-0.86, 0, 0.26), 10, 0.40, "Idle", [], 0.0],
	["Barbarian", Vector3(1.36, 0, 0.42), -24, 0.44, "Idle", ["Mug"], 0.72],
	["Rogue_Hooded", Vector3(0.84, 0, 0.26), -10, 0.42, "Unarmed_Idle", [], 1.28],
	["Mage", Vector3(-2.35, 0, 1.15), 55, 0.50, "Idle", ["2H_Staff"], 0.84],
	["Skeleton_Mage", Vector3(2.35, 0, 1.15), -55, 0.50, "Idle", [], 0.0],
	["Skeleton_Warrior", Vector3(2.35, 0, 4.2), 90, 0.55, "Sit_Chair_Idle", [], 0.0],
]
const GEAR := ["Sword", "Shield", "Axe", "Mug", "Staff", "Wand", "Spellbook", "Knife", "Crossbow", "Throwable", "Cape"]
const LINES := {
	HAPPY: ["Nice!", "Good dart!", "Oh yes!", "Lovely!", "What an arm!", "Again!"],
	WILD: ["Unbelievable!", "Legend!", "Did you see that?!", "Woohoo!", "Drinks for all!"],
	SAD: ["Ouch.", "Oh dear.", "Bad luck.", "Next time!", "Mind the wall!"],
	NEAR: ["Ooooh!", "So close!", "Just missed!", "By a hair!"],
}

## Where the skeleton falls apart: a hop away from the wall, in full view beside the mat.
const STAGE := Vector3(-0.95, 0, 1.45)

var people: Array[Dictionary] = []

var _watching := false
var _until_fidget := 6.0
var _bubble: Label3D
var _bubble_time := 0.0
var _voices := {}


func _ready() -> void:
	for p: Array in PEOPLE:
		var node: Node3D = (load("res://assets/kaykit/people/%s.glb" % p[0]) as PackedScene).instantiate()
		node.position = p[1]
		node.rotation.y = deg_to_rad(p[2])
		node.scale = Vector3.ONE * (p[3] as float)
		add_child(node)
		var shadow := Node3D.new()
		shadow.position = Vector3(p[1].x, 0.005, p[1].z)
		add_child(shadow)
		Pub.soft_shadow(shadow, Vector3.ZERO, 0.75 * p[3])
		for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for word: String in GEAR:
				if word in mesh.name and word != "Cape":
					mesh.visible = String(mesh.name) in p[5]
			for i in mesh.mesh.get_surface_count():
				var m := mesh.mesh.surface_get_material(i) as BaseMaterial3D
				if m != null: # Matt surfaces don't sparkle when the head moves.
					m.roughness = 1.0
					m.metallic = 0.0
					m.metallic_specular = 0.15
		var player: AnimationPlayer = node.find_child("AnimationPlayer", true, false)
		for id in player.get_animation_list():
			player.get_animation(id).loop_mode = Animation.LOOP_LINEAR if "Idle" in id else Animation.LOOP_NONE
		var voice := AudioStreamPlayer3D.new()
		voice.position = p[1] + Vector3(0, 2.2 * p[3], 0)
		voice.unit_size = 2.6
		voice.max_db = 0.0
		add_child(voice)
		people.append({"name": p[0], "node": node, "player": player, "rest": p[4], "busy": 0.0, "queue": [], "waiting": false, "shadow": shadow,
			"home": p[1],
			"voice": voice, "pitch": p[6], "seated": "Sit" in p[4], "yaw": deg_to_rad(p[2]),
			# Halfway to the board, so that a glance doesn't turn a back on the player.
			"glance": lerp_angle(deg_to_rad(p[2]), atan2(-p[1].x, -p[1].z), 0.55)})
		player.play(p[4])
		player.seek(randf() * player.current_animation_length, true)
		player.speed_scale = randf_range(0.9, 1.1)
	for id: String in ["voice_cheer", "voice_ooh", "voice_aww", "bones0", "bones1"]:
		_voices[id] = load("res://assets/sounds/%s.wav" % id)
	_bubble = Label3D.new()
	_bubble.font = preload("res://assets/fonts/barlow-condensed-latin-700-normal.woff2")
	_bubble.font_size = 96
	_bubble.pixel_size = 0.0014
	_bubble.outline_size = 26
	_bubble.outline_modulate = Color(0.10, 0.04, 0.12)
	_bubble.modulate = Color(1.0, 0.95, 0.82)
	_bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_bubble.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_bubble.visible = false
	add_child(_bubble)


func _process(delta: float) -> void:
	for p in people:
		if not p.seated:
			var node: Node3D = p.node
			node.rotation.y = lerp_angle(node.rotation.y, p.glance if _watching else p.yaw, 1.0 - exp(-delta * 5.0))
		if p.busy <= 0.0:
			continue
		p.busy -= delta
		if p.busy <= 0.0:
			if (p.queue as Array).is_empty():
				(p.player as AnimationPlayer).play(p.rest, 0.3)
			else:
				_next(p)
	if _bubble.visible:
		_bubble_time -= delta
		_bubble.position.y += delta * 0.05
		_bubble.modulate.a = clampf(_bubble_time * 4.0, 0.0, 1.0)
		_bubble.outline_modulate.a = _bubble.modulate.a
		_bubble.scale = Vector3.ONE * (1.0 + 0.3 * clampf((_bubble_time - 1.65) / 0.15, 0.0, 1.0))
		_bubble.visible = _bubble_time > 0.0
	_until_fidget -= delta
	if _until_fidget <= 0.0:
		_until_fidget = randf_range(7.0, 18.0)
		_fidget()


## Everyone looks at the board while a dart is on its way.
func watch(on: bool) -> void:
	_watching = on


## Now and then somebody does something for no reason at all.
func _fidget() -> void:
	var p: Dictionary = people.pick_random()
	if p.busy > 0.0 or p.seated or _watching or p.waiting or not (p.queue as Array).is_empty():
		return
	var moves: Array = ["Interact", "Cheer", "Jump_Full_Short"] if p.pitch > 0.0 else ["Taunt", "Interact", "Hit_A"]
	_act(p, moves.pick_random())


func _act(p: Dictionary, move: String) -> void:
	var player: AnimationPlayer = p.player
	if not player.has_animation(move):
		return
	player.stop(true)
	player.play(move, 0.15)
	p.busy = player.get_animation(move).length / player.speed_scale


## Plays what comes next in the queue: a move, or a place to hop to.
func _next(p: Dictionary) -> void:
	var step: Variant = (p.queue as Array).pop_front()
	if step is String:
		_act(p, step)
		if step == "Death_C_Skeletons":
			_speak(p, "", -7.0)
		return
	_act(p, "Jump_Full_Short")
	var hop := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	var time: float = p.busy * 0.7
	hop.tween_property(p.node, "position", step, time).set_delay(p.busy * 0.15)
	hop.tween_property(p.shadow, "position", Vector3(step.x, 0.005, step.z), time).set_delay(p.busy * 0.15)


## A sound in the voice of whoever makes it. Skeletons have none, so they rattle.
func _speak(p: Dictionary, sound: String, db := -4.0) -> void:
	var voice: AudioStreamPlayer3D = p.voice
	voice.stream = _voices[sound] if p.pitch > 0.0 else _voices["bones%d" % (randi() % 2)]
	voice.pitch_scale = (p.pitch if p.pitch > 0.0 else 1.0) * randf_range(0.94, 1.07)
	voice.volume_db = db
	voice.play()


func _say(p: Dictionary, text: String) -> void:
	_bubble.text = text
	_bubble.position = (p.node as Node3D).position + Vector3(0, 2.75 * (p.node as Node3D).scale.y + 0.06, 0.05)
	_bubble_time = 1.8
	_bubble.modulate.a = 1.0
	_bubble.visible = true


## The room answers a throw, each a moment apart, which looks alive. `share` is how much of the room
## joins in. One of them says something: `line`, or something that suits the mood.
func react(mood: int, share := 0.6, line := "") -> void:
	var crowd := people.filter(func(p: Dictionary) -> bool: return not p.seated)
	crowd.shuffle()
	var some := maxi(1, roundi(crowd.size() * share))
	if mood != CALM and (line != "" or randf() < 0.6):
		_say(crowd[0], line if line != "" else (LINES[mood] as Array).pick_random())
	for i in some:
		var p: Dictionary = crowd[i]
		var wait := randf() * 0.3
		var sound: String = {HAPPY: "voice_cheer", WILD: "voice_cheer", SAD: "voice_aww", NEAR: "voice_ooh"}.get(mood, "")
		# Three voices at once are a crowd. More are a noise.
		if i < 3 and sound != "":
			get_tree().create_timer(wait).timeout.connect(_speak.bind(p, sound, -7.0 if i == 0 else -11.0))
		match mood:
			HAPPY:
				_later(wait, p, ["Cheer"])
			WILD:
				if p.name != "Skeleton_Minion":
					_later(wait, p, ["Jump_Full_Short" if i % 2 else "Cheer", "Cheer"])
			SAD, NEAR:
				_later(wait, p, ["Hit_A"])
	if mood == WILD:
		# Too much excitement. He hops forward, falls apart, puts himself together and hops back.
		for p in people:
			if p.name == "Skeleton_Minion":
				_later(0.2, p, [STAGE, "Death_C_Skeletons", "Death_C_Skeletons_Resurrect", p.home])


func _later(wait: float, p: Dictionary, moves: Array) -> void:
	if p.waiting or not (p.queue as Array).is_empty() or p.node.position.distance_to(p.home) > 0.05:
		return # Still in the middle of something longer.
	p.waiting = true
	get_tree().create_timer(wait).timeout.connect(func() -> void:
		p.waiting = false
		p.queue = moves
		_next(p))
