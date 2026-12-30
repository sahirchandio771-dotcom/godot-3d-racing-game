shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 shallow_color : source_color = vec4(0.18, 0.56, 0.58, 0.86);
uniform vec4 deep_color : source_color = vec4(0.06, 0.25, 0.34, 0.94);
uniform vec4 foam_color : source_color = vec4(0.88, 0.95, 0.98, 0.9);
uniform vec4 sky_reflect_color : source_color = vec4(0.62, 0.80, 0.95, 1.0);
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap;
uniform float wave_speed = 0.085;
uniform float uv_scale = 0.14;
uniform float normal_strength = 0.65;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(world_pos.x * 0.45 + TIME * 2.2) * 0.025 + cos(world_pos.z * 0.35 + TIME * 1.8) * 0.025;
}

void fragment() {
	vec2 uv1 = world_pos.xz * uv_scale + vec2(TIME * wave_speed * 0.45, TIME * wave_speed);
	vec2 uv2 = world_pos.xz * (uv_scale * 1.65) + vec2(-TIME * wave_speed * 0.35, TIME * wave_speed * 0.72);
	vec3 n1 = texture(normal_tex, uv1).rgb;
	vec3 n2 = texture(normal_tex, uv2).rgb;
	vec3 n_blend = normalize(mix(n1, n2, 0.5));
	NORMAL_MAP = n_blend;
	NORMAL_MAP_DEPTH = normal_strength;

	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 3.0);

	// Subtle riverbank foam streaks & shimmering river rapids pattern
	float ripple = sin(world_pos.z * 1.3 + TIME * 3.1 + n_blend.x * 5.0) * 0.5 + 0.5;
	float edge_foam = smoothstep(0.42, 0.50, abs(UV.x - 0.5));
	float whitewater = smoothstep(0.82, 0.97, ripple * (0.4 + 0.6 * abs(n_blend.x - 0.5) * 2.0));

	vec3 base = mix(deep_color.rgb, shallow_color.rgb, clamp(0.45 + ripple * 0.35 + edge_foam * 0.3, 0.0, 1.0));
	vec3 refl = mix(base, sky_reflect_color.rgb, fresnel * 0.62);
	vec3 col = mix(refl, foam_color.rgb, clamp(edge_foam * 0.55 + whitewater * 0.45, 0.0, 0.78));

	ALBEDO = col;
	ROUGHNESS = mix(0.08, 0.24, edge_foam);
	METALLIC = 0.08;
	SPECULAR = 0.85;
	ALPHA = clamp(mix(deep_color.a, 0.98, edge_foam + fresnel * 0.3), 0.75, 0.98);
}
