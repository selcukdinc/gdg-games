shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform sampler2D flame_tex : source_color, filter_linear;
uniform float flow_speed = 2.8;
uniform float dissolve : hint_range(0.0, 1.0) = 0.0;
uniform float intensity : hint_range(0.5, 2.5) = 1.45;

void fragment() {
	vec2 uv = UV;
	float wave = sin(uv.x * 8.5 - TIME * flow_speed * 3.5) * 0.09 * uv.x;
	uv.y = clamp(uv.y + wave, 0.0, 1.0);
	vec4 tex = texture(flame_tex, uv);
	float alpha_boost = clamp(tex.a * 2.1, 0.0, 1.0);
	float edge = smoothstep(dissolve * 0.85, dissolve * 0.85 + 0.18, alpha_boost);
	// Rich saturated orange -> red-crimson flame body with hot yellow-white spine
	vec3 deep_red = vec3(0.95, 0.18, 0.06);
	vec3 hot_col = tex.rgb * intensity;
	ALBEDO = mix(deep_red, hot_col, clamp(tex.a * 1.35, 0.0, 1.0));
	ALPHA = edge * (1.0 - dissolve * 0.85);
}
