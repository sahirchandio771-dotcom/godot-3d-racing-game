extends CanvasLayer
class_name HUDController

signal start_game_requested
signal pause_toggled(paused: bool)
signal restart_requested
signal clean_car_requested
signal quality_selected(q: int)
signal camera_distance_changed(d: float)
signal paint_selected(idx: int)
signal mute_toggled(muted: bool)
signal camera_cycle_requested
signal orbit_drag(dx: float, dy: float)
signal orbit_angle_set(deg: float)
signal time_cycle_requested
signal rain_toggle_requested

var car: CarController = null
var settings: GraphicsSettings = null
var chase_camera: ChaseCamera = null
var track_builder: TrackBuilder = null

var in_title: bool = true

# Multi-touch tracking (index -> pad name OR "_orbit")
var _touch_map: Dictionary = {}
var _active_state: Dictionary = {"left": false, "right": false, "gas": false, "brake": false, "handbrake": false}
var _mouse_orbiting: bool = false

# UI nodes
var _title_overlay: Control
var _play_btn: Button
var _title_anim_t: float = 0.0
var _drive_hud: Control
var _tacho: TachometerDial
var _score_label: Label
var _lap_label: Label
var _timer_label: Label
var _drift_dist_label: Label
var _active_drift_label: Label
var _popup_label: Label
var _popup_timer: float = 0.0
var _compass_label: Label
var _cam_btn: Button
var _time_btn: Button
var _rain_btn: Button
var _mute_btn: Button
var _fps_label: Label
var _orbit_bar: Control
var _orbit_slider: HSlider
var _minimap: Control

var _pause_overlay: Control
var _settings_overlay: Control
var _dist_slider: HSlider
var _dist_val_label: Label

var _btn_left: Control
var _btn_right: Control
var _btn_gas: Control
var _btn_brake: Control
var _btn_hb: Control
var _click_player: AudioStreamPlayer
var _font_bold: Font
var _font_semi: Font

func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_hud()
	_setup_click_audio()

func _setup_click_audio() -> void:
	_click_player = AudioStreamPlayer.new()
	_click_player.stream = load("res://assets/audio/ui_click.wav") as AudioStream
	_click_player.volume_db = -8.0
	add_child(_click_player)

func _play_click() -> void:
	if _click_player and (settings == null or not settings.muted):
		_click_player.play()

func bind(c: CarController, s: GraphicsSettings, cam: ChaseCamera, tb: TrackBuilder) -> void:
	car = c
	settings = s
	chase_camera = cam
	track_builder = tb
	if car:
		car.drift_banked.connect(_on_drift_banked)
		car.drift_lost.connect(_on_drift_lost)
		car.lap_completed.connect(_on_lap_completed)
	if settings:
		_sync_settings_ui()
	_update_screen_visibility()

func show_title_screen() -> void:
	in_title = true
	_pause_overlay.visible = false
	_settings_overlay.visible = false
	_update_screen_visibility()

func start_gameplay() -> void:
	in_title = false
	_update_screen_visibility()
	emit_signal("start_game_requested")

func _update_screen_visibility() -> void:
	if _title_overlay: _title_overlay.visible = in_title
	if _drive_hud: _drive_hud.visible = not in_title
	if _orbit_bar: _orbit_bar.visible = (not in_title and chase_camera != null and chase_camera.mode == ChaseCamera.Mode.ORBIT_360)

func _build_hud() -> void:
	_font_bold = load("res://assets/fonts/Inter-ExtraBold.ttf") as Font
	_font_semi = load("res://assets/fonts/Inter-SemiBold.ttf") as Font

	var root := Control.new()
	root.name = "HUDRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# ========================= CLEAN CINEMATIC START SCREEN =========================
	# ZERO top header text clutter — pure unobstructed view of R34 GT-R, village, sakura & Mount Fuji!
	_title_overlay = Control.new()
	_title_overlay.name = "TitleOverlay"
	_title_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_title_overlay)

	var b_wrap := VBoxContainer.new()
	b_wrap.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	b_wrap.offset_top = -126
	b_wrap.offset_bottom = -20
	b_wrap.alignment = BoxContainer.ALIGNMENT_END
	b_wrap.add_theme_constant_override("separation", 10)
	b_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_overlay.add_child(b_wrap)

	var start_center := CenterContainer.new()
	start_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_play_btn = Button.new()
	_play_btn.text = "PLAY"
	_play_btn.custom_minimum_size = Vector2(236, 56)
	_play_btn.pivot_offset = Vector2(118, 28)
	_play_btn.focus_mode = Control.FOCUS_NONE
	if _font_bold: _play_btn.add_theme_font_override("font", _font_bold)
	_play_btn.add_theme_font_size_override("font_size", 24)
	_play_btn.add_theme_color_override("font_color", Color(0.05, 0.07, 0.12))
	_play_btn.add_theme_stylebox_override("normal", _make_pill_style(Color(1.0, 0.80, 0.16, 0.96), Color(1.0, 0.96, 0.78, 1.0), 2, 28))
	_play_btn.add_theme_stylebox_override("hover", _make_pill_style(Color(1.0, 0.88, 0.36, 1.0), Color(1, 1, 1, 1), 2, 28))
	_play_btn.add_theme_stylebox_override("pressed", _make_pill_style(Color(0.90, 0.66, 0.06, 1.0), Color(1, 1, 1, 1), 2, 28))
	_play_btn.pressed.connect(func():
		_play_click()
		start_gameplay()
	)
	start_center.add_child(_play_btn)
	b_wrap.add_child(start_center)

	var sub_row := HBoxContainer.new()
	sub_row.alignment = BoxContainer.ALIGNMENT_CENTER
	sub_row.add_theme_constant_override("separation", 14)
	var s_btn := _make_icon_btn("SETTINGS", 118)
	s_btn.pressed.connect(func():
		_play_click()
		_settings_overlay.visible = true
		_sync_settings_ui()
	)
	var o_btn := _make_icon_btn("360° VIEW", 118)
	o_btn.pressed.connect(func():
		_play_click()
		start_gameplay()
		if chase_camera:
			chase_camera.set_mode(ChaseCamera.Mode.ORBIT_360)
			if _cam_btn: _cam_btn.text = "CAM: 360°"
			_update_screen_visibility()
	)
	sub_row.add_child(s_btn)
	sub_row.add_child(o_btn)
	b_wrap.add_child(sub_row)

	# ========================= IN-GAME DRIVING HUD =========================
	_drive_hud = Control.new()
	_drive_hud.name = "DriveHUD"
	_drive_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_drive_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_drive_hud)

	# --- TOP-LEFT: Clean Minimal Track Minimap + FPS (NO FUJI DRIFT text box!) ---
	_minimap = MinimapControl.new()
	_minimap.position = Vector2(18, 16)
	_minimap.size = Vector2(104, 104)
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drive_hud.add_child(_minimap)

	_fps_label = Label.new()
	_fps_label.position = Vector2(22, 124)
	_fps_label.text = "FPS --"
	if _font_semi: _fps_label.add_theme_font_override("font", _font_semi)
	_fps_label.add_theme_font_size_override("font_size", 11)
	_fps_label.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0, 0.72))
	_fps_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	_drive_hud.add_child(_fps_label)

	# --- TOP-CENTER: 360° Camera Switch & Angle Bar ---
	_orbit_bar = PanelContainer.new()
	_orbit_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_orbit_bar.offset_left = 340
	_orbit_bar.offset_right = -340
	_orbit_bar.offset_top = 54
	_orbit_bar.offset_bottom = 96
	_orbit_bar.visible = false
	_orbit_bar.add_theme_stylebox_override("panel", _make_pill_style(Color(0.05, 0.08, 0.14, 0.72), Color(1.0, 0.80, 0.18, 0.75), 1, 10))
	var ob_hb := HBoxContainer.new()
	ob_hb.add_theme_constant_override("separation", 10)
	var ob_lbl := Label.new()
	ob_lbl.text = "360°"
	ob_lbl.add_theme_font_size_override("font_size", 13)
	ob_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.25))
	_orbit_slider = HSlider.new()
	_orbit_slider.min_value = 0.0
	_orbit_slider.max_value = 360.0
	_orbit_slider.step = 1.0
	_orbit_slider.value = 180.0
	_orbit_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_orbit_slider.value_changed.connect(func(v: float):
		emit_signal("orbit_angle_set", v)
	)
	ob_hb.add_child(ob_lbl)
	ob_hb.add_child(_orbit_slider)
	_orbit_bar.add_child(ob_hb)
	_drive_hud.add_child(_orbit_bar)

	# --- TOP-RIGHT: Time + Rain + CAM/360° + Compass + SFX + RST + Pause ---
	var top_r := HBoxContainer.new()
	top_r.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	top_r.offset_left = -580
	top_r.offset_right = -14
	top_r.offset_top = 14
	top_r.offset_bottom = 52
	top_r.alignment = BoxContainer.ALIGNMENT_END
	top_r.add_theme_constant_override("separation", 8)
	_drive_hud.add_child(top_r)

	_time_btn = _make_icon_btn("DAY", 74)
	_time_btn.pressed.connect(func():
		_play_click()
		emit_signal("time_cycle_requested")
	)
	top_r.add_child(_time_btn)

	_rain_btn = _make_icon_btn("CLEAR", 72)
	_rain_btn.pressed.connect(func():
		_play_click()
		emit_signal("rain_toggle_requested")
	)
	top_r.add_child(_rain_btn)

	_cam_btn = _make_icon_btn("CAM: CHASE", 108)
	_cam_btn.pressed.connect(func():
		_play_click()
		emit_signal("camera_cycle_requested")
	)
	top_r.add_child(_cam_btn)

	_compass_label = Label.new()
	_compass_label.text = "N"
	_compass_label.custom_minimum_size = Vector2(36, 36)
	_compass_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_compass_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if _font_bold: _compass_label.add_theme_font_override("font", _font_bold)
	_compass_label.add_theme_font_size_override("font_size", 13)
	_compass_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.28))
	_compass_label.add_theme_stylebox_override("normal", _make_pill_style(Color(0.05, 0.08, 0.14, 0.62), Color(1.0, 1.0, 1.0, 0.28), 1, 10))
	top_r.add_child(_compass_label)

	_mute_btn = _make_icon_btn("SFX", 44)
	_mute_btn.pressed.connect(func():
		_play_click()
		if settings:
			settings.set_muted(not settings.muted)
			_mute_btn.text = "OFF" if settings.muted else "SFX"
			emit_signal("mute_toggled", settings.muted)
	)
	top_r.add_child(_mute_btn)

	var restart_btn := _make_icon_btn("RST", 44)
	restart_btn.pressed.connect(func():
		_play_click()
		_set_paused(false)
		emit_signal("restart_requested")
	)
	top_r.add_child(restart_btn)

	var pause_btn := _make_icon_btn("II", 42)
	pause_btn.pressed.connect(func():
		_play_click()
		_set_paused(not _pause_overlay.visible)
	)
	top_r.add_child(pause_btn)

	# --- Active drift score & popup ---
	_active_drift_label = Label.new()
	_active_drift_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_active_drift_label.offset_top = 98
	_active_drift_label.offset_bottom = 138
	_active_drift_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_active_drift_label.add_theme_font_size_override("font_size", 28)
	_active_drift_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.25))
	_active_drift_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_active_drift_label.add_theme_constant_override("shadow_offset_y", 2)
	_drive_hud.add_child(_active_drift_label)

	_popup_label = Label.new()
	_popup_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_popup_label.offset_top = 134
	_popup_label.offset_bottom = 166
	_popup_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_popup_label.add_theme_font_size_override("font_size", 18)
	_popup_label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.65))
	_popup_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_popup_label.add_theme_constant_override("shadow_offset_y", 2)
	_drive_hud.add_child(_popup_label)

	# --- BOTTOM-LEFT: Score + Lap + Timer ---
	var score_box := VBoxContainer.new()
	score_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	score_box.offset_left = 20
	score_box.offset_right = 270
	score_box.offset_top = -208
	score_box.offset_bottom = -144
	score_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drive_hud.add_child(score_box)

	_score_label = Label.new()
	_score_label.text = "0 PTS"
	_score_label.add_theme_font_size_override("font_size", 26)
	_score_label.add_theme_color_override("font_color", Color(1, 1, 1))
	_score_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_score_label.add_theme_constant_override("shadow_offset_y", 2)
	score_box.add_child(_score_label)

	var sub_hb := HBoxContainer.new()
	sub_hb.add_theme_constant_override("separation", 10)
	_lap_label = Label.new(); _lap_label.text = "LAP 1"
	_lap_label.add_theme_font_size_override("font_size", 12)
	_lap_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.22))
	_timer_label = Label.new(); _timer_label.text = "0:00.00"
	_timer_label.add_theme_font_size_override("font_size", 12)
	_drift_dist_label = Label.new(); _drift_dist_label.text = ""
	_drift_dist_label.add_theme_font_size_override("font_size", 12)
	_drift_dist_label.add_theme_color_override("font_color", Color(0.95, 0.86, 0.55))
	sub_hb.add_child(_lap_label); sub_hb.add_child(_timer_label); sub_hb.add_child(_drift_dist_label)
	score_box.add_child(sub_hb)

	# --- BOTTOM-RIGHT: Modern Tachometer Dial cleanly above pedals ---
	_tacho = TachometerDial.new()
	_tacho.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_tacho.offset_left = -168; _tacho.offset_right = -14
	_tacho.offset_top = -352; _tacho.offset_bottom = -198
	_tacho.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drive_hud.add_child(_tacho)

	# --- Realistic Mobile Controls: Ergonomic Steering Arrows (Left) + Sculpted Gas & Brake Pedals (Right) ---
	var arr_l := ArrowPadControl.new()
	arr_l.is_right = false
	arr_l.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	arr_l.offset_left = 24; arr_l.offset_right = 140
	arr_l.offset_top = -134; arr_l.offset_bottom = -22
	arr_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_btn_left = arr_l

	var arr_r := ArrowPadControl.new()
	arr_r.is_right = true
	arr_r.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	arr_r.offset_left = 156; arr_r.offset_right = 272
	arr_r.offset_top = -134; arr_r.offset_bottom = -22
	arr_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_btn_right = arr_r

	# Tall sculpted metallic/rubber ACCELERATOR (Gas) Pedal
	var p_gas := PedalControl.new()
	p_gas.is_brake = false
	p_gas.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	p_gas.offset_left = -114; p_gas.offset_right = -24
	p_gas.offset_top = -192; p_gas.offset_bottom = -20
	p_gas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_btn_gas = p_gas

	# Smaller wider sculpted BRAKE Pedal right next to Gas
	var p_brk := PedalControl.new()
	p_brk.is_brake = true
	p_brk.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	p_brk.offset_left = -228; p_brk.offset_right = -132
	p_brk.offset_top = -124; p_brk.offset_bottom = -20
	p_brk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_btn_brake = p_brk

	# Sleek compact DRIFT/Handbrake pill tucked neatly above Brake pedal
	_btn_hb = _make_touch_pad("DRIFT", Vector2(-228, -192), Vector2(96, 56), Control.PRESET_BOTTOM_RIGHT, Color(0.82, 0.48, 0.06, 0.78))

	for b in [_btn_left, _btn_right, _btn_hb, _btn_brake, _btn_gas]:
		_drive_hud.add_child(b)

	# --- PAUSE & SETTINGS OVERLAYS ---
	_pause_overlay = _build_pause_menu()
	_pause_overlay.visible = false
	root.add_child(_pause_overlay)

	_settings_overlay = _build_settings_menu()
	_settings_overlay.visible = false
	root.add_child(_settings_overlay)

func _build_pause_menu() -> Control:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.04, 0.06, 0.10, 0.68)
	var center := CenterContainer.new(); center.set_anchors_preset(Control.PRESET_FULL_RECT); bg.add_child(center)
	var card := PanelContainer.new(); card.custom_minimum_size = Vector2(320, 320)
	card.add_theme_stylebox_override("panel", _make_pill_style(Color(0.08, 0.11, 0.18, 0.94), Color(1.0, 0.80, 0.18, 0.92), 2, 12))
	center.add_child(card)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 10); card.add_child(vb)

	var hdr := Label.new(); hdr.text = "PAUSED"; hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_size_override("font_size", 24); hdr.add_theme_color_override("font_color", Color(1.0, 0.86, 0.25))
	vb.add_child(hdr)

	var resume_b := _make_menu_btn("RESUME")
	resume_b.pressed.connect(func(): _play_click(); _set_paused(false))
	var settings_b := _make_menu_btn("SETTINGS")
	settings_b.pressed.connect(func(): _play_click(); _pause_overlay.visible = false; _settings_overlay.visible = true; _sync_settings_ui())
	var clean_b := _make_menu_btn("WASH CAR (CLEAN DIRT)")
	clean_b.pressed.connect(func(): _play_click(); emit_signal("clean_car_requested"); _set_paused(false))
	var restart_b := _make_menu_btn("RESTART")
	restart_b.pressed.connect(func(): _play_click(); _set_paused(false); emit_signal("restart_requested"))
	var menu_b := _make_menu_btn("MAIN MENU")
	menu_b.pressed.connect(func(): _play_click(); _set_paused(false); show_title_screen(); emit_signal("restart_requested"))

	for btn in [resume_b, settings_b, clean_b, restart_b, menu_b]:
		vb.add_child(btn)
	return bg

func _build_settings_menu() -> Control:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.04, 0.06, 0.10, 0.72)
	var center := CenterContainer.new(); center.set_anchors_preset(Control.PRESET_FULL_RECT); bg.add_child(center)
	var card := PanelContainer.new(); card.custom_minimum_size = Vector2(460, 360)
	card.add_theme_stylebox_override("panel", _make_pill_style(Color(0.08, 0.11, 0.18, 0.94), Color(1.0, 0.80, 0.18, 0.92), 2, 12))
	center.add_child(card)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 12); card.add_child(vb)

	var hdr := Label.new(); hdr.text = "SETTINGS"; hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_size_override("font_size", 24); hdr.add_theme_color_override("font_color", Color(1.0, 0.86, 0.25))
	vb.add_child(hdr)

	var q_lbl := Label.new(); q_lbl.text = "Graphics Quality (High = Reflections + Soft Shadows)"; q_lbl.add_theme_font_size_override("font_size", 13)
	vb.add_child(q_lbl)
	var q_hb := HBoxContainer.new(); q_hb.add_theme_constant_override("separation", 10)
	for pair in [["LOW", 0], ["MEDIUM", 1], ["HIGH", 2]]:
		var b := _make_menu_btn(pair[0]); b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var qv: int = pair[1]
		b.pressed.connect(func(): _play_click(); emit_signal("quality_selected", qv))
		q_hb.add_child(b)
	vb.add_child(q_hb)

	var cd_hb := HBoxContainer.new()
	var cd_lbl := Label.new(); cd_lbl.text = "Camera Distance (Lower = Closer)"; cd_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dist_val_label = Label.new(); _dist_val_label.text = "4.25 m"
	cd_hb.add_child(cd_lbl); cd_hb.add_child(_dist_val_label); vb.add_child(cd_hb)

	_dist_slider = HSlider.new()
	_dist_slider.min_value = 3.55; _dist_slider.max_value = 6.8; _dist_slider.step = 0.05; _dist_slider.value = 4.25
	_dist_slider.value_changed.connect(func(v: float):
		_dist_val_label.text = "%.2f m" % v
		emit_signal("camera_distance_changed", v)
	)
	vb.add_child(_dist_slider)

	var p_lbl := Label.new(); p_lbl.text = "Car Paint Color"; p_lbl.add_theme_font_size_override("font_size", 13)
	vb.add_child(p_lbl)
	var p_hb := HBoxContainer.new(); p_hb.add_theme_constant_override("separation", 8)
	for i in range(GraphicsSettings.PAINT_OPTIONS.size()):
		var opt: Dictionary = GraphicsSettings.PAINT_OPTIONS[i]
		var pb := _make_menu_btn(opt["name"]); pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.add_theme_color_override("font_color", (opt["color"] as Color).lightened(0.32))
		var idx := i
		pb.pressed.connect(func(): _play_click(); emit_signal("paint_selected", idx))
		p_hb.add_child(pb)
	vb.add_child(p_hb)

	var back_b := _make_menu_btn("DONE")
	back_b.pressed.connect(func():
		_play_click()
		_settings_overlay.visible = false
		if not in_title: _pause_overlay.visible = true
	)
	vb.add_child(back_b)
	return bg

func update_camera_label(txt: String) -> void:
	if _cam_btn: _cam_btn.text = "CAM: " + txt
	if _orbit_bar: _orbit_bar.visible = (not in_title and txt == "360°")

func _sync_settings_ui() -> void:
	if settings == null: return
	if _dist_slider: _dist_slider.value = settings.camera_distance
	if _dist_val_label: _dist_val_label.text = "%.2f m" % settings.camera_distance
	if _mute_btn: _mute_btn.text = "OFF" if settings.muted else "SFX"

func _set_paused(p: bool) -> void:
	if in_title: return
	_pause_overlay.visible = p
	_settings_overlay.visible = false
	get_tree().paused = p
	if p:
		_touch_map.clear()
		_recompute_touch_inputs()
	emit_signal("pause_toggled", p)

func _make_pill_style(bg: Color, border: Color, bw: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg; sb.border_color = border
	sb.border_width_left = bw; sb.border_width_right = bw
	if radius > 0:
		sb.border_width_top = bw; sb.border_width_bottom = bw
		sb.corner_radius_top_left = radius; sb.corner_radius_top_right = radius
		sb.corner_radius_bottom_left = radius; sb.corner_radius_bottom_right = radius
	sb.content_margin_left = 10; sb.content_margin_right = 10
	sb.content_margin_top = 5; sb.content_margin_bottom = 5
	return sb

func _make_icon_btn(txt: String, w: float) -> Button:
	var b := Button.new()
	b.text = txt; b.custom_minimum_size = Vector2(w, 36); b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 12)
	b.add_theme_stylebox_override("normal", _make_pill_style(Color(0.06, 0.09, 0.14, 0.72), Color(1, 1, 1, 0.45), 1, 8))
	b.add_theme_stylebox_override("hover", _make_pill_style(Color(0.14, 0.19, 0.28, 0.88), Color(1.0, 0.84, 0.22, 0.9), 2, 8))
	b.add_theme_stylebox_override("pressed", _make_pill_style(Color(0.24, 0.28, 0.36, 0.96), Color(1.0, 0.84, 0.22, 1.0), 2, 8))
	return b

func _make_menu_btn(txt: String) -> Button:
	var b := Button.new()
	b.text = txt; b.custom_minimum_size = Vector2(0, 42); b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 14)
	b.add_theme_stylebox_override("normal", _make_pill_style(Color(0.14, 0.20, 0.30, 0.88), Color(0.75, 0.82, 0.92, 0.5), 1, 8))
	b.add_theme_stylebox_override("hover", _make_pill_style(Color(0.20, 0.28, 0.42, 0.96), Color(1.0, 0.84, 0.22, 0.95), 2, 8))
	b.add_theme_stylebox_override("pressed", _make_pill_style(Color(0.28, 0.36, 0.50, 1.0), Color(1.0, 0.88, 0.32, 1.0), 2, 8))
	return b

func _make_touch_pad(txt: String, offset_pos: Vector2, sz: Vector2, anchor_preset: int, bg_col: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.set_anchors_preset(anchor_preset)
	p.offset_left = offset_pos.x; p.offset_top = offset_pos.y
	p.offset_right = offset_pos.x + sz.x; p.offset_bottom = offset_pos.y + sz.y
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", _make_pill_style(bg_col, Color(1, 1, 1, 0.58), 2, 18))
	var lbl := Label.new()
	lbl.text = txt; lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 22 if sz.x >= 94 and txt.length() == 1 else 16)
	lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.96)); lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(lbl)
	return p

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if in_title:
			if event.keycode == KEY_ENTER or event.keycode == KEY_SPACE:
				start_gameplay()
			return
		if event.keycode == KEY_ESCAPE or event.keycode == KEY_P:
			if _settings_overlay.visible: _settings_overlay.visible = false; _pause_overlay.visible = true
			else: _set_paused(not _pause_overlay.visible)
			return
		if event.keycode == KEY_R and not _pause_overlay.visible and not _settings_overlay.visible:
			emit_signal("restart_requested")
			return
		if event.keycode == KEY_C and not _pause_overlay.visible and not _settings_overlay.visible:
			emit_signal("camera_cycle_requested")
			return

	if in_title or _pause_overlay.visible or _settings_overlay.visible:
		return

	# Desktop mouse drag for 360° orbit inspection
	if chase_camera and chase_camera.mode == ChaseCamera.Mode.ORBIT_360:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			_mouse_orbiting = event.pressed and event.position.y > 105.0 and event.position.y < get_viewport().get_visible_rect().size.y - 135.0
		elif event is InputEventMouseMotion and _mouse_orbiting:
			emit_signal("orbit_drag", -event.relative.x * 0.35, event.relative.y * 0.25)

	if event is InputEventScreenTouch:
		var te := event as InputEventScreenTouch
		if te.pressed:
			var hit := _hit_test_pad(te.position)
			if hit != "":
				_touch_map[te.index] = hit
			elif chase_camera and chase_camera.mode == ChaseCamera.Mode.ORBIT_360 and te.position.y > 100.0:
				_touch_map[te.index] = "_orbit"
		else:
			_touch_map.erase(te.index)
		_recompute_touch_inputs()
	elif event is InputEventScreenDrag:
		var de := event as InputEventScreenDrag
		if _touch_map.get(de.index, "") == "_orbit":
			emit_signal("orbit_drag", -de.relative.x * 0.42, de.relative.y * 0.28)
			return
		var hit := _hit_test_pad(de.position)
		if hit != "":
			_touch_map[de.index] = hit
		elif _touch_map.has(de.index):
			var prev: String = _touch_map[de.index]
			if prev == "left" or prev == "right":
				_touch_map.erase(de.index)
		_recompute_touch_inputs()

func _hit_test_pad(pos: Vector2) -> String:
	var pads := {"left": _btn_left, "right": _btn_right, "gas": _btn_gas, "brake": _btn_brake, "handbrake": _btn_hb}
	for k in pads.keys():
		var ctrl: Control = pads[k]
		if ctrl and ctrl.get_global_rect().grow(12.0).has_point(pos):
			return k
	return ""

func _recompute_touch_inputs() -> void:
	for k in _active_state.keys():
		_active_state[k] = false
	for v in _touch_map.values():
		if _active_state.has(v):
			_active_state[v] = true
	if car != null:
		car.input_steer = (1.0 if _active_state["left"] else 0.0) - (1.0 if _active_state["right"] else 0.0)
		car.input_throttle = 1.0 if _active_state["gas"] else 0.0
		car.input_brake = 1.0 if _active_state["brake"] else 0.0
		car.input_handbrake = bool(_active_state["handbrake"])
	_update_pad_visual(_btn_left, _active_state["left"])
	_update_pad_visual(_btn_right, _active_state["right"])
	_update_pad_visual(_btn_gas, _active_state["gas"])
	_update_pad_visual(_btn_brake, _active_state["brake"])
	_update_pad_visual(_btn_hb, _active_state["handbrake"])

func _update_pad_visual(ctrl: Control, pressed: bool) -> void:
	if ctrl == null:
		return
	if ctrl.has_method("set_pressed_visual"):
		ctrl.call("set_pressed_visual", pressed)
	else:
		ctrl.modulate = Color(1.25, 1.25, 1.25, 1.0) if pressed else Color(1.0, 1.0, 1.0, 0.88)
		ctrl.scale = Vector2(0.95, 0.95) if pressed else Vector2.ONE

func update_env_labels(time_name: String, rain_on: bool) -> void:
	if _time_btn: _time_btn.text = time_name
	if _rain_btn: _rain_btn.text = "RAIN" if rain_on else "CLEAR"

func _on_drift_banked(amount: int, mult: int) -> void:
	_popup_label.text = "+%s PTS  (x%d)" % [_fmt_int(amount), mult]
	_popup_label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.65))
	_popup_timer = 1.65

func _on_drift_lost() -> void:
	_popup_label.text = "WALL HIT! DRIFT LOST"
	_popup_label.add_theme_color_override("font_color", Color(1.0, 0.36, 0.32))
	_popup_timer = 1.25

func _on_lap_completed(t: float, lnum: int) -> void:
	_popup_label.text = "LAP %d: %s" % [lnum, _fmt_time(t)]
	_popup_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.28))
	_popup_timer = 2.2

func _process(delta: float) -> void:
	if in_title:
		_title_anim_t += delta
		if _play_btn:
			var fade := clampf((_title_anim_t - 0.15) / 0.85, 0.0, 1.0)
			var pulse := 1.0 + 0.045 * sin(_title_anim_t * 3.2)
			_play_btn.modulate.a = fade
			_play_btn.scale = Vector2.ONE * (lerpf(0.86, 1.0, fade) * pulse)
		return
	if _popup_timer > 0.0:
		_popup_timer -= delta
		if _popup_timer <= 0.0:
			_popup_label.text = ""
	if _fps_label:
		_fps_label.text = "FPS %d" % Engine.get_frames_per_second()
	if car == null:
		return
	_tacho.set_values(car.get_speed_kmh(), car.rpm_norm, car.gear, car.boost_charge)
	_score_label.text = "%s PTS" % _fmt_int(car.total_score)
	_lap_label.text = "LAP %d" % car.lap_number
	_timer_label.text = _fmt_time(car.lap_time)
	if car.current_drift_score > 15.0:
		_active_drift_label.text = "%s  x%d" % [_fmt_int(int(car.current_drift_score)), car.drift_multiplier]
		_drift_dist_label.text = "%d m drift" % int(car.drift_distance_m)
	else:
		_active_drift_label.text = ""
		_drift_dist_label.text = ""
	var dirs := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	_compass_label.text = dirs[int(round(fposmod(car.get_heading_deg(), 360.0) / 45.0)) % 8]
	if _minimap and track_builder:
		_minimap.call("update_state", track_builder.samples, car.global_position)

func _fmt_int(v: int) -> String:
	var s := str(v); var out := ""; var cnt := 0
	for i in range(s.length() - 1, -1, -1):
		if cnt > 0 and cnt % 3 == 0: out = "," + out
		out = s[i] + out; cnt += 1
	return out

func _fmt_time(t: float) -> String:
	return "%d:%02d.%02d" % [int(t) / 60, int(t) % 60, int(fmod(t, 1.0) * 100.0)]


class PedalControl extends Control:
	var is_brake: bool = false
	var _pressed: bool = false

	func set_pressed_visual(p: bool) -> void:
		if _pressed != p:
			_pressed = p
			queue_redraw()

	func _draw() -> void:
		var w := size.x; var h := size.y
		var press_y := 6.0 if _pressed else 0.0
		var body_rect := Rect2(4.0, 4.0 + press_y, w - 8.0, h - 10.0 - press_y * 0.5)
		# Dark carbon/rubber pedal housing
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.11, 0.13, 0.16, 0.90) if not _pressed else (Color(0.28, 0.09, 0.09, 0.96) if is_brake else Color(0.08, 0.24, 0.15, 0.96))
		sb.border_color = (Color(0.95, 0.28, 0.24, 0.92) if is_brake else Color(0.26, 0.92, 0.52, 0.92)) if _pressed else Color(0.76, 0.80, 0.86, 0.52)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(12 if is_brake else 10)
		sb.shadow_color = Color(0, 0, 0, 0.55)
		sb.shadow_size = 4 if not _pressed else 1
		sb.shadow_offset = Vector2(0, 4 if not _pressed else 1)
		draw_style_box(sb, body_rect)

		# Brushed aluminum outer plate highlight
		var plate := body_rect.grow(-7.0)
		draw_rect(plate, Color(0.24, 0.27, 0.32, 0.72), true)
		# Realistic rubber grip ribs across pedal!
		var rib_cnt := 4 if is_brake else 7
		for i in range(rib_cnt):
			var t := float(i + 1) / float(rib_cnt + 1)
			var ry := plate.position.y + plate.size.y * t
			draw_line(Vector2(plate.position.x + 6, ry), Vector2(plate.end.x - 6, ry), Color(0.05, 0.06, 0.08, 0.92), 6.0 if is_brake else 5.0)
			draw_line(Vector2(plate.position.x + 6, ry - 2.5), Vector2(plate.end.x - 6, ry - 2.5), Color(0.72, 0.76, 0.82, 0.34), 1.5)


class ArrowPadControl extends Control:
	var is_right: bool = false
	var _pressed: bool = false

	func set_pressed_visual(p: bool) -> void:
		if _pressed != p:
			_pressed = p
			queue_redraw()

	func _draw() -> void:
		var w := size.x; var h := size.y
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.14, 0.22, 0.34, 0.84) if _pressed else Color(0.05, 0.08, 0.14, 0.58)
		sb.border_color = Color(1.0, 0.86, 0.28, 0.96) if _pressed else Color(1.0, 1.0, 1.0, 0.38)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(20)
		draw_style_box(sb, Rect2(Vector2.ZERO, size))
		# Crisp sculpted chevron arrow
		var cx := w * 0.5; var cy := h * 0.5
		var d := 1.0 if is_right else -1.0
		var col := Color(1.0, 0.92, 0.52, 1.0) if _pressed else Color(0.96, 0.98, 1.0, 0.94)
		var pts := PackedVector2Array([
			Vector2(cx - d * 14.0, cy - 26.0),
			Vector2(cx + d * 16.0, cy),
			Vector2(cx - d * 14.0, cy + 26.0),
		])
		draw_polyline(pts, col, 6.5, true)


class MinimapControl extends Control:
	var _pts: PackedVector2Array = PackedVector2Array()
	var _car_pt: Vector2 = Vector2.ZERO
	var _ready_pts: bool = false

	func update_state(samples: Array, car_pos: Vector3) -> void:
		if not _ready_pts and not samples.is_empty():
			var mn := Vector2(1e9, 1e9); var mx := Vector2(-1e9, -1e9)
			for s in samples:
				var p: Vector3 = s["pos"]
				mn.x = minf(mn.x, p.x); mn.y = minf(mn.y, p.z)
				mx.x = maxf(mx.x, p.x); mx.y = maxf(mx.y, p.z)
			var sz := mx - mn
			var scale := 78.0 / maxf(sz.x, sz.y)
			var ctr := (mn + mx) * 0.5
			for i in range(0, samples.size(), 4):
				var p: Vector3 = samples[i]["pos"]
				_pts.append(Vector2(52.0, 52.0) + (Vector2(p.x, p.z) - ctr) * scale)
			set_meta("ctr", ctr)
			set_meta("scale", scale)
			_ready_pts = true
		if _ready_pts:
			var ctr: Vector2 = get_meta("ctr")
			var sc: float = get_meta("scale")
			_car_pt = Vector2(52.0, 52.0) + (Vector2(car_pos.x, car_pos.z) - ctr) * sc
		queue_redraw()

	func _draw() -> void:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.04, 0.07, 0.12, 0.62)
		sb.border_color = Color(1, 1, 1, 0.25)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(14)
		draw_style_box(sb, Rect2(Vector2.ZERO, size))
		if _pts.size() > 2:
			draw_polyline(_pts, Color(0.86, 0.90, 0.96, 0.85), 2.8, true)
			draw_line(_pts[_pts.size() - 1], _pts[0], Color(0.86, 0.90, 0.96, 0.85), 2.8, true)
			draw_circle(_car_pt, 4.5, Color(1.0, 0.82, 0.18, 1.0))
