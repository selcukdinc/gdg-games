shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform sampler2D flame_tex : source_color, filter_linear;
instance uniform float flow_speed = 2.8;
instance uniform float dissolve = 0.0;
instance uniform float intensity = 1.35;

void fragment() {
	vec2 uv = UV;
	float wave = sin(uv.x * 8.0 - TIME * flow_speed * 3.2) * 0.06 * uv.x;
	uv.y = clamp(uv.y + wave, 0.0, 1.0);
	vec4 tex = texture(flame_tex, uv);
	float core_mask = smoothstep(dissolve * 0.88, dissolve * 0.88 + 0.16, tex.a);
	vec3 deep_red = vec3(0.95, 0.20, 0.06);
	ALBEDO = mix(deep_red, tex.rgb * intensity, smoothstep(0.15, 0.85, tex.a));
	ALPHA = core_mask * (1.0 - dissolve * 0.85);
}
