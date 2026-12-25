shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform vec2 size = vec2(100.0);
uniform float radius = 24.0;
uniform float pressed = 0.0;

void fragment() {
	vec2 p = (UV - 0.5) * size;
	vec2 q = abs(p) - size * 0.5 + radius;
	float d = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - radius;
	vec3 glass = textureLod(screen, SCREEN_UV, 3.0).rgb * 0.45 + vec3(0.03, 0.05, 0.07);
	float rim = 1.0 - smoothstep(1.0, 3.0, abs(d + 2.5));
	COLOR = vec4(mix(glass, vec3(0.35, 0.75, 1.0), max(rim * 0.8, pressed * 0.45)),
		(1.0 - smoothstep(-1.0, 1.0, d)) * 0.82);
}
