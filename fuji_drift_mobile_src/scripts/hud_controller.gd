extends CanvasLayer
class_name HUDController

signal pause_toggled(paused: bool)
signal restart_requested
signal quality_selected(q: int)
signal camera_distance_changed(d: float)
signal paint_selected(idx: int)
signal mute_toggled(muted: bool)

var car: CarController = null
var settings: GraphicsSettings = null

# Multi-touch tracking (index -> control name)
var _touch_map: Dictionary = {}
var _btn_rects: Dictionary = {} # name -> Rect2 in viewport coordinates
var _active_state: Dictionary = {
	"left": false,
	"right": false,
	"gas": false,
	"brake": false,
	"handbrake": false,
}

# UI references
var _tacho: TachometerDial
var _score_label: Label
var _lap_label: Label
var _timer_label: Label
var _drift_dist_label: Label
var _active_drift_label: Label
var _popup_label: Label
var _popup_timer: float = 0.0
var _compass_label: Label
var _pause_btn: Button
var _mute_btn: Button

var _pause_overlay: Control
var _settings_overlay: Control
var _dist_slider: HSlider
var _dist_val_label: Label
var _fps_label: Label

var _btn_left: Control
var _btn_right: Control
var _btn_gas: Control
var _btn_brake: Control
var _btn_hb: Control
var _touch_layer: Control
var _click_player: AudioStreamPlayer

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

func bind(c: CarController, s: GraphicsSettings) -> void:
	car = c
	settings = s
	if car:
		car.drift_banked.connect(_on_drift_banked)
		car.drift_lost.connect(_on_drift_lost)
		car.lap_completed.connect(_on_lap_completed)
	if settings:
		_sync_settings_ui()

func _build_hud() -> void:
	# Root container filling landscape screen
	var root := Control.new()
	root.name = "HUDRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# --- TOP-LEFT: Event Badge (matches Fuji Drift screenshot!) ---
	var badge := PanelContainer.new()
	badge.position = Vector2(20, 14)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_theme_stylebox_override("panel", _make_pill_style(Color(0.05, 0.08, 0.14, 0.62), Color(1.0, 0.80, 0.18, 0.85), 2, 0))
	var b_vb := VBoxContainer.new()
	b_vb.add_theme_constant_override("separation", 1)
	var title_l := Label.new()
	title_l.text = "FUJI DRIFT"
	title_l.add_theme_font_size_override("font_size", 15)
	title_l.add_theme_color_override("font_color", Color(1.0, 0.85, 0.25))
	var car_l := Label.new()
	car_l.text = "Porsche 911 GT3"
	car_l.add_theme_font_size_override("font_size", 11)
	car_l.add_theme_color_override("font_color", Color(0.92, 0.95, 0.99, 0.9))
	b_vb.add_child(title_l)
	b_vb.add_child(car_l)
	badge.add_child(b_vb)
	root.add_child(badge)

	_fps_label = Label.new()
	_fps_label.position = Vector2(24, 62)
	_fps_label.text = "FPS --"
	_fps_label.add_theme_font_size_override("font_size", 11)
	_fps_label.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0, 0.72))
	_fps_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	_fps_label.add_theme_constant_override("shadow_offset_y", 1)
	root.add_child(_fps_label)

	# --- TOP-RIGHT: Compact compass + Mute + Restart + Pause ---
	var top_r := HBoxContainer.new()
	top_r.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	top_r.offset_left = -260
	top_r.offset_right = -16
	top_r.offset_top = 12
	top_r.offset_bottom = 52
	top_r.alignment = BoxContainer.ALIGNMENT_END
	top_r.add_theme_constant_override("separation", 8)
	root.add_child(top_r)

	_compass_label = Label.new()
	_compass_label.text = "N"
	_compass_label.custom_minimum_size = Vector2(36, 36)
	_compass_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_compass_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_compass_label.add_theme_font_size_override("font_size", 14)
	_compass_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.25))
	top_r.add_child(_compass_label)

	_mute_btn = _make_icon_btn("SFX", 48)
	_mute_btn.pressed.connect(func():
		_play_click()
		if settings:
			settings.set_muted(not settings.muted)
			_mute_btn.text = "OFF" if settings.muted else "SFX"
			emit_signal("mute_toggled", settings.muted)
	)
	top_r.add_child(_mute_btn)

	var restart_btn := _make_icon_btn("RST", 48)
	restart_btn.pressed.connect(func():
		_play_click()
		_set_paused(false)
		emit_signal("restart_requested")
	)
	top_r.add_child(restart_btn)

	_pause_btn = _make_icon_btn("II", 46)
	_pause_btn.pressed.connect(func():
		_play_click()
		_set_paused(not _pause_overlay.visible)
	)
	top_r.add_child(_pause_btn)

	# --- TOP-CENTER: Active live drift score banner & banked popup ---
	_active_drift_label = Label.new()
	_active_drift_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_active_drift_label.offset_top = 48
	_active_drift_label.offset_bottom = 90
	_active_drift_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_active_drift_label.add_theme_font_size_override("font_size", 28)
	_active_drift_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.25))
	_active_drift_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_active_drift_label.add_theme_constant_override("shadow_offset_y", 2)
	_active_drift_label.text = ""
	root.add_child(_active_drift_label)

	_popup_label = Label.new()
	_popup_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_popup_label.offset_top = 86
	_popup_label.offset_bottom = 118
	_popup_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_popup_label.add_theme_font_size_override("font_size", 18)
	_popup_label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.65))
	_popup_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_popup_label.add_theme_constant_override("shadow_offset_y", 2)
	_popup_label.text = ""
	root.add_child(_popup_label)

	# --- BOTTOM-LEFT: Score + Lap + Timer (positioned cleanly above steering controls!) ---
	var score_box := VBoxContainer.new()
	score_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	score_box.offset_left = 20
	score_box.offset_right = 270
	score_box.offset_top = -188
	score_box.offset_bottom = -126
	score_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(score_box)

	_score_label = Label.new()
	_score_label.text = "0 PTS"
	_score_label.add_theme_font_size_override("font_size", 28)
	_score_label.add_theme_color_override("font_color", Color(1, 1, 1))
	_score_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_score_label.add_theme_constant_override("shadow_offset_y", 2)
	score_box.add_child(_score_label)

	var sub_hb := HBoxContainer.new()
	sub_hb.add_theme_constant_override("separation", 10)
	_lap_label = Label.new()
	_lap_label.text = "LAP 1"
	_lap_label.add_theme_font_size_override("font_size", 12)
	_lap_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.22))
	_lap_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_timer_label = Label.new()
	_timer_label.text = "0:00.00"
	_timer_label.add_theme_font_size_override("font_size", 12)
	_timer_label.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98))
	_timer_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_drift_dist_label = Label.new()
	_drift_dist_label.text = ""
	_drift_dist_label.add_theme_font_size_override("font_size", 12)
	_drift_dist_label.add_theme_color_override("font_color", Color(0.95, 0.86, 0.55))
	_drift_dist_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	sub_hb.add_child(_lap_label)
	sub_hb.add_child(_timer_label)
	sub_hb.add_child(_drift_dist_label)
	score_box.add_child(sub_hb)

	# --- BOTTOM-RIGHT: Tachometer Dial (matches Fuji Drift screenshot!) ---
	_tacho = TachometerDial.new()
	_tacho.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_tacho.offset_left = -182
	_tacho.offset_right = -18
	_tacho.offset_top = -298
	_tacho.offset_bottom = -134
	_tacho.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_tacho)

	# --- MULTI-TOUCH DRIVING CONTROLS LAYER (Android landscape) ---
	_touch_layer = Control.new()
	_touch_layer.name = "TouchControls"
	_touch_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_touch_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_touch_layer)

	_btn_left = _make_touch_pad("<", Vector2(20, -118), Vector2(96, 96), Control.PRESET_BOTTOM_LEFT, Color(0.08, 0.12, 0.18, 0.56))
	_btn_right = _make_touch_pad(">", Vector2(130, -118), Vector2(96, 96), Control.PRESET_BOTTOM_LEFT, Color(0.08, 0.12, 0.18, 0.56))

	_btn_hb = _make_touch_pad("DRIFT", Vector2(-318, -104), Vector2(86, 82), Control.PRESET_BOTTOM_RIGHT, Color(0.58, 0.34, 0.05, 0.62))
	_btn_brake = _make_touch_pad("BRK", Vector2(-220, -110), Vector2(88, 88), Control.PRESET_BOTTOM_RIGHT, Color(0.56, 0.10, 0.10, 0.62))
	_btn_gas = _make_touch_pad("GAS", Vector2(-118, -124), Vector2(100, 102), Control.PRESET_BOTTOM_RIGHT, Color(0.10, 0.44, 0.22, 0.66))

	_touch_layer.add_child(_btn_left)
	_touch_layer.add_child(_btn_right)
	_touch_layer.add_child(_btn_hb)
	_touch_layer.add_child(_btn_brake)
	_touch_layer.add_child(_btn_gas)

	# --- PAUSE MENU OVERLAY ---
	_pause_overlay = _build_pause_menu()
	_pause_overlay.visible = false
	root.add_child(_pause_overlay)

	# --- SETTINGS MENU OVERLAY ---
	_settings_overlay = _build_settings_menu()
	_settings_overlay.visible = false
	root.add_child(_settings_overlay)

func _build_pause_menu() -> Control:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.04, 0.06, 0.10, 0.68)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(320, 290)
	card.add_theme_stylebox_override("panel", _make_pill_style(Color(0.08, 0.11, 0.18, 0.92), Color(1.0, 0.80, 0.18, 0.9), 2, 12))
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	var hdr := Label.new()
	hdr.text = "PAUSED"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_size_override("font_size", 26)
	hdr.add_theme_color_override("font_color", Color(1.0, 0.86, 0.25))
	vb.add_child(hdr)

	var resume_b := _make_menu_btn("RESUME")
	resume_b.pressed.connect(func():
		_play_click()
		_set_paused(false)
	)
	vb.add_child(resume_b)

	var settings_b := _make_menu_btn("SETTINGS")
	settings_b.pressed.connect(func():
		_play_click()
		_pause_overlay.visible = false
		_settings_overlay.visible = true
		_sync_settings_ui()
	)
	vb.add_child(settings_b)

	var restart_b := _make_menu_btn("RESTART")
	restart_b.pressed.connect(func():
		_play_click()
		_set_paused(false)
		emit_signal("restart_requested")
	)
	vb.add_child(restart_b)

	return bg

func _build_settings_menu() -> Control:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.04, 0.06, 0.10, 0.72)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(440, 360)
	card.add_theme_stylebox_override("panel", _make_pill_style(Color(0.08, 0.11, 0.18, 0.94), Color(1.0, 0.80, 0.18, 0.9), 2, 12))
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	var hdr := Label.new()
	hdr.text = "SETTINGS"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_size_override("font_size", 24)
	hdr.add_theme_color_override("font_color", Color(1.0, 0.86, 0.25))
	vb.add_child(hdr)

	# Graphics Quality
	var q_lbl := Label.new()
	q_lbl.text = "Graphics Quality (Android Target: 30+ FPS)"
	q_lbl.add_theme_font_size_override("font_size", 14)
	vb.add_child(q_lbl)

	var q_hb := HBoxContainer.new()
	q_hb.add_theme_constant_override("separation", 10)
	for pair in [["LOW", 0], ["MEDIUM", 1], ["HIGH", 2]]:
		var b := _make_menu_btn(pair[0])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var qv: int = pair[1]
		b.pressed.connect(func():
			_play_click()
			emit_signal("quality_selected", qv)
		)
		q_hb.add_child(b)
	vb.add_child(q_hb)

	# Camera Distance slider
	var cd_hb := HBoxContainer.new()
	var cd_lbl := Label.new()
	cd_lbl.text = "Camera Distance:"
	cd_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dist_val_label = Label.new()
	_dist_val_label.text = "5.15 m"
	cd_hb.add_child(cd_lbl)
	cd_hb.add_child(_dist_val_label)
	vb.add_child(cd_hb)

	_dist_slider = HSlider.new()
	_dist_slider.min_value = 4.1
	_dist_slider.max_value = 7.6
	_dist_slider.step = 0.1
	_dist_slider.value = 5.15
	_dist_slider.value_changed.connect(func(v: float):
		_dist_val_label.text = "%.2f m" % v
		emit_signal("camera_distance_changed", v)
	)
	vb.add_child(_dist_slider)

	# Car Paint Color selector
	var p_lbl := Label.new()
	p_lbl.text = "Car Paint Color"
	p_lbl.add_theme_font_size_override("font_size", 14)
	vb.add_child(p_lbl)

	var p_hb := HBoxContainer.new()
	p_hb.add_theme_constant_override("separation", 8)
	for i in range(GraphicsSettings.PAINT_OPTIONS.size()):
		var opt: Dictionary = GraphicsSettings.PAINT_OPTIONS[i]
		var pb := _make_menu_btn(opt["name"])
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var col: Color = opt["color"]
		pb.add_theme_color_override("font_color", col.lightened(0.3))
		var idx := i
		pb.pressed.connect(func():
			_play_click()
			emit_signal("paint_selected", idx)
		)
		p_hb.add_child(pb)
	vb.add_child(p_hb)

	var back_b := _make_menu_btn("DONE")
	back_b.pressed.connect(func():
		_play_click()
		_settings_overlay.visible = false
		_pause_overlay.visible = true
	)
	vb.add_child(back_b)

	return bg

func _sync_settings_ui() -> void:
	if settings == null:
		return
	if _dist_slider:
		_dist_slider.value = settings.camera_distance
	if _dist_val_label:
		_dist_val_label.text = "%.2f m" % settings.camera_distance
	if _mute_btn:
		_mute_btn.text = "OFF" if settings.muted else "SFX"

func _set_paused(p: bool) -> void:
	_pause_overlay.visible = p
	_settings_overlay.visible = false
	get_tree().paused = p
	if p:
		_touch_map.clear()
		_recompute_touch_inputs()
	emit_signal("pause_toggled", p)

func _make_pill_style(bg: Color, border: Color, bw: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = bw if bw > 0 else 0
	sb.border_width_top = 0
	sb.border_width_right = bw if bw > 0 else 0
	sb.border_width_bottom = 0
	if radius > 0:
		sb.border_width_top = bw
		sb.border_width_bottom = bw
		sb.corner_radius_top_left = radius
		sb.corner_radius_top_right = radius
		sb.corner_radius_bottom_left = radius
		sb.corner_radius_bottom_right = radius
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb

func _make_icon_btn(txt: String, w: float) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(w, 36)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_stylebox_override("normal", _make_pill_style(Color(0.06, 0.09, 0.14, 0.68), Color(1, 1, 1, 0.45), 1, 8))
	b.add_theme_stylebox_override("hover", _make_pill_style(Color(0.14, 0.19, 0.28, 0.85), Color(1.0, 0.84, 0.22, 0.9), 2, 8))
	b.add_theme_stylebox_override("pressed", _make_pill_style(Color(0.24, 0.28, 0.36, 0.95), Color(1.0, 0.84, 0.22, 1.0), 2, 8))
	return b

func _make_menu_btn(txt: String) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(0, 44)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_stylebox_override("normal", _make_pill_style(Color(0.14, 0.20, 0.30, 0.88), Color(0.75, 0.82, 0.92, 0.5), 1, 8))
	b.add_theme_stylebox_override("hover", _make_pill_style(Color(0.20, 0.28, 0.42, 0.96), Color(1.0, 0.84, 0.22, 0.95), 2, 8))
	b.add_theme_stylebox_override("pressed", _make_pill_style(Color(0.28, 0.36, 0.50, 1.0), Color(1.0, 0.88, 0.32, 1.0), 2, 8))
	return b

func _make_touch_pad(txt: String, offset_pos: Vector2, sz: Vector2, anchor_preset: int, bg_col: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.set_anchors_preset(anchor_preset)
	p.offset_left = offset_pos.x
	p.offset_top = offset_pos.y
	p.offset_right = offset_pos.x + sz.x
	p.offset_bottom = offset_pos.y + sz.y
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", _make_pill_style(bg_col, Color(1, 1, 1, 0.58), 2, 18))
	var lbl := Label.new()
	lbl.text = txt
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 22 if sz.x >= 94 and txt.length() == 1 else 16)
	lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.96))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(lbl)
	return p

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE or event.keycode == KEY_P:
			if _settings_overlay.visible:
				_settings_overlay.visible = false
				_pause_overlay.visible = true
			else:
				_set_paused(not _pause_overlay.visible)
			return
		if event.keycode == KEY_R and not _pause_overlay.visible and not _settings_overlay.visible:
			emit_signal("restart_requested")
			return

	if _pause_overlay.visible or _settings_overlay.visible:
		return

	# True smooth multi-touch handling (slide finger between Left/Right seamlessly!)
	if event is InputEventScreenTouch:
		var te := event as InputEventScreenTouch
		if te.pressed:
			var hit := _hit_test_pad(te.position)
			if hit != "":
				_touch_map[te.index] = hit
		else:
			_touch_map.erase(te.index)
		_recompute_touch_inputs()
	elif event is InputEventScreenDrag:
		var de := event as InputEventScreenDrag
		var hit := _hit_test_pad(de.position)
		if hit != "":
			_touch_map[de.index] = hit
		elif _touch_map.has(de.index):
			var prev: String = _touch_map[de.index]
			if prev == "left" or prev == "right":
				_touch_map.erase(de.index)
		_recompute_touch_inputs()

func _hit_test_pad(pos: Vector2) -> String:
	# Slightly expanded hit zones for forgiving thumb taps on phones!
	var pads := {
		"left": _btn_left,
		"right": _btn_right,
		"gas": _btn_gas,
		"brake": _btn_brake,
		"handbrake": _btn_hb,
	}
	for k in pads.keys():
		var ctrl: Control = pads[k]
		if ctrl == null:
			continue
		var r := ctrl.get_global_rect().grow(12.0)
		if r.has_point(pos):
			return k
	return ""

func _recompute_touch_inputs() -> void:
	for k in _active_state.keys():
		_active_state[k] = false
	for v in _touch_map.values():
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
	if ctrl:
		ctrl.modulate = Color(1.25, 1.25, 1.25, 1.0) if pressed else Color(1.0, 1.0, 1.0, 0.88)
		ctrl.scale = Vector2(0.95, 0.95) if pressed else Vector2.ONE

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

	var h := fposmod(car.get_heading_deg(), 360.0)
	var dirs := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	_compass_label.text = dirs[int(round(h / 45.0)) % 8]

func _fmt_int(v: int) -> String:
	var s := str(v)
	var out := ""
	var cnt := 0
	for i in range(s.length() - 1, -1, -1):
		if cnt > 0 and cnt % 3 == 0:
			out = "," + out
		out = s[i] + out
		cnt += 1
	return out

func _fmt_time(t: float) -> String:
	var mins := int(t) / 60
	var secs := int(t) % 60
	var cs := int(fmod(t, 1.0) * 100.0)
	return "%d:%02d.%02d" % [mins, secs, cs]
