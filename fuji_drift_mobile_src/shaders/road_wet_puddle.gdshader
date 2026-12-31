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

	// Natural continuous dampness across tire tracks & rain-soaked asphalt (NO isolated cartoon white blobs!)
	float damp_var = texture(puddle_tex, vec2(UV.x, world_pos.z * 0.028)).r;
	float lane = fract(UV.x * 2.0);
	float track = smoothstep(0.22, 0.0, abs(lane - 0.30)) + smoothstep(0.22, 0.0, abs(lane - 0.72));
	float wetness = clamp(mix(0.32, 1.0, damp_var * 0.70 + track * 0.45) * wet_strength, 0.0, 1.0);
	float pool = clamp((damp_var - 0.25) * 1.15 + track * 0.35, 0.0, 1.0) * wet_strength;

	// Keep crisp PolyHaven asphalt aggregate normal on drier strips, glassy smooth water sheen on wet tracks!
	vec3 micro_n = (n_map - vec3(0.5, 0.5, 1.0)) * (1.0 - pool * 0.78);
	NORMAL_MAP = vec3(0.5, 0.5, 1.0) + micro_n;
	NORMAL_MAP_DEPTH = normal_strength * (1.0 - pool * 0.68);

	// Rich rain-darkened dark charcoal asphalt (subtle worn darker wheel tracks)
	vec3 wet_base = base * mix(0.88, 0.44, wetness) * (1.0 - track * 0.14);

	// Fallback procedural/panorama reflection
	vec3 view_dir_w = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 n_w = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 refl_w = reflect(-view_dir_w, n_w);
	float u_sky = atan(refl_w.z, refl_w.x) / (2.0 * 3.14159265) + 0.5;
	float v_sky = clamp(0.5 - asin(clamp(refl_w.y, -0.999, 0.999)) / 3.14159265, 0.06, 0.46);
	vec3 sky_col = texture(sky_reflect_tex, vec2(u_sky, v_sky)).rgb;

	// Smooth real-time planar reflection of R34 GT-R, houses, cherry blossoms, Mount Fuji & live clouds!
	vec2 ripple = (n_map.xy - vec2(0.5)) * mix(0.012, 0.004, pool);
	vec2 refl_uv = clamp(vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + ripple, vec2(0.002), vec2(0.998));
	vec3 planar_col = texture(planar_reflect_tex, refl_uv).rgb;
	vec3 refl_col = mix(sky_col * 0.80, planar_col, use_planar);

	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 2.8);
	// Realistic Schlick Fresnel: dark rich asphalt looking down, vivid mirror reflections at grazing angles!
	float refl_amt = clamp((0.08 + fresnel * 0.68) * pool * 0.92 + wetness * fresnel * 0.18, 0.0, 0.72);

	ALBEDO = mix(wet_base, refl_col, refl_amt);
	ROUGHNESS = mix(clamp(rgh_base * 0.52 + 0.34, 0.42, 0.88), 0.05, pool);
	METALLIC = mix(0.0, 0.22, pool);
	SPECULAR = mix(0.42, 1.0, wetness);
}
