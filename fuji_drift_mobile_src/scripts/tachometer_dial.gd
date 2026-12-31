extends Control
class_name TachometerDial

var speed_kmh: float = 0.0
var rpm_norm: float = 0.12 # 0..1 (redline ~0.82+)
var gear_text: String = "1"
var drift_charge: float = 0.0 # 0..1 amber boost/drift bar

func set_values(spd: float, rpm: float, gear: String, drift_val: float) -> void:
	speed_kmh = spd
	rpm_norm = clampf(rpm, 0.0, 1.0)
	gear_text = gear
	drift_charge = clampf(drift_val, 0.0, 1.0)
	queue_redraw()

func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.44

	# Subtle translucent dark dial backing
	draw_circle(c, r + 5.0, Color(0.06, 0.08, 0.12, 0.58))

	var start_ang := deg_to_rad(132.0)
	var end_ang := deg_to_rad(408.0) # 276 degree sweep
	var sweep := end_ang - start_ang

	# Base gauge arc
	draw_arc(c, r - 4.0, start_ang, end_ang, 48, Color(0.95, 0.96, 0.98, 0.40), 7.0, true)

	# Redline zone (82% -> 100%)
	var red_start := start_ang + sweep * 0.80
	draw_arc(c, r - 4.0, red_start, end_ang, 18, Color(0.95, 0.20, 0.22, 0.92), 8.5, true)

	# Active RPM arc highlight
	var active_end := start_ang + sweep * rpm_norm
	var active_col := Color(1.0, 1.0, 1.0, 0.94) if rpm_norm < 0.80 else Color(1.0, 0.30, 0.25, 0.98)
	draw_arc(c, r - 4.0, start_ang, active_end, 40, active_col, 7.5, true)

	# Tick marks (0..8 x1000 RPM)
	var font := ThemeDB.fallback_font
	for i in range(9):
		var t := float(i) / 8.0
		var ang := start_ang + sweep * t
		var dir := Vector2(cos(ang), sin(ang))
		var col := Color(0.98, 0.25, 0.25, 0.95) if i >= 7 else Color(1.0, 1.0, 1.0, 0.85)
		draw_line(c + dir * (r - 16.0), c + dir * (r - 2.0), col, 2.4, true)
		var label_pos := c + dir * (r - 26.0) + Vector2(-4.0, 4.0)
		draw_string(font, label_pos, str(i), HORIZONTAL_ALIGNMENT_CENTER, -1, 11, col)

	# Inner drift boost arc (amber, matching screenshot bottom indicator)
	var boost_start := deg_to_rad(118.0)
	var boost_end := deg_to_rad(62.0 + 360.0)
	draw_arc(c, r - 18.0, deg_to_rad(138.0), deg_to_rad(218.0), 16, Color(0.15, 0.18, 0.22, 0.55), 5.0, true)
	if drift_charge > 0.02:
		draw_arc(c, r - 18.0, deg_to_rad(138.0), deg_to_rad(138.0 + 80.0 * drift_charge), 16, Color(1.0, 0.78, 0.18, 0.95), 5.0, true)

	# Needle (drawn beneath digital gear/speed readouts so digits stay crisp & readable)
	var n_ang := start_ang + sweep * rpm_norm
	var n_dir := Vector2(cos(n_ang), sin(n_ang))
	draw_line(c - n_dir * 8.0, c + n_dir * (r - 11.0), Color(1.0, 0.84, 0.22, 0.96), 3.0, true)

	# Gear pill box (left-center, yellow/amber)
	var g_rect := Rect2(c.x - 38.0, c.y - 17.0, 30.0, 34.0)
	draw_rect(g_rect, Color(0.08, 0.09, 0.12, 0.88), true)
	draw_rect(g_rect, Color(1.0, 0.80, 0.16, 0.95), false, 2.0)
	draw_string(font, Vector2(g_rect.position.x + 1.0, g_rect.position.y + 26.0), gear_text, HORIZONTAL_ALIGNMENT_CENTER, 28.0, 24, Color(1.0, 0.84, 0.18, 1.0))

	# Speed readout (right-center, cleanly separated from gear box)
	var spd_str := str(int(round(speed_kmh)))
	draw_string(font, Vector2(c.x + 2.0, c.y + 4.0), spd_str, HORIZONTAL_ALIGNMENT_LEFT, 60.0, 24, Color(1.0, 1.0, 1.0, 0.98))
	draw_string(font, Vector2(c.x + 3.0, c.y + 18.0), "KM/H", HORIZONTAL_ALIGNMENT_LEFT, 48.0, 10, Color(0.84, 0.89, 0.94, 0.88))
