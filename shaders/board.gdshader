shader_type spatial;
// The board face is worked out per pixel from the real measurements, so its beds and wires stay
// sharp at any distance and match the scoring code exactly.

uniform sampler2D sisal : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec2 p;

const float BULL = 0.00635;
const float OUTER = 0.0159;
const float T_IN = 0.099;
const float T_OUT = 0.107;
const float D_IN = 0.162;
const float D_OUT = 0.170;
const float WIRE = 0.0008;

void vertex() {
	p = VERTEX.xy;
}

// 1 inside [a, b], antialiased by the pixel size.
float ring(float r, float a, float b, float px) {
	return smoothstep(a - px, a + px, r) * (1.0 - smoothstep(b - px, b + px, r));
}

void fragment() {
	float r = length(p);
	float px = max(length(vec2(dFdx(r), dFdy(r))), 0.00005) * 0.75;
	float a = atan(p.x, p.y) / TAU * 20.0 + 0.5;
	float even = step(1.0, mod(a + 20.0, 2.0)); // 0 for the 20, 18, 13... beds
	float fibre = texture(sisal, p * 9.0).r;

	vec3 black = vec3(0.018, 0.017, 0.016);
	vec3 cream = vec3(0.70, 0.56, 0.36);
	vec3 red = vec3(0.50, 0.022, 0.022);
	vec3 green = vec3(0.012, 0.19, 0.065);

	vec3 single = mix(black, cream, even);
	vec3 scoring = mix(red, green, even);
	vec3 c = single;
	c = mix(c, scoring, ring(r, T_IN, T_OUT, px));
	c = mix(c, scoring, ring(r, D_IN, D_OUT, px));
	c = mix(c, green, 1.0 - smoothstep(OUTER - px, OUTER + px, r));
	c = mix(c, red, 1.0 - smoothstep(BULL - px, BULL + px, r));
	c = mix(c, black, smoothstep(D_OUT - px, D_OUT + px, r));
	c *= 0.62 + 0.76 * fibre;

	// Wires: rings plus twenty spokes between the outer bull and the double.
	float w = 0.0;
	float cover = min(1.0, WIRE / px); // thin wires fade instead of shimmering
	float half_w = max(WIRE, px);
	float d = min(min(abs(r - BULL), abs(r - OUTER)), min(min(abs(r - T_IN), abs(r - T_OUT)), min(abs(r - D_IN), abs(r - D_OUT))));
	float spoke = (abs(fract(a) - 0.5) - 0.5) * -TAU / 20.0 * r;
	if (r > OUTER && r < D_OUT + 0.006) {
		d = min(d, spoke);
	}
	w = (1.0 - smoothstep(half_w * 0.6, half_w * 1.5, d)) * cover;
	ALBEDO = mix(c, vec3(0.55, 0.56, 0.58), w);
	METALLIC = w * 0.7;
	ROUGHNESS = mix(0.95, 0.35, w);
	SPECULAR = 0.25;
}
