shader_type spatial;
// The board face is worked out from the real measurements, so its beds and wires match the scoring
// code exactly. From the line a wire is thinner than one pixel of the headset, so every edge here is
// blended by how much of the pixel it covers, and each pixel is worked out in five places.

uniform sampler2D sisal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D numbers : filter_linear_mipmap_anisotropic, repeat_disable;
varying vec2 p;

const float BULL = 0.00635;
const float OUTER = 0.0159;
const float T_IN = 0.099;
const float T_OUT = 0.107;
const float D_IN = 0.162;
const float D_OUT = 0.170;
const float WIRE = 0.0009;

const float BOARD = 0.2255;
const float LIGHT_IN = 0.350; // the light around the board
const float LIGHT_OUT = 0.364;

const vec3 BLACK = vec3(0.020, 0.019, 0.018);
const vec3 CREAM = vec3(0.66, 0.53, 0.34);
const vec3 RED = vec3(0.47, 0.022, 0.024);
const vec3 GREEN = vec3(0.012, 0.18, 0.065);
const vec3 STEEL = vec3(0.42, 0.42, 0.43);

void vertex() {
	p = VERTEX.xy;
}

// 1 where r is beyond the edge, blended over the width of a pixel.
float beyond(float r, float edge, float px) {
	return smoothstep(edge - px, edge + px, r);
}

// How much of a pixel a wire at distance d covers.
float wire(float d, float px) {
	float k = max(px, WIRE);
	return (1.0 - smoothstep(0.0, k + WIRE, abs(d))) * min(1.0, 1.4 * WIRE / k);
}

vec4 face(vec2 q, float px) {
	float r = length(q);
	float a = atan(q.x, q.y) / TAU * 20.0 + 0.5;
	float even = step(1.0, mod(a + 20.0, 2.0)); // 0 for the 20, 18, 13... beds
	float spoke = (0.5 - abs(fract(a) - 0.5)) * TAU / 20.0 * r; // distance to the nearest spoke
	// Close to a spoke, some of the bed on its other side is in the pixel as well.
	even = mix(1.0 - even, even, smoothstep(-px, px, spoke));

	vec3 c = mix(BLACK, CREAM, even);
	vec3 scoring = mix(RED, GREEN, even);
	c = mix(c, scoring, beyond(r, T_IN, px) * (1.0 - beyond(r, T_OUT, px)));
	c = mix(c, scoring, beyond(r, D_IN, px) * (1.0 - beyond(r, D_OUT, px)));
	c = mix(GREEN, c, beyond(r, OUTER, px));
	c = mix(RED, c, beyond(r, BULL, px));
	c = mix(c, BLACK, beyond(r, D_OUT, px));

	float w = max(max(wire(r - BULL, px), wire(r - OUTER, px)), max(max(wire(r - T_IN, px), wire(r - T_OUT, px)), max(wire(r - D_IN, px), wire(r - D_OUT, px))));
	float along = beyond(r, OUTER, px) * (1.0 - beyond(r, D_OUT + 0.005, px));
	w = max(w, wire(spoke, px) * along);
	c = mix(c, STEEL, w);
	c = mix(c, vec3(0.72, 0.71, 0.68), texture(numbers, vec2(q.x, -q.y) / 0.46 + 0.5, -0.5).r);
	c = mix(c, vec3(0.16), wire(r - BOARD, px));
	c = mix(c, vec3(0.012, 0.013, 0.015), beyond(r, BOARD + WIRE, px));
	return vec4(c, w);
}

void fragment() {
	vec2 dx = dFdx(p);
	vec2 dy = dFdy(p);
	float px = max(max(length(dx), length(dy)) * 0.72, 0.00006);
	vec4 c = face(p, px);
	c += face(p + dx * 0.125 + dy * 0.375, px);
	c += face(p - dx * 0.375 + dy * 0.125, px);
	c += face(p + dx * 0.375 - dy * 0.125, px);
	c += face(p - dx * 0.125 - dy * 0.375, px);
	c /= 5.0;
	float fibre = texture(sisal, p * 9.0).r;
	ALBEDO = c.rgb * mix(0.66 + 0.68 * fibre, 1.0, c.a);
	float r = length(p);
	float light = beyond(r, LIGHT_IN, px);
	ALBEDO *= 1.0 - light;
	EMISSION = vec3(1.0, 0.80, 0.52) * light;
	ALPHA = 1.0 - beyond(r, LIGHT_OUT, px);
	// Shiny wires would flash on and off as the head moves.
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
}
