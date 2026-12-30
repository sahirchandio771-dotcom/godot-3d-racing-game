shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D roughness_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D puddle_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D sky_reflect_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform float normal_strength : hint_range(0.0, 2.0) = 0.72;
uniform float wet_strength : hint_range(0.0, 1.0) = 0.90;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 base = texture(albedo_tex, UV).rgb;
	float rgh_base = texture(roughness_tex, UV).r;
	vec3 n_map = texture(normal_tex, UV).rgb;

	// Rain-slick wet asphalt across entire Fuji mountain road (matching qmpx00.png!)
	float p_raw = texture(puddle_tex, vec2(UV.x * 1.1, world_pos.z * 0.045)).r;
	float wetness = clamp(0.55 + p_raw * 0.45, 0.0, 1.0) * wet_strength;

	// Soft vertical micro-stretch on normal map gives authentic rain-soaked stretched reflections!
	vec3 stretched_n = mix(n_map, vec3(0.5, 0.5, 1.0), 0.48 + wetness * 0.34);
	NORMAL_MAP = stretched_n;
	NORMAL_MAP_DEPTH = normal_strength * (1.0 - wetness * 0.55);

	// Rich dark charcoal wet asphalt base (matches dramatic rain-slick contrast in qmpx00.png!)
	vec3 wet_base = base * mix(1.0, 0.30, wetness);

	// Sample vivid sky/clouds/golden sun panorama for crisp Fresnel road reflection
	vec3 view_dir_w = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 n_w = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 refl_w = reflect(-view_dir_w, n_w);
	float u_sky = atan(refl_w.z, refl_w.x) / (2.0 * 3.14159265) + 0.5;
	float v_sky = clamp(0.5 - asin(clamp(refl_w.y, -0.999, 0.999)) / 3.14159265, 0.08, 0.44);
	vec3 sky_col = texture(sky_reflect_tex, vec2(u_sky, v_sky)).rgb;

	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 3.0);
	float refl_amt = clamp((0.08 + fresnel * 0.62) * wetness * (0.55 + p_raw * 0.65), 0.0, 0.68);

	// Crisp warm amber lantern bounce on right edge & subtle crimson chevron bounce on left edge!
	float edge_r = smoothstep(0.62, 0.97, UV.x) * wetness * (0.34 + 0.32 * fresnel);
	float edge_l = smoothstep(0.36, 0.03, UV.x) * wetness * (0.24 + 0.24 * fresnel);
	vec3 edge_glow = vec3(1.0, 0.54, 0.20) * edge_r * 0.58 + vec3(0.95, 0.20, 0.18) * edge_l * 0.36;

	ALBEDO = mix(wet_base, sky_col * 0.82, refl_amt * 0.72) + edge_glow;
	ROUGHNESS = mix(clamp(rgh_base * 0.65 + 0.18, 0.28, 0.80), 0.05, wetness);
	METALLIC = mix(0.06, 0.28, wetness);
	SPECULAR = mix(0.55, 1.0, wetness);
}
