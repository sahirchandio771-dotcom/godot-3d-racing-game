shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, unshaded;

uniform sampler2D rock_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform vec4 base_blue : source_color = vec4(0.13, 0.21, 0.34, 1.0);
uniform vec4 ridge_blue : source_color = vec4(0.24, 0.33, 0.48, 1.0);
uniform vec4 snow_color : source_color = vec4(0.92, 0.93, 0.94, 1.0);
uniform vec4 haze_color : source_color = vec4(0.56, 0.70, 0.88, 1.0);
uniform float snow_height = 118.0;
uniform float peak_height = 225.0;
uniform vec2 peak_center = vec2(-46.0, -781.0);

varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// Clip wide flat GLB skirt apron before the village/lake loop (z = -205) so it never covers the road!
	if (wpos.z > -245.0) {
		discard;
	}
	float h_norm = clamp(wpos.y / max(1.0, peak_height), 0.0, 1.0);
	float tex_coarse = texture(rock_tex, wpos.xz * 0.0055).r;
	float tex_mid = texture(rock_tex, wpos.xz * 0.015).r;
	float tex_fine = texture(rock_tex, wpos.xz * 0.036).r;

	vec2 rel = wpos.xz - peak_center;
	float angle = atan(rel.y, rel.x);
	float ribs = sin(angle * 15.0 + tex_coarse * 4.5) * 18.0
		+ cos(angle * 29.0 - tex_mid * 3.8) * 11.0
		+ sin(angle * 49.0 + tex_fine * 2.5) * 5.5;
	float snow_line = (wpos.y + ribs - snow_height) / 13.0 + (tex_mid - 0.5) * 1.15;
	float snow_mask = smoothstep(-0.30, 0.45, snow_line);

	vec3 sun_dir = normalize(vec3(0.76, 0.46, 0.45));
	float ndl = clamp(dot(normalize(wnorm), sun_dir), 0.0, 1.0);
	float facet = mix(0.70, 1.14, tex_fine);

	// Natural forested blue-green foothills blending smoothly into FoothillRangeInner
	vec3 foothill_col = mix(vec3(0.11, 0.20, 0.22), vec3(0.18, 0.29, 0.30), ndl * 0.6 + tex_coarse * 0.4);
	vec3 rock_shadow = vec3(0.14, 0.20, 0.34);
	vec3 rock_lit = vec3(0.30, 0.38, 0.52);
	vec3 rock_col = mix(rock_shadow, rock_lit, ndl * 0.72 + tex_mid * 0.28) * facet;
	float forest_blend = smoothstep(0.12, 0.42, h_norm + (tex_coarse - 0.5) * 0.10);
	vec3 slope_col = mix(foothill_col, rock_col, forest_blend);

	vec3 snow_shadow = vec3(0.46, 0.60, 0.80);
	vec3 snow_bright = vec3(0.93, 0.92, 0.90);
	vec3 snow_col = mix(snow_shadow, snow_bright, 0.22 + ndl * 0.78) * mix(0.90, 1.05, tex_mid);

	vec3 col = mix(slope_col, snow_col, snow_mask);
	// Soft atmospheric haze at mid-low slope only (never turning black or white sky-band!)
	float aerial = smoothstep(0.0, 0.32, h_norm) * 0.18 + (1.0 - smoothstep(0.0, 0.16, h_norm)) * 0.20;
	col = mix(col, haze_color.rgb, clamp(aerial, 0.0, 0.30));

	ALBEDO = col;
}
