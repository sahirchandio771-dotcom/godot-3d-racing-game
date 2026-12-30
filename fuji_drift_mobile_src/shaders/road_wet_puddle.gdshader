shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D roughness_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D puddle_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D sky_reflect_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform float normal_strength : hint_range(0.0, 2.0) = 0.88;
uniform float puddle_strength : hint_range(0.0, 1.0) = 0.58;
uniform float puddle_uv_scale = 0.032;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 base = texture(albedo_tex, UV).rgb;
	float rgh_base = texture(roughness_tex, UV).r;
	vec3 n_map = texture(normal_tex, UV).rgb;

	// Soft feathered morning-dew damp sheen along tire tracks & edges (no harsh polka-dot ovals!)
	float p_raw = texture(puddle_tex, vec2(UV.x, world_pos.z * puddle_uv_scale)).r;
	float damp = smoothstep(0.08, 0.92, p_raw) * puddle_strength;

	NORMAL_MAP = mix(n_map, vec3(0.5, 0.5, 1.0), damp * 0.65);
	NORMAL_MAP_DEPTH = normal_strength * (1.0 - damp * 0.55);

	vec3 wet_base = base * mix(1.0, 0.58, damp);

	vec3 view_dir_w = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 n_w = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 refl_w = reflect(-view_dir_w, n_w);
	float u_sky = atan(refl_w.z, refl_w.x) / (2.0 * 3.14159265) + 0.5;
	float v_sky = clamp(0.5 - asin(clamp(refl_w.y, -0.999, 0.999)) / 3.14159265, 0.06, 0.44);
	vec3 sky_col = texture(sky_reflect_tex, vec2(u_sky, v_sky)).rgb * 0.62;

	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 3.0);
	float refl_mix = damp * clamp(0.06 + fresnel * 0.42, 0.0, 0.36);

	ALBEDO = mix(wet_base, sky_col, refl_mix);
	ROUGHNESS = mix(clamp(rgh_base * 0.80 + 0.22, 0.48, 0.95), 0.14, damp);
	METALLIC = mix(0.02, 0.08, damp);
	SPECULAR = mix(0.38, 0.82, damp);
}
