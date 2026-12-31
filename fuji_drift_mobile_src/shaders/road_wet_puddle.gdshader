shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D roughness_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D puddle_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D sky_reflect_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform float normal_strength : hint_range(0.0, 2.0) = 1.15;
uniform float wet_strength : hint_range(0.0, 1.0) = 0.28;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 base = texture(albedo_tex, UV).rgb;
	float rgh_base = texture(roughness_tex, UV).r;
	vec3 n_map = texture(normal_tex, UV).rgb;

	// Patchy damp puddles only in tire ruts/hollows (keeps crisp dry cracked charcoal asphalt visible!)
	float p_raw = texture(puddle_tex, vec2(UV.x * 1.15, world_pos.z * 0.042)).r;
	float puddle_mask = smoothstep(0.46, 0.84, p_raw);
	float wetness = clamp(0.14 + puddle_mask * 0.86, 0.0, 1.0) * wet_strength;

	// Keep strong crisp micro-aggregate asphalt bump on dry areas, smoother inside damp sheen
	NORMAL_MAP = mix(n_map, vec3(0.5, 0.5, 1.0), wetness * 0.42);
	NORMAL_MAP_DEPTH = normal_strength * (1.0 - wetness * 0.48);

	// Rich dark charcoal weathered asphalt (never pale washed-out grey!)
	vec3 wet_base = base * mix(0.86, 0.48, wetness);

	// Subtle Fresnel sky/sun reflection only where road is actually damp/glancing
	vec3 view_dir_w = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 n_w = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 refl_w = reflect(-view_dir_w, n_w);
	float u_sky = atan(refl_w.z, refl_w.x) / (2.0 * 3.14159265) + 0.5;
	float v_sky = clamp(0.5 - asin(clamp(refl_w.y, -0.999, 0.999)) / 3.14159265, 0.08, 0.44);
	vec3 sky_col = texture(sky_reflect_tex, vec2(u_sky, v_sky)).rgb;

	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 3.6);
	float refl_amt = clamp((0.02 + fresnel * 0.36) * wetness, 0.0, 0.32);

	ALBEDO = mix(wet_base, sky_col * 0.72, refl_amt);
	ROUGHNESS = mix(clamp(rgh_base * 0.58 + 0.34, 0.42, 0.88), 0.14, wetness);
	METALLIC = mix(0.0, 0.14, wetness);
	SPECULAR = mix(0.45, 0.88, wetness);
}
