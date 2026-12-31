shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 shallow_color : source_color = vec4(0.04, 0.26, 0.32, 0.96);
uniform vec4 deep_color : source_color = vec4(0.01, 0.10, 0.18, 0.98);
uniform vec4 foam_color : source_color = vec4(0.68, 0.82, 0.88, 0.80);
uniform vec4 sky_tint : source_color = vec4(0.14, 0.36, 0.56, 1.0);
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap;
uniform float wave_speed = 0.095;
uniform float uv_scale = 0.16;
uniform float normal_strength = 0.85;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(world_pos.x * 0.48 + TIME * 2.2) * 0.022 + cos(world_pos.z * 0.38 + TIME * 1.8) * 0.022;
}

void fragment() {
	vec2 uv1 = world_pos.xz * uv_scale + vec2(TIME * wave_speed * 0.42, TIME * wave_speed);
	vec2 uv2 = world_pos.xz * (uv_scale * 1.9) + vec2(-TIME * wave_speed * 0.36, TIME * wave_speed * 0.75);
	vec3 n1 = texture(normal_tex, uv1).rgb;
	vec3 n2 = texture(normal_tex, uv2).rgb;
	vec3 n_blend = normalize(mix(n1, n2, 0.5));
	NORMAL_MAP = n_blend;
	NORMAL_MAP_DEPTH = normal_strength;

	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 3.0);

	// Crisp flowing river wave bands visible from every angle!
	float ripple = sin(world_pos.z * 1.9 + world_pos.x * 0.4 + TIME * 3.0 + n_blend.x * 6.0) * 0.5 + 0.5;
	float ripple2 = cos(world_pos.z * 3.2 - world_pos.x * 0.8 + TIME * 2.3 + n_blend.y * 5.0) * 0.5 + 0.5;
	float wave_mix = clamp(ripple * 0.6 + ripple2 * 0.4, 0.0, 1.0);
	float edge_foam = smoothstep(0.42, 0.50, abs(UV.x - 0.5));
	float whitewater = smoothstep(0.84, 0.98, wave_mix);

	vec3 base = mix(deep_color.rgb, shallow_color.rgb, wave_mix * 0.85 + edge_foam * 0.15);
	vec3 refl = mix(base, sky_tint.rgb, fresnel * 0.38);
	vec3 col = mix(refl, foam_color.rgb, clamp(edge_foam * 0.30 + whitewater * 0.28, 0.0, 0.55));

	ALBEDO = col;
	ROUGHNESS = mix(0.24, 0.36, edge_foam);
	METALLIC = 0.0;
	SPECULAR = 0.32;
	ALPHA = 0.96;
}
