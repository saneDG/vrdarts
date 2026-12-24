class_name Panel3D
extends MeshInstance3D
## Shows a Control on a flat panel in the room and lets a ray click it.

var view := SubViewport.new()
var size_m: Vector2
var _last := Vector2(-1, -1)


func setup(content: Control, pixels: Vector2i, metres: Vector2) -> void:
	size_m = metres
	view.size = pixels
	view.transparent_bg = true
	view.disable_3d = true
	view.gui_embed_subwindows = true
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(view)
	content.set_anchors_preset(Control.PRESET_FULL_RECT)
	view.add_child(content)
	var quad := QuadMesh.new()
	quad.size = metres
	mesh = quad
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = view.get_texture()
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func refresh() -> void:
	view.render_target_update_mode = SubViewport.UPDATE_ONCE


## Distance along the ray to the panel, or -1 when it misses.
func cast(origin: Vector3, dir: Vector3) -> float:
	var inv := global_transform.affine_inverse()
	var o := inv * origin
	var d := inv.basis * dir
	if absf(d.z) < 1e-5:
		return -1.0
	var t := -o.z / d.z
	var p := o + d * t
	if t <= 0.0 or o.z < 0.0 or absf(p.x) > size_m.x / 2 or absf(p.y) > size_m.y / 2:
		return -1.0
	return t


func pointer(origin: Vector3, dir: Vector3) -> void:
	var t := cast(origin, dir)
	var at := Vector2(-10, -10)
	if t > 0.0:
		var p := global_transform.affine_inverse() * (origin + dir * t)
		at = Vector2(p.x / size_m.x + 0.5, 0.5 - p.y / size_m.y) * Vector2(view.size)
	if at == _last:
		return
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	event.relative = at - _last
	_last = at
	view.push_input(event, true)


func click(down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.position = _last
	event.global_position = _last
	view.push_input(event, true)
