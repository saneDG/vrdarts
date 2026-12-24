class_name SplitPass
extends CompositorEffect
## Does nothing itself. Having any effect on the camera makes Godot draw the room and its colour
## correction in two passes instead of one.
##
## On the Steam Frame that matters a lot. Godot 4.7.2 describes its combined pass in a way that makes
## the graphics driver give up drawing in tiles, which is slow and leaves foveation without effect
## (godotengine/godot#124141). Once a Godot release includes the fix from #124811, this can go.


func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
