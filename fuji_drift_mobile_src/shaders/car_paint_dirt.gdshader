shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 paint_color : source_color = vec4(0.07, 0.30, 0.88, 1.0);
uniform vec4 dirt_color : source_color = vec4(0.20, 0.17, 0.14, 1.0);
uniform float dirt_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec3 car_origin = vec3(0.0);
uniform vec3 car_back_dir = vec3(0.0, 0.0, 1.0);
uniform sampler2D dirt_noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D sky_reflect_tex : source_color, repeat_enable, filter_linear_mipmap;

varying vec3 rel_pos;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	rel_pos = wp - car_origin;
}

void fragment() {
	// Ultra-subtle smooth lower-skirt road dust only (NO blotchy camo patterns on the blue bumper!)
	float noise = texture(dirt_noise_tex, vec2(rel_pos.x + rel_pos.z, rel_pos.y) * 2.2).r;
	float low_grad = smoothstep(0.38, 0.06, rel_pos.y);
	float dust = clamp(low_grad * (0.45 + 0.55 * noise) * dirt_amount * 0.42, 0.0, 0.42);

	// Razor-glossy metallic clearcoat sky reflection (matches Porsche 911 GT3 in qmpx00.png!)
	vec3 view_dir_w = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 n_w = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 refl_w = reflect(-view_dir_w, n_w);
	float u_sky = atan(refl_w.z, refl_w.x) / (2.0 * 3.14159265) + 0.5;
	float v_sky = clamp(0.5 - asin(clamp(refl_w.y, -0.999, 0.999)) / 3.14159265, 0.02, 0.48);
	vec3 sky_col = texture(sky_reflect_tex, vec2(u_sky, v_sky)).rgb;

	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 2.4);

	vec3 clean_col = mix(paint_color.rgb, sky_col, fresnel * 0.48);
	ALBEDO = mix(clean_col, dirt_color.rgb, dust);
	METALLIC = mix(0.74, 0.08, dust);
	ROUGHNESS = mix(0.13, 0.85, dust);
	CLEARCOAT = mix(0.98, 0.1, dust);
	CLEARCOAT_ROUGHNESS = 0.06;
	SPECULAR = mix(0.90, 0.30, dust);
}
