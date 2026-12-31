shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 shallow_color : source_color = vec4(0.04, 0.26, 0.32, 0.96);
uniform vec4 deep_color : source_color = vec4(0.01, 0.10, 0.18, 0.98);
uniform vec4 foam_color : source_color = vec4(0.68, 0.82, 0.88, 0.80);
uniform vec4 sky_tint : source_color = vec4(0.14, 0.36, 0.56, 1.0);
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D planar_reflect_tex : source_color, filter_linear;
uniform sampler2D sky_reflect_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform float use_planar = 1.0;
uniform float wave_speed = 0.085;
uniform float uv_scale = 0.18;
uniform float normal_strength = 0.90;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(world_pos.x * 0.48 + TIME * 2.1) * 0.020 + cos(world_pos.z * 0.38 + TIME * 1.7) * 0.020;
}

void fragment() {
	vec2 uv1 = world_pos.xz * uv_scale + vec2(TIME * wave_speed * 0.40, TIME * wave_speed);
	vec2 uv2 = world_pos.xz * (uv_scale * 1.9) + vec2(-TIME * wave_speed * 0.35, TIME * wave_speed * 0.72);
	vec3 n1 = texture(normal_tex, uv1).rgb;
	vec3 n2 = texture(normal_tex, uv2).rgb;
	vec3 n_blend = normalize(mix(n1, n2, 0.5));
	NORMAL_MAP = n_blend;
	NORMAL_MAP_DEPTH = normal_strength;

	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 2.1);

	vec3 view_dir_w = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 n_w = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 refl_w = reflect(-view_dir_w, n_w);
	float u_sky = atan(refl_w.z, refl_w.x) / (2.0 * 3.14159265) + 0.5;
	float v_sky = clamp(0.5 - asin(clamp(refl_w.y, -0.999, 0.999)) / 3.14159265, 0.06, 0.46);
	vec3 sky_col = texture(sky_reflect_tex, vec2(u_sky, v_sky)).rgb;

	vec2 ripple = (n_blend.xy - vec2(0.5)) * 0.024;
	vec2 refl_uv = clamp(vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + ripple, vec2(0.002), vec2(0.998));
	vec3 planar_col = texture(planar_reflect_tex, refl_uv).rgb;
	vec3 refl_env = mix(sky_col, planar_col, use_planar);

	float ripple_band = sin(world_pos.z * 1.8 + world_pos.x * 0.4 + TIME * 2.6 + n_blend.x * 5.0) * 0.5 + 0.5;
	float edge_foam = smoothstep(0.43, 0.50, abs(UV.x - 0.5));
	float whitewater = smoothstep(0.88, 0.99, ripple_band);

	vec3 base = mix(deep_color.rgb, shallow_color.rgb, ripple_band * 0.65 + edge_foam * 0.20);
	vec3 col = mix(base, refl_env, clamp(0.32 + fresnel * 0.62, 0.0, 0.88));
	col = mix(col, foam_color.rgb, clamp(edge_foam * 0.28 + whitewater * 0.22, 0.0, 0.48));

	ALBEDO = col;
	ROUGHNESS = mix(0.05, 0.28, edge_foam);
	METALLIC = 0.08;
	SPECULAR = 0.95;
	ALPHA = 0.96;
}
