shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
// A flat screen in the room. Its picture has no smaller copies to fall back on, so it's read in
// eight places per pixel. That keeps text smooth at a distance instead of jagged.

uniform sampler2D picture : source_color, filter_linear, repeat_disable;

void fragment() {
	vec2 dx = dFdx(UV) / 16.0;
	vec2 dy = dFdy(UV) / 16.0;
	vec4 c = texture(picture, UV + dx - dy * 3.0);
	c += texture(picture, UV - dx + dy * 3.0);
	c += texture(picture, UV + dx * 5.0 + dy);
	c += texture(picture, UV - dx * 3.0 - dy * 5.0);
	c += texture(picture, UV - dx * 5.0 + dy * 5.0);
	c += texture(picture, UV - dx * 7.0 - dy);
	c += texture(picture, UV + dx * 3.0 + dy * 7.0);
	c += texture(picture, UV + dx * 7.0 - dy * 7.0);
	c /= 8.0;
	ALBEDO = c.rgb;
	ALPHA = c.a;
}
