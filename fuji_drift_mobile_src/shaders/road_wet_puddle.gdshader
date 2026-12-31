shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D roughness_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D puddle_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D sky_reflect_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D planar_reflect_tex : source_color, filter_linear;
uniform float use_planar = 1.0;
uniform float normal_strength : hint_range(0.0, 2.0) = 1.15;
uniform float wet_strength : hint_range(0.0, 1.0) = 0.78;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 base = texture(albedo_tex, UV).rgb;
	float rgh_base = texture(roughness_tex, UV).r;
	vec3 n_map = texture(normal_tex, UV).rgb;

	// Crisp organic rain puddles across asphalt road (distinct pools + dry cracked asphalt around them!)
	float p_raw = texture(puddle_tex, vec2(UV.x, world_pos.z * 0.038)).r;
	float puddle_mask = smoothstep(0.32, 0.70, p_raw);
	float wetness = clamp(0.10 + puddle_mask * 0.90, 0.0, 1.0) * wet_strength;
	float pool = puddle_mask * clamp(wet_strength * 1.15, 0.0, 1.0);

	// Razor-smooth water surface inside puddles, rough crisp gravel aggregate outside puddles!
	vec3 micro_n = (n_map - vec3(0.5, 0.5, 1.0)) * (1.0 - pool * 0.92);
	NORMAL_MAP = vec3(0.5, 0.5, 1.0) + micro_n;
	NORMAL_MAP_DEPTH = normal_strength * (1.0 - pool * 0.88);

	// Dampened rich dark charcoal asphalt base (wet spots darken dramatically like real rain-soaked stone!)
	vec3 wet_base = base * mix(0.88, 0.34, wetness);

	// Sky panorama fallback reflection
	vec3 view_dir_w = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 n_w = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 refl_w = reflect(-view_dir_w, n_w);
	float u_sky = atan(refl_w.z, refl_w.x) / (2.0 * 3.14159265) + 0.5;
	float v_sky = clamp(0.5 - asin(clamp(refl_w.y, -0.999, 0.999)) / 3.14159265, 0.06, 0.46);
	vec3 sky_col = texture(sky_reflect_tex, vec2(u_sky, v_sky)).rgb;

	// TRUE real-time planar mirror reflection of car, sakura trees, houses, poles & Mount Fuji!
	vec2 ripple = (n_map.xy - vec2(0.5)) * 0.008 * pool;
	vec2 refl_uv = clamp(vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + ripple, vec2(0.002), vec2(0.998));
	vec3 planar_col = texture(planar_reflect_tex, refl_uv).rgb;
	vec3 refl_col = mix(sky_col * 0.82, planar_col, use_planar);

	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 2.2);
	float refl_amt = clamp(pool * (0.28 + fresnel * 0.68) + wetness * fresnel * 0.16, 0.0, 0.86);

	ALBEDO = mix(wet_base, refl_col, refl_amt);
	ROUGHNESS = mix(clamp(rgh_base * 0.55 + 0.34, 0.40, 0.86), 0.03, pool);
	METALLIC = mix(0.0, 0.25, pool);
	SPECULAR = mix(0.45, 1.0, max(pool, wetness * 0.5));
}
