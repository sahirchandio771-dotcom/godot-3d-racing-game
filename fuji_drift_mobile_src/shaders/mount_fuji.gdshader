shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, unshaded;

uniform sampler2D rock_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D snow_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform vec4 base_blue : source_color = vec4(0.13, 0.21, 0.34, 1.0);
uniform vec4 ridge_blue : source_color = vec4(0.24, 0.33, 0.48, 1.0);
uniform vec4 snow_color : source_color = vec4(0.92, 0.93, 0.94, 1.0);
uniform vec4 haze_color : source_color = vec4(0.56, 0.70, 0.88, 1.0);
uniform vec3 sun_dir = vec3(0.76, 0.46, 0.45);
uniform vec3 sun_tint : source_color = vec3(1.0, 0.96, 0.90);
uniform float snow_height = 118.0;
uniform float peak_height = 225.0;
uniform vec2 peak_center = vec2(-46.0, -781.0);
uniform float ambient_scale = 1.0;

varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	if (wpos.z > -245.0) {
		discard;
	}
	float h_norm = clamp(wpos.y / max(1.0, peak_height), 0.0, 1.0);
	vec3 r_coarse = texture(rock_tex, wpos.xz * 0.0055).rgb;
	vec3 r_mid = texture(rock_tex, wpos.xz * 0.015).rgb;
	vec3 s_detail = texture(snow_tex, wpos.xz * 0.018).rgb;
	float tex_n = r_coarse.r;
	float tex_m = r_mid.r;

	vec2 rel = wpos.xz - peak_center;
	float angle = atan(rel.y, rel.x);
	float ribs = sin(angle * 15.0 + tex_n * 4.5) * 18.0
		+ cos(angle * 29.0 - tex_m * 3.8) * 11.0
		+ sin(angle * 49.0 + s_detail.r * 2.5) * 5.5;
	float snow_line = (wpos.y + ribs - snow_height) / 13.0 + (tex_m - 0.5) * 1.15;
	float snow_mask = smoothstep(-0.30, 0.45, snow_line);

	vec3 sdir = normalize(sun_dir);
	float ndl = clamp(dot(normalize(wnorm), sdir), 0.0, 1.0);

	// Real PolyHaven rock_face texture blended with blue-slate volcanic atmospheric shadow!
	vec3 rock_real = mix(r_coarse, r_mid, 0.45);
	vec3 foothill_col = mix(vec3(0.09, 0.16, 0.16), vec3(0.16, 0.25, 0.24), ndl * 0.65 + tex_n * 0.35);
	vec3 rock_shadow = rock_real * vec3(0.32, 0.42, 0.62);
	vec3 rock_lit = rock_real * mix(vec3(0.62, 0.66, 0.72), sun_tint, 0.35);
	vec3 rock_col = mix(rock_shadow, rock_lit, 0.18 + ndl * 0.82);
	float forest_blend = smoothstep(0.12, 0.42, h_norm + (tex_n - 0.5) * 0.10);
	vec3 slope_col = mix(foothill_col, rock_col, forest_blend);

	// Real PolyHaven snow_02 texture shaded by sunrise/sunset/night light!
	vec3 snow_shadow = s_detail * vec3(0.46, 0.60, 0.80);
	vec3 snow_bright = s_detail * mix(vec3(0.92, 0.92, 0.92), sun_tint, 0.42);
	vec3 snow_col = mix(snow_shadow, snow_bright, 0.20 + ndl * 0.80);

	vec3 col = mix(slope_col, snow_col, snow_mask) * ambient_scale;
	float aerial = smoothstep(0.0, 0.34, h_norm) * 0.18 + (1.0 - smoothstep(0.0, 0.16, h_norm)) * 0.20;
	col = mix(col, haze_color.rgb * ambient_scale, clamp(aerial, 0.0, 0.28));

	ALBEDO = col;
}
