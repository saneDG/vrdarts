class_name Crowd
extends Node3D
## The regulars. They stand around, look on and react to the darts.

enum {CALM, HAPPY, WILD, SAD}

## name, position, turn in degrees, size, resting move, parts of the model to show (the rest of its
## gear is left out)
const PEOPLE := [
	["Knight", Vector3(-1.42, 0, 0.42), 24, 0.44, "Idle", ["Badge_Shield"]],
	["Skeleton_Minion", Vector3(-0.86, 0, 0.26), 10, 0.40, "Idle", []],
	["Barbarian", Vector3(1.36, 0, 0.42), -24, 0.44, "Idle", ["Mug"]],
	["Rogue_Hooded", Vector3(0.84, 0, 0.26), -10, 0.42, "Unarmed_Idle", []],
	["Mage", Vector3(-2.35, 0, 1.15), 55, 0.50, "Idle", ["2H_Staff"]],
	["Skeleton_Mage", Vector3(2.35, 0, 1.15), -55, 0.50, "Idle", []],
	["Skeleton_Warrior", Vector3(2.35, 0, 4.2), 90, 0.55, "Sit_Chair_Idle", []],
]
const GEAR := ["Sword", "Shield", "Axe", "Mug", "Staff", "Wand", "Spellbook", "Knife", "Crossbow", "Throwable", "Cape"]

var people: Array[Dictionary] = []


func _ready() -> void:
	for p: Array in PEOPLE:
		var node: Node3D = (load("res://assets/kaykit/people/%s.glb" % p[0]) as PackedScene).instantiate()
		node.position = p[1]
		node.rotation.y = deg_to_rad(p[2])
		node.scale = Vector3.ONE * (p[3] as float)
		add_child(node)
		Pub.soft_shadow(self, Vector3(p[1].x, 0.005, p[1].z), 0.75 * p[3])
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
		people.append({"name": p[0], "node": node, "player": player, "rest": p[4], "busy": 0.0, "next": ""})
		player.play(p[4])
		player.seek(randf() * player.current_animation_length, true)
		player.speed_scale = randf_range(0.9, 1.1)


func _process(delta: float) -> void:
	for p in people:
		if p.busy <= 0.0:
			continue
		p.busy -= delta
		if p.busy <= 0.0:
			var next: String = p.next
			p.next = ""
			if next != "":
				_act(p, next)
			else:
				(p.player as AnimationPlayer).play(p.rest, 0.3)


func _act(p: Dictionary, move: String, then := "") -> void:
	var player: AnimationPlayer = p.player
	if not player.has_animation(move):
		return
	player.stop(true)
	player.play(move, 0.15)
	p.busy = player.get_animation(move).length / player.speed_scale
	p.next = then


## The whole room answers a throw. Each does it a moment apart, which looks alive.
func react(mood: int) -> void:
	for i in people.size():
		var p := people[i]
		var seated: bool = "Sit" in p.rest
		if seated and mood != WILD:
			continue
		match mood:
			HAPPY:
				if randf() < 0.65:
					_later(randf() * 0.25, p, "Cheer")
			WILD:
				if p.name == "Skeleton_Minion":
					# Too much excitement. He falls apart, then puts himself together again.
					_later(0.5, p, "Death_C_Skeletons", "Death_C_Skeletons_Resurrect")
				elif not seated:
					_later(randf() * 0.3, p, "Jump_Full_Short" if i % 2 else "Cheer", "Cheer")
			SAD:
				if randf() < 0.5:
					_later(randf() * 0.25, p, "Hit_A")


func _later(wait: float, p: Dictionary, move: String, then := "") -> void:
	if (p.next as String) != "": # Still in the middle of something longer.
		return
	get_tree().create_timer(wait).timeout.connect(_act.bind(p, move, then))
