shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 shallow_color : source_color = vec4(0.08, 0.34, 0.38, 0.90);
uniform vec4 deep_color : source_color = vec4(0.02, 0.14, 0.22, 0.96);
uniform vec4 foam_color : source_color = vec4(0.90, 0.96, 0.99, 0.92);
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D sky_reflect_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D planar_reflect_tex : source_color, hint_default_black, filter_linear;
uniform float use_planar : hint_range(0.0, 1.0) = 0.0;
uniform float wave_speed = 0.085;
uniform float uv_scale = 0.14;
uniform float normal_strength = 0.58;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(world_pos.x * 0.45 + TIME * 2.1) * 0.02 + cos(world_pos.z * 0.35 + TIME * 1.7) * 0.02;
}

void fragment() {
	vec2 uv1 = world_pos.xz * uv_scale + vec2(TIME * wave_speed * 0.4, TIME * wave_speed);
	vec2 uv2 = world_pos.xz * (uv_scale * 1.8) + vec2(-TIME * wave_speed * 0.35, TIME * wave_speed * 0.72);
	vec3 n1 = texture(normal_tex, uv1).rgb;
	vec3 n2 = texture(normal_tex, uv2).rgb;
	vec3 n_blend = normalize(mix(n1, n2, 0.5));
	NORMAL_MAP = n_blend;
	NORMAL_MAP_DEPTH = normal_strength;

	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = clamp(pow(1.0 - ndotv, 2.2) + 0.12, 0.0, 0.96);

	// Sky panorama reflection
	vec3 view_dir_w = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 n_w = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 refl_w = reflect(-view_dir_w, n_w);
	float u_sky = atan(refl_w.z, refl_w.x) / (2.0 * 3.14159265) + 0.5;
	float v_sky = clamp(0.5 - asin(clamp(refl_w.y, -0.999, 0.999)) / 3.14159265, 0.02, 0.49);
	vec3 sky_col = texture(sky_reflect_tex, vec2(u_sky, v_sky)).rgb;

	// Blend real SubViewport planar mirror reflection (trees, houses, Fuji, clouds!)
	vec2 distort = (n_blend.xy - 0.5) * 0.045;
	vec2 refl_uv = clamp(vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + distort, vec2(0.002), vec2(0.998));
	vec3 planar_col = texture(planar_reflect_tex, refl_uv).rgb;
	vec3 final_refl = mix(sky_col, planar_col, use_planar * 0.85);

	float ripple = sin(world_pos.z * 1.45 + TIME * 3.0 + n_blend.x * 5.2) * 0.5 + 0.5;
	float edge_foam = smoothstep(0.41, 0.50, abs(UV.x - 0.5));
	float whitewater = smoothstep(0.84, 0.97, ripple * (0.4 + 0.6 * abs(n_blend.x - 0.5) * 2.0));

	vec3 base = mix(deep_color.rgb, shallow_color.rgb, clamp(0.40 + ripple * 0.35 + edge_foam * 0.35, 0.0, 1.0));
	vec3 water_col = mix(base, final_refl, fresnel * 0.78);
	vec3 col = mix(water_col, foam_color.rgb, clamp(edge_foam * 0.52 + whitewater * 0.36, 0.0, 0.76));

	ALBEDO = col;
	ROUGHNESS = mix(0.06, 0.22, edge_foam);
	METALLIC = 0.08;
	SPECULAR = 0.92;
	ALPHA = clamp(mix(deep_color.a, 0.98, edge_foam + fresnel * 0.28), 0.78, 0.98);
}
