shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 paint_color : source_color = vec4(0.10, 0.30, 0.80, 1.0);
uniform vec4 dirt_color : source_color = vec4(0.28, 0.23, 0.18, 1.0);
uniform float dirt_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec3 car_origin = vec3(0.0);
uniform vec3 car_back_dir = vec3(0.0, 0.0, 1.0);
uniform sampler2D dirt_noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D sky_reflect_tex : source_color, repeat_enable, filter_linear_mipmap;

varying vec3 rel_pos;
varying float rear_factor;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	rel_pos = wp - car_origin;
	rear_factor = clamp((dot(rel_pos, car_back_dir) + 0.6) / 2.2, 0.0, 1.0);
}

void fragment() {
	// Dynamic rear & lower-skirt road grime/mud spray buildup as player drives & drifts!
	float noise = texture(dirt_noise_tex, vec2(rel_pos.x + rel_pos.z, rel_pos.y) * 1.65).r;
	float low_mask = smoothstep(0.86, 0.18, rel_pos.y);
	float rear_boost = mix(0.45, 1.35, rear_factor);
	float dirt_mask = smoothstep(0.20, 0.72, noise * 1.15 * rear_boost) * low_mask * dirt_amount;

	// Clearcoat glossy sky reflection on clean paint panels
	vec3 view_dir_w = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 n_w = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 refl_w = reflect(-view_dir_w, n_w);
	float u_sky = atan(refl_w.z, refl_w.x) / (2.0 * 3.14159265) + 0.5;
	float v_sky = clamp(0.5 - asin(clamp(refl_w.y, -0.999, 0.999)) / 3.14159265, 0.02, 0.49);
	vec3 sky_col = texture(sky_reflect_tex, vec2(u_sky, v_sky)).rgb;

	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 2.8);

	vec3 clean_col = mix(paint_color.rgb, sky_col, fresnel * 0.42);
	ALBEDO = mix(clean_col, dirt_color.rgb, clamp(dirt_mask * 0.88, 0.0, 0.88));
	METALLIC = mix(0.64, 0.04, dirt_mask);
	ROUGHNESS = mix(0.16, 0.92, dirt_mask);
	CLEARCOAT = mix(0.92, 0.0, dirt_mask);
	CLEARCOAT_ROUGHNESS = 0.08;
	SPECULAR = mix(0.82, 0.25, dirt_mask);
}
