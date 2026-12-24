extends SceneTree
## Writes openxr_action_map.tres. Run: godot --headless --xr-mode off --path . -s tools/make_action_map.gd

const FLOAT := OpenXRAction.OPENXR_ACTION_FLOAT
const BOOL := OpenXRAction.OPENXR_ACTION_BOOL
const VEC2 := OpenXRAction.OPENXR_ACTION_VECTOR2
const POSE := OpenXRAction.OPENXR_ACTION_POSE
const HAPTIC := 4 # OPENXR_ACTION_HAPTIC has no script name

const ACTIONS := {"trigger": FLOAT, "grip": FLOAT, "undo": BOOL, "menu": BOOL, "stick": VEC2,
	"stick_click": BOOL, "aim_pose": POSE, "grip_pose": POSE, "haptic": HAPTIC}

# action -> [left paths, right paths]
const COMMON := {
	"aim_pose": [["input/aim/pose"], ["input/aim/pose"]],
	"grip_pose": [["input/grip/pose"], ["input/grip/pose"]],
	"haptic": [["output/haptic"], ["output/haptic"]],
}
const STICKS := {
	"trigger": [["input/trigger/value"], ["input/trigger/value"]],
	"grip": [["input/squeeze/value"], ["input/squeeze/value"]],
	"stick": [["input/thumbstick"], ["input/thumbstick"]],
	"stick_click": [["input/thumbstick/click"], ["input/thumbstick/click"]],
}
const PROFILES := {
	"/interaction_profiles/valve/frame_controller_valve": {
		"undo": [["input/dpad_down/click", "input/dpad_left/click"], ["input/a/click", "input/x/click"]],
		"menu": [["input/dpad_up/click", "input/dpad_right/click", "input/view/click"],
			["input/b/click", "input/y/click", "input/menu/click"]],
	},
	"/interaction_profiles/oculus/touch_controller": {
		"undo": [["input/x/click"], ["input/a/click"]],
		"menu": [["input/y/click", "input/menu/click"], ["input/b/click"]],
	},
	"/interaction_profiles/valve/index_controller": {
		"undo": [["input/a/click"], ["input/a/click"]],
		"menu": [["input/b/click"], ["input/b/click"]],
	},
	"/interaction_profiles/khr/simple_controller": {
		"trigger": [["input/select/click"], ["input/select/click"]],
		"menu": [["input/menu/click"], ["input/menu/click"]],
	},
}


func _initialize() -> void:
	var map := OpenXRActionMap.new()
	var action_set := OpenXRActionSet.new()
	action_set.resource_name = "darts"
	action_set.localized_name = "Frame Darts"
	var made := {}
	for id: String in ACTIONS:
		var action := OpenXRAction.new()
		action.resource_name = id
		action.localized_name = id.capitalize()
		action.action_type = ACTIONS[id]
		action.toplevel_paths = PackedStringArray(["/user/hand/left", "/user/hand/right"])
		action_set.add_action(action)
		made[id] = action
	map.add_action_set(action_set)
	for path: String in PROFILES:
		var profile := OpenXRInteractionProfile.new()
		profile.interaction_profile_path = path
		var paths := COMMON.duplicate()
		if not path.ends_with("simple_controller"):
			paths.merge(STICKS)
		paths.merge(PROFILES[path])
		var bindings := []
		for id: String in paths:
			for side in 2:
				for component: String in paths[id][side]:
					var binding := OpenXRIPBinding.new()
					binding.action = made[id]
					binding.binding_path = "/user/hand/%s/%s" % [["left", "right"][side], component]
					bindings.append(binding)
		profile.bindings = bindings
		map.add_interaction_profile(profile)
	var error := ResourceSaver.save(map, "res://openxr_action_map.tres")
	print("Saved action map: ", error_string(error))
	quit(error)
