shader_type spatial;
render_mode blend_add, depth_draw_never, cull_back, unshaded;

uniform vec4 shield_color : source_color = vec4(0.26, 0.52, 0.96, 1.0);
uniform float rim_power : hint_range(1.0, 6.0) = 2.4;
uniform float alpha_mult : hint_range(0.0, 1.5) = 0.85;
uniform float pulse_speed : hint_range(0.0, 10.0) = 3.0;

void fragment() {
	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - ndotv, rim_power);
	float pulse = pulse_speed > 0.01 ? (0.85 + 0.15 * sin(TIME * pulse_speed)) : 1.0;
	ALBEDO = shield_color.rgb * (1.2 + rim * 0.8);
	ALPHA = clamp((0.14 + rim * 0.86) * alpha_mult * pulse, 0.0, 1.0);
}
