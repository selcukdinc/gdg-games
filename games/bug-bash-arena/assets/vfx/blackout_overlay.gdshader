shader_type canvas_item;

// Elektrik Kesintisi (Blackout) — WebGL2 dostu ekran-uzayı çoklu fener & patlama ışığı maskesi.
// Gelecekteki prosedürel Macera Modu (büyük harita + dinamik kamera) ile doğrudan uyumludur.
uniform int light_count = 0;
uniform vec2 light_pos[8];       // ekran UV [0..1]
uniform float light_rad[8];      // ekran yüksekliğine oranlı yarıçap
uniform vec3 light_tint[8];      // hafif sıcak fener/patlama renk tonu
uniform float aspect = 1.7777;
uniform float darkness = 0.965;

void fragment() {
	float vis = 0.0;
	vec3 tint_acc = vec3(0.0);
	for (int i = 0; i < 8; i++) {
		if (i >= light_count) {
			break;
		}
		vec2 d = UV - light_pos[i];
		d.x *= aspect;
		float dist = length(d);
		float r = max(light_rad[i], 0.001);
		float glow = 1.0 - smoothstep(r * 0.28, r, dist);
		vis = max(vis, glow);
		tint_acc += light_tint[i] * glow * 0.12;
	}
	float alpha = clamp(darkness * (1.0 - vis), 0.0, darkness);
	// Karanlıkta derin lacivert-siyah; fener kenarında sıcak hafif hale
	vec3 col = mix(vec3(0.015, 0.02, 0.035), tint_acc, vis * 0.35);
	COLOR = vec4(col, alpha);
}
