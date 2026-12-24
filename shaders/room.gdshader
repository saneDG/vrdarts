shader_type spatial;
// Wood and brick laid out in metres on whichever side of a surface faces out most. It looks the same
// as a triplanar material on these flat shapes with a third of the texture reads, which pays for
// drawing at a higher resolution.

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float tile = 1.0;
uniform float rough = 0.7;

varying vec3 world;
varying vec3 facing;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = mat3(MODEL_MATRIX) * NORMAL;
}

void fragment() {
	vec3 a = abs(facing);
	vec2 uv;
	vec3 t; // the direction of u, and of v upwards in the picture
	vec3 b;
	if (a.y > a.x && a.y > a.z) {
		uv = world.xz;
		t = vec3(1.0, 0.0, 0.0);
		b = vec3(0.0, 0.0, -1.0);
	} else if (a.x > a.z) {
		uv = vec2(world.z, -world.y);
		t = vec3(0.0, 0.0, 1.0);
		b = vec3(0.0, 1.0, 0.0);
	} else {
		uv = vec2(world.x, -world.y);
		t = vec3(1.0, 0.0, 0.0);
		b = vec3(0.0, 1.0, 0.0);
	}
	uv /= tile;
	ALBEDO = texture(albedo_map, uv).rgb * tint;
	vec2 n = texture(normal_map, uv).rg * 2.0 - 1.0;
	vec3 up = normalize(facing);
	vec3 bumped = normalize(up * sqrt(max(0.0, 1.0 - dot(n, n))) + t * n.x + b * n.y);
	NORMAL = normalize((VIEW_MATRIX * vec4(bumped, 0.0)).xyz);
	ROUGHNESS = rough;
}
