shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, unshaded;

uniform sampler2D rock_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform vec4 base_blue : source_color = vec4(0.18, 0.27, 0.44, 1.0);
uniform vec4 ridge_blue : source_color = vec4(0.28, 0.39, 0.58, 1.0);
uniform vec4 snow_color : source_color = vec4(0.96, 0.97, 1.0, 1.0);
uniform vec4 haze_color : source_color = vec4(0.68, 0.78, 0.92, 1.0);
uniform float snow_height = 104.0;
uniform float peak_height = 171.0;
uniform vec2 peak_center = vec2(-57.0, -491.3);

varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float h_norm = clamp((wpos.y - 6.0) / max(1.0, peak_height - 6.0), 0.0, 1.0);
	float tex_n = texture(rock_tex, wpos.xz * 0.0085).r;
	float tex_n2 = texture(rock_tex, wpos.xz * 0.022).r;

	// Dramatic jagged volcanic snow ribs descending from Mount Fuji's crater!
	float angle = atan(wpos.z - peak_center.y, wpos.x - peak_center.x);
	float ribs = sin(angle * 17.0 + tex_n * 3.8) * 14.0 + cos(angle * 31.0 - tex_n2 * 3.2) * 8.5 + sin(angle * 47.0) * 4.5;
	float snow_line = (wpos.y + ribs - snow_height) / 14.0 + (tex_n - 0.5) * 0.9;
	float snow_mask = smoothstep(-0.35, 0.55, snow_line);

	// Classic Fuji morning sunlight (bright sunlit right face, deep royal slate-blue volcanic left slope!)
	float sun_lit = clamp(dot(wnorm, normalize(vec3(0.72, 0.42, 0.36))), 0.0, 1.0);
	vec3 rock_deep = vec3(0.14, 0.24, 0.46);
	vec3 rock_lit = vec3(0.27, 0.42, 0.66);
	vec3 rock_col = mix(rock_deep, rock_lit, sun_lit * 0.72 + tex_n * 0.28);
	// Fine volcanic gully shading on rock slopes
	rock_col *= mix(0.84, 1.12, tex_n2);

	vec3 snow_shadow = vec3(0.62, 0.76, 0.94);
	vec3 snow_bright = vec3(0.98, 0.99, 1.0);
	vec3 snow_shaded = mix(snow_shadow, snow_bright, 0.28 + sun_lit * 0.72);

	// Soft valley mist hugging ONLY the bottom foothills (keeps cone & snowcap razor crisp like qmpx00.png!)
	float mist = clamp(1.0 - smoothstep(0.0, 0.28, h_norm), 0.0, 1.0) * 0.46;
	vec3 col = mix(rock_col, snow_shaded, snow_mask);
	col = mix(col, vec3(0.64, 0.77, 0.93), mist);

	ALBEDO = col;
}
