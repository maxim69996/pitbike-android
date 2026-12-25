shader_type spatial;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float base = 0.09;
uniform float marks = 1.0;
uniform float wetness = 0.0;
uniform float rain = 0.0;
varying vec3 w;

void vertex() {
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float paint(vec2 p) {
	float center = step(abs(p.x), 0.07) * step(fract(p.y / 6.0), 0.5);
	float edge = step(abs(abs(p.x) - 3.6), 0.06);
	float zebra = step(abs(p.y + 10.0), 2.0) * step(abs(p.x), 3.5) * step(fract(p.x), 0.5);
	return mix(max(center, edge), zebra, step(abs(p.y + 10.0), 2.5));
}

void fragment() {
	float grain = texture(noise_tex, w.xz * 0.7).r;
	float blot = texture(noise_tex, w.xz * 0.02 + 0.37).r;
	float crack = 1.0 - smoothstep(0.0, 0.012, abs(texture(noise_tex, w.xz * 0.11).r - 0.5));
	float puddle = smoothstep(0.52, 0.62, blot) * wetness;
	float track = (1.0 - smoothstep(0.1, 0.35, abs(abs(abs(w.x) - 2.0) - 0.75))) * marks;
	float oil = smoothstep(0.7, 0.8, texture(noise_tex, w.xz * 0.06).r) * marks;
	vec3 col = vec3(base + grain * 0.07) * (1.0 - 0.5 * crack) * (1.0 - 0.2 * track) * (1.0 - 0.4 * oil);
	col = mix(col, vec3(0.6), paint(w.xz) * marks * (1.0 - 0.7 * crack));
	ALBEDO = col * mix(1.0, 0.55, wetness);
	ROUGHNESS = mix(mix(0.93, 0.4, wetness), 0.03, puddle);
	vec2 cell = floor(w.xz * 3.0);
	vec2 f = fract(w.xz * 3.0) - 0.5;
	float t = fract(TIME * 1.4 + fract(sin(dot(cell, vec2(12.99, 78.23))) * 43758.5));
	float ring = (1.0 - smoothstep(0.0, 0.05, abs(length(f) - t * 0.45))) * (1.0 - t);
	vec2 r = normalize(f + 0.001) * ring * puddle * rain * 0.35;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(r.x, 0.0, r.y, 0.0)).xyz);
}
