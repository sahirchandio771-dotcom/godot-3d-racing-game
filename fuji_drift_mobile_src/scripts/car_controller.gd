extends Node3D
class_name CarController

signal drift_banked(amount: int, multiplier: int)
signal drift_lost
signal lap_completed(lap_time: float, lap_num: int)

@export var car_model_path: String = "res://assets/models/car/porsche_911_gt3.glb"

# Physics tuning (tuned for buttery mobile drifting + responsive Fuji touge feel)
const MAX_SPEED_MS := 53.0       # ~191 km/h
const MAX_REVERSE_MS := 14.0     # ~50 km/h
const ENGINE_ACCEL := 18.5
const BRAKE_DECEL := 31.0
const COAST_DRAG := 4.4
const STEER_SPEED := 5.8
const MAX_STEER_RAD := 0.56
const ROAD_HALF_CLEARANCE := 4.55 # road_half_width (5.8) minus half car width (1.0) minus tiny margin (0.25)

# Input state (driven by Android multi-touch HUD and/or keyboard)
var input_steer: float = 0.0
var input_throttle: float = 0.0
var input_brake: float = 0.0
var input_handbrake: bool = false

# External references
var track_builder: Node = null
var skid_marks: SkidMarks = null
var chase_camera: ChaseCamera = null

# State
var velocity_world: Vector3 = Vector3.ZERO
var heading_yaw: float = 0.0
var forward_speed: float = 0.0
var lateral_speed: float = 0.0
var steer_visual: float = 0.0
var drift_angle_rad: float = 0.0
var drifting: bool = false
var gear: String = "1"
var rpm_norm: float = 0.14
var boost_charge: float = 0.0

# Drift scoring
var total_score: int = 0
var current_drift_score: float = 0.0
var drift_multiplier: int = 1
var drift_combo_timer: float = 0.0
var drift_distance_m: float = 0.0
var best_drift_score: int = 0

# Lap timing
var lap_number: int = 1
var lap_time: float = 0.0
var best_lap_time: float = 0.0
var _last_progress: float = 0.0
var _checkpoint_reached: bool = false

# Visual nodes
var _body_pivot: Node3D
var _model_root: Node3D
var _paint_materials: Array[StandardMaterial3D] = []
var _brake_materials: Array[StandardMaterial3D] = []
var _front_wheel_steer_pivots: Array[Node3D] = []
var _wheel_spin_pivots: Array[Node3D] = []
var _wheel_radii: Array[float] = []
var _smoke_left: CPUParticles3D
var _smoke_right: CPUParticles3D
var _rear_left_local := Vector3(-0.77, 0.0, 1.21)
var _rear_right_local := Vector3(0.77, 0.0, 1.21)

var _body_roll: float = 0.0
var _body_pitch: float = 0.0
var _ground_normal := Vector3.UP
var _bump_cooldown: float = 0.0

# Audio
var _audio_idle: AudioStreamPlayer
var _audio_high: AudioStreamPlayer
var _audio_screech: AudioStreamPlayer
var _audio_cash: AudioStreamPlayer
var _muted: bool = false

func _ready() -> void:
	_body_pivot = Node3D.new()
	_body_pivot.name = "BodyPivot"
	add_child(_body_pivot)

	_load_car_model()
	_setup_smoke_particles()
	_setup_audio()

func _load_car_model() -> void:
	var packed: PackedScene = load(car_model_path) as PackedScene
	if packed == null:
		push_warning("Car model missing at " + car_model_path + " — building placeholder box.")
		var ph := MeshInstance3D.new()
		var bx := BoxMesh.new()
		bx.size = Vector3(1.96, 1.2, 4.4)
		ph.mesh = bx
		ph.position = Vector3(0, 0.65, 0)
		_body_pivot.add_child(ph)
		return

	_model_root = packed.instantiate() as Node3D
	_model_root.name = "PorscheGT3Model"
	# Inspect confirmed front is +Z, rear is -Z. Rotate 180 deg Y so front faces Godot -Z forward!
	_model_root.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	_body_pivot.add_child(_model_root)

	_polish_materials_recursive(_model_root)
	_setup_wheel_pivots()

func _polish_materials_recursive(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var nm_l := mi.name.to_lower()
		# Optimize Android shadow pass: disable shadows on tiny interior parts
		if nm_l.contains("int_") or nm_l.contains("seat") or nm_l.contains("dash") or nm_l.contains("dial") or nm_l.contains("belt") or nm_l.contains("carpet") or nm_l.contains("gauge") or nm_l.contains("stitch") or nm_l.contains("speaker") or nm_l.contains("carbon"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

		if mi.mesh:
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(s)
				if mat == null:
					continue
				if mat is BaseMaterial3D:
					var mname := mat.resource_name.to_lower()
					# Unique material copy for paint / tail lights so we can control them dynamically
					if mname.contains("ext_carpaint.004") or mname == "ext_carpaint":
						var sm := StandardMaterial3D.new()
						sm.albedo_color = Color(0.84, 0.11, 0.05)
						sm.metallic = 0.62
						sm.roughness = 0.22
						sm.clearcoat_enabled = true
						sm.clearcoat = 0.85
						sm.clearcoat_roughness = 0.10
						mi.set_surface_override_material(s, sm)
						_paint_materials.append(sm)
					elif mname.contains("ext_glass_light_int"):
						var bm := StandardMaterial3D.new()
						bm.albedo_color = Color(0.95, 0.06, 0.06)
						bm.emission_enabled = true
						bm.emission = Color(1.0, 0.08, 0.05)
						bm.emission_energy_multiplier = 1.15
						bm.roughness = 0.15
						mi.set_surface_override_material(s, bm)
						_brake_materials.append(bm)
					elif mname.contains("ext_glass_windows") and not mname.contains("black"):
						var gm := StandardMaterial3D.new()
						gm.albedo_color = Color(0.08, 0.12, 0.16, 0.72)
						gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
						gm.metallic = 0.25
						gm.roughness = 0.08
						mi.set_surface_override_material(s, gm)
					elif mname.contains("ext_rim"):
						var rm := StandardMaterial3D.new()
						rm.albedo_color = Color(0.18, 0.19, 0.21)
						rm.metallic = 0.88
						rm.roughness = 0.26
						mi.set_surface_override_material(s, rm)
					elif mname.contains("ext_tyre"):
						var tm := StandardMaterial3D.new()
						tm.albedo_color = Color(0.07, 0.07, 0.075)
						tm.metallic = 0.0
						tm.roughness = 0.86
						mi.set_surface_override_material(s, tm)
					elif mname.contains("brake_caliper"):
						var cm := StandardMaterial3D.new()
						cm.albedo_color = Color(0.92, 0.72, 0.10)
						cm.metallic = 0.45
						cm.roughness = 0.32
						mi.set_surface_override_material(s, cm)
					elif mname.contains("ext_front_light"):
						var fm := StandardMaterial3D.new()
						fm.albedo_color = Color(0.96, 0.97, 1.0)
						fm.emission_enabled = true
						fm.emission = Color(1.0, 0.97, 0.88)
						fm.emission_energy_multiplier = 0.75
						fm.roughness = 0.12
						mi.set_surface_override_material(s, fm)

	for c in node.get_children():
		_polish_materials_recursive(c)

func _setup_wheel_pivots() -> void:
	# Group Porsche wheel/rim/tyre/disc meshes into 4 clean pivots (after 180 deg Y model rotation)
	var wheel_groups := {
		"FL": {"keys": ["a_tyre_lf.001", "geo_rim_lf_sub", "geo_rim_blur_lf", "a_disc_lf", "geo_rim_front2"], "pos": Vector3(-0.77, 0.333, -1.241), "steer": true, "r": 0.346},
		"FR": {"keys": ["a_tyre_lf2.001", "geo_rim_rf_sub", "a_disc_rf", "geo_rim_front3"], "pos": Vector3(0.77, 0.333, -1.241), "steer": true, "r": 0.346},
		"RL": {"keys": ["tyre_rr1.001", "a_disc_lr"], "pos": Vector3(-0.766, 0.351, 1.209), "steer": false, "r": 0.363},
		"RR": {"keys": ["tyre_rr2.001", "a_disc_rr"], "pos": Vector3(0.766, 0.351, 1.209), "steer": false, "r": 0.363},
	}

	var all_nodes: Array[Node3D] = []
	_collect_node3ds(_model_root, all_nodes)

	for wname in wheel_groups.keys():
		var info: Dictionary = wheel_groups[wname]
		var wp: Vector3 = info["pos"]
		var matched: Array[Node3D] = []
		for nd in all_nodes:
			var nl := nd.name.to_lower()
			for k in info["keys"]:
				if nl.contains(k) and nd.get_parent() != null and not _has_wheel_ancestor(nd, info["keys"]):
					matched.append(nd)
					break
		if matched.is_empty():
			continue
		var steer_pivot := Node3D.new()
		steer_pivot.name = "WheelSteer_" + wname
		_body_pivot.add_child(steer_pivot)
		steer_pivot.position = wp

		var spin_pivot := Node3D.new()
		spin_pivot.name = "WheelSpin_" + wname
		steer_pivot.add_child(spin_pivot)

		for m in matched:
			if m == null or not is_instance_valid(m):
				continue
			var wt := m.global_transform
			var par := m.get_parent()
			if par:
				par.remove_child(m)
			spin_pivot.add_child(m)
			m.global_transform = wt

		if bool(info["steer"]):
			_front_wheel_steer_pivots.append(steer_pivot)
		_wheel_spin_pivots.append(spin_pivot)
		_wheel_radii.append(float(info["r"]))

func _has_wheel_ancestor(node: Node, keys: Array) -> bool:
	var p := node.get_parent()
	while p != null and p != _model_root:
		var pl := p.name.to_lower()
		for k in keys:
			if pl.contains(k):
				return true
		p = p.get_parent()
	return false

func _collect_node3ds(node: Node, out: Array[Node3D]) -> void:
	for c in node.get_children():
		if c is Node3D:
			out.append(c as Node3D)
		_collect_node3ds(c, out)

func set_paint_color(col: Color) -> void:
	for sm in _paint_materials:
		sm.albedo_color = col

func _setup_smoke_particles() -> void:
	var tex := load("res://assets/textures/smoke_puff.png") as Texture2D
	_smoke_left = _make_smoke_emitter("SmokeLeft", _rear_left_local + Vector3(0.0, 0.14, 0.12), tex)
	_smoke_right = _make_smoke_emitter("SmokeRight", _rear_right_local + Vector3(0.0, 0.14, 0.12), tex)
	add_child(_smoke_left)
	add_child(_smoke_right)

func _make_smoke_emitter(ename: String, pos: Vector3, tex: Texture2D) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = ename
	p.position = pos
	p.amount = 28
	p.lifetime = 0.85
	p.emitting = false
	p.local_coords = false
	p.direction = Vector3(0.0, 0.6, 1.0)
	p.spread = 32.0
	p.gravity = Vector3(0.0, 1.4, 0.0)
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 2.6
	p.scale_amount_min = 0.75
	p.scale_amount_max = 2.15
	p.color = Color(0.96, 0.96, 0.98, 0.62)

	var grad := Gradient.new()
	grad.set_color(0, Color(0.96, 0.96, 0.98, 0.0))
	grad.add_point(0.14, Color(0.95, 0.96, 0.98, 0.52))
	grad.add_point(0.55, Color(0.92, 0.94, 0.96, 0.30))
	grad.set_color(grad.get_point_count() - 1, Color(0.92, 0.94, 0.96, 0.0))
	p.color_ramp = grad

	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	quad.material = mat
	p.mesh = quad
	return p

func _setup_audio() -> void:
	_audio_idle = _make_player("EngineIdle", "res://assets/audio/engine_idle.wav", true, -10.0)
	_audio_high = _make_player("EngineHigh", "res://assets/audio/engine_high.wav", true, -24.0)
	_audio_screech = _make_player("TireScreech", "res://assets/audio/tire_screech.wav", true, -48.0)
	_audio_cash = _make_player("DriftCash", "res://assets/audio/drift_cash.wav", false, -6.0)

func _make_player(pname: String, path: String, loop: bool, db: float) -> AudioStreamPlayer:
	var ap := AudioStreamPlayer.new()
	ap.name = pname
	var stream := load(path) as AudioStream
	if stream is AudioStreamWAV and loop:
		var wav := stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * wav.mix_rate)
	ap.stream = stream
	ap.volume_db = db
	add_child(ap)
	if loop and stream != null:
		ap.play()
	return ap

func set_muted(m: bool) -> void:
	_muted = m
	if _audio_idle: _audio_idle.stream_paused = m
	if _audio_high: _audio_high.stream_paused = m
	if _audio_screech: _audio_screech.stream_paused = m
	if _audio_cash: _audio_cash.stream_paused = m

func reset_to_spawn(spawn_tf: Transform3D) -> void:
	global_position = spawn_tf.origin
	var fwd := -spawn_tf.basis.z
	heading_yaw = atan2(-fwd.x, -fwd.z)
	rotation = Vector3(0.0, heading_yaw, 0.0)
	velocity_world = Vector3.ZERO
	forward_speed = 0.0
	lateral_speed = 0.0
	steer_visual = 0.0
	drift_angle_rad = 0.0
	drifting = false
	current_drift_score = 0.0
	drift_multiplier = 1
	drift_combo_timer = 0.0
	drift_distance_m = 0.0
	boost_charge = 0.0
	lap_time = 0.0
	_last_progress = 0.0
	_checkpoint_reached = false
	_body_roll = 0.0
	_body_pitch = 0.0
	if _smoke_left: _smoke_left.emitting = false
	if _smoke_right: _smoke_right.emitting = false
	if skid_marks: skid_marks.reset_trails()
	if chase_camera: chase_camera.snap_to_target()

func set_smoke_enabled(enabled: bool) -> void:
	if not enabled:
		if _smoke_left: _smoke_left.emitting = false
		if _smoke_right: _smoke_right.emitting = false
	set_meta("smoke_allowed", enabled)

func get_speed_kmh() -> float:
	return Vector2(velocity_world.x, velocity_world.z).length() * 3.6

func get_velocity_world() -> Vector3:
	return velocity_world

func get_drift_angle_rad() -> float:
	return drift_angle_rad

func is_drifting() -> bool:
	return drifting

func get_heading_deg() -> float:
	return rad_to_deg(-heading_yaw)

func _physics_process(delta: float) -> void:
	_bump_cooldown = maxf(0.0, _bump_cooldown - delta)
	lap_time += delta

	# Combine touch/HUD inputs with optional desktop keyboard fallback
	var steer_in := input_steer
	var thr_in := input_throttle
	var brk_in := input_brake
	var hb_in := input_handbrake

	if absf(steer_in) < 0.01:
		steer_in = Input.get_action_strength("steer_left") - Input.get_action_strength("steer_right")
	if thr_in < 0.01:
		thr_in = Input.get_action_strength("accelerate")
	if brk_in < 0.01:
		brk_in = Input.get_action_strength("brake")
	if not hb_in:
		hb_in = Input.is_action_pressed("handbrake")

	steer_in = clampf(steer_in, -1.0, 1.0)
	steer_visual = lerpf(steer_visual, steer_in, clampf(STEER_SPEED * delta, 0.0, 1.0))

	# Local forward (-Z) and right (+X) in world XZ plane
	var fwd := Vector3(-sin(heading_yaw), 0.0, -cos(heading_yaw))
	var right := Vector3(cos(heading_yaw), 0.0, -sin(heading_yaw))

	# Project current horizontal velocity onto car basis
	var hvel := Vector3(velocity_world.x, 0.0, velocity_world.z)
	forward_speed = hvel.dot(fwd)
	lateral_speed = hvel.dot(right)

	# Throttle, brake, reverse
	if thr_in > 0.01:
		if forward_speed < -0.6:
			forward_speed += BRAKE_DECEL * thr_in * delta
		else:
			var speed_factor := lerpf(1.0, 0.36, clampf(forward_speed / MAX_SPEED_MS, 0.0, 1.0))
			var hb_scale := 0.38 if hb_in else 1.0
			forward_speed += ENGINE_ACCEL * thr_in * speed_factor * hb_scale * delta
	elif brk_in > 0.01:
		if forward_speed > 0.8:
			forward_speed -= BRAKE_DECEL * brk_in * delta
		else:
			forward_speed -= ENGINE_ACCEL * 0.52 * brk_in * delta
	else:
		# Smooth coast deceleration
		var decel := COAST_DRAG * delta
		if absf(forward_speed) <= decel:
			forward_speed = 0.0
		else:
			forward_speed -= signf(forward_speed) * decel

	if hb_in:
		# Handbrake initiates a smooth sustained drift without slamming the car to a dead stop
		var hb_decel := 5.8 if thr_in > 0.2 else 9.2
		forward_speed = move_toward(forward_speed, 0.0, hb_decel * delta)

	forward_speed = clampf(forward_speed, -MAX_REVERSE_MS, MAX_SPEED_MS)

	# Steering yaw rate — extra snappy rotation when handbraking/drifting!
	var speed_abs := absf(forward_speed)
	var steer_authority := clampf(speed_abs / 7.0, 0.0, 1.0)
	var high_spd_damp := lerpf(1.0, 0.68, clampf((speed_abs - 18.0) / 36.0, 0.0, 1.0))
	var dir_sign := 1.0 if forward_speed >= -0.2 else -1.0
	var drift_yaw_boost := 1.38 if hb_in else (1.16 if drifting else 1.0)
	var yaw_rate := steer_visual * 1.85 * steer_authority * high_spd_damp * drift_yaw_boost * dir_sign
	heading_yaw += yaw_rate * delta

	# Re-compute basis after yaw turn -> preserves momentum laterally for real drift slip!
	fwd = Vector3(-sin(heading_yaw), 0.0, -cos(heading_yaw))
	right = Vector3(cos(heading_yaw), 0.0, -sin(heading_yaw))

	# Lateral grip: lower grip during handbrake or high-speed hard turn gives buttery drift slides
	var natural_oversteer := clampf((speed_abs - 12.0) / 24.0, 0.0, 1.0) * absf(steer_visual)
	var lat_grip := 1.85 if hb_in else lerpf(6.5, 2.35, natural_oversteer)
	lateral_speed = move_toward(lateral_speed, 0.0, (lat_grip * maxf(1.2, absf(lateral_speed) * 0.38)) * delta)
	lateral_speed = clampf(lateral_speed, -22.0, 22.0)

	# Recombine world velocity
	hvel = fwd * forward_speed + right * lateral_speed
	global_position += hvel * delta

	# Compute slip/drift angle
	var hspd := hvel.length()
	if hspd > 2.5:
		var vel_norm := hvel / hspd
		var dot_f := clampf(fwd.dot(vel_norm), -1.0, 1.0)
		drift_angle_rad = acos(dot_f) * signf(right.dot(vel_norm))
		# Soft drift-assist so touch players can hold wide heroic angles without spinning out backwards
		if absf(drift_angle_rad) > 1.05:
			var excess := (absf(drift_angle_rad) - 1.05) * signf(drift_angle_rad)
			heading_yaw -= excess * clampf(delta * 5.2, 0.0, 0.5)
	else:
		drift_angle_rad = 0.0

	# Track surface snapping, slope normal alignment, and guardrail collision sliding
	var hit_wall_strength := 0.0
	if track_builder != null and track_builder.has_method("query_road_state"):
		var st: Dictionary = track_builder.call("query_road_state", global_position)
		var road_pt: Vector3 = st["point"]
		var road_right: Vector3 = st["right"]
		var road_normal: Vector3 = st["normal"]
		var road_offset: float = st["lateral"]
		var progress: float = st["progress"]

		# Clamp inside guardrails with smooth sliding deflection
		if absf(road_offset) > ROAD_HALF_CLEARANCE:
			var side_sign := signf(road_offset)
			var overshoot := absf(road_offset) - ROAD_HALF_CLEARANCE
			global_position -= road_right * side_sign * overshoot
			# Remove outward velocity component so car slides along railing smoothly
			var out_v := hvel.dot(road_right * side_sign)
			if out_v > 0.0:
				hit_wall_strength = out_v
				hvel -= road_right * side_sign * (out_v * 1.12)
				# Gentle friction for continuous scrapes, heavier hit only on sharp impacts
				var damp := lerpf(0.988, 0.90, clampf((out_v - 2.0) / 14.0, 0.0, 1.0))
				hvel *= damp
				forward_speed = hvel.dot(fwd)
				lateral_speed = hvel.dot(right)
				if out_v > 5.0 and _bump_cooldown <= 0.0:
					_bump_cooldown = 0.40
					if chase_camera:
						chase_camera.add_bump(clampf(out_v * 0.025, 0.05, 0.28))
					if current_drift_score > 80.0 and out_v > 9.5:
						current_drift_score = 0.0
						drift_multiplier = 1
						drift_combo_timer = 0.0
						emit_signal("drift_lost")

		# Snap car Y smoothly onto exact road surface
		global_position.y = lerpf(global_position.y, road_pt.y + 0.02, clampf(20.0 * delta, 0.0, 1.0))
		_ground_normal = _ground_normal.lerp(road_normal, clampf(10.0 * delta, 0.0, 1.0)).normalized()

		# Lap detection
		if progress > 0.42 and progress < 0.62:
			_checkpoint_reached = true
		if _checkpoint_reached and _last_progress > 0.85 and progress < 0.12:
			_checkpoint_reached = false
			if best_lap_time <= 0.0 or lap_time < best_lap_time:
				best_lap_time = lap_time
			emit_signal("lap_completed", lap_time, lap_number)
			lap_number += 1
			lap_time = 0.0
		_last_progress = progress

	velocity_world = Vector3(hvel.x, 0.0, hvel.z)

	# Align car basis cleanly with road normal + heading yaw
	var base_basis := Basis(Vector3.UP, heading_yaw)
	var align_fwd := base_basis.z.slide(_ground_normal).normalized()
	var align_right := _ground_normal.cross(align_fwd).normalized()
	global_transform.basis = Basis(align_right, _ground_normal, align_fwd).orthonormalized()

	# Dynamic visual body roll & pitch (weight transfer)
	var target_roll := clampf(lateral_speed * 0.0085 - steer_visual * 0.032, -0.095, 0.095)
	var target_pitch := clampf((brk_in * 0.038 if forward_speed > 2.0 else 0.0) - thr_in * 0.028 * clampf(1.0 - forward_speed / MAX_SPEED_MS, 0.2, 1.0), -0.05, 0.05)
	_body_roll = lerpf(_body_roll, target_roll, clampf(delta * 9.0, 0.0, 1.0))
	_body_pitch = lerpf(_body_pitch, target_pitch, clampf(delta * 9.0, 0.0, 1.0))
	_body_pivot.rotation = Vector3(_body_pitch, 0.0, _body_roll)

	# Spin & steer Porsche wheel meshes
	for sp in _front_wheel_steer_pivots:
		sp.rotation.y = steer_visual * MAX_STEER_RAD
	for i in range(_wheel_spin_pivots.size()):
		var r := _wheel_radii[i]
		if r > 0.05:
			_wheel_spin_pivots[i].rotate_x(-forward_speed * delta / r)

	# Drift state, score, smoke & skid marks
	var slip_deg := absf(rad_to_deg(drift_angle_rad))
	drifting = hspd > 6.5 and (slip_deg > 10.5 or (hb_in and hspd > 7.5))
	var smoke_allowed := bool(get_meta("smoke_allowed", true))
	var skid_intensity := 0.0
	if drifting:
		skid_intensity = clampf((slip_deg - 8.0) / 28.0 + (0.45 if hb_in else 0.0), 0.18, 1.0)
	elif hb_in and hspd > 5.0:
		skid_intensity = 0.72
	elif brk_in > 0.5 and forward_speed > 12.0:
		skid_intensity = 0.35

	if _smoke_left and _smoke_right:
		_smoke_left.emitting = smoke_allowed and skid_intensity > 0.22
		_smoke_right.emitting = smoke_allowed and skid_intensity > 0.22

	if skid_marks != null:
		var rl_w := to_global(_rear_left_local)
		var rr_w := to_global(_rear_right_local)
		skid_marks.add_pair(rl_w, rr_w, right, skid_intensity)

	# Drift points & multiplier
	if drifting:
		var pts := (slip_deg * 1.9 + hspd * 1.45) * delta * 8.0
		current_drift_score += pts
		drift_distance_m += hspd * delta
		drift_combo_timer = 1.65
		drift_multiplier = clampi(1 + int(current_drift_score / 1200.0), 1, 5)
		boost_charge = minf(1.0, boost_charge + delta * 0.26)
	else:
		boost_charge = maxf(0.0, boost_charge - delta * 0.14)
		if drift_combo_timer > 0.0:
			drift_combo_timer -= delta
			if drift_combo_timer <= 0.0 and current_drift_score > 0.0:
				var banked := int(round(current_drift_score)) * drift_multiplier
				total_score += banked
				if banked > best_drift_score:
					best_drift_score = banked
				emit_signal("drift_banked", banked, drift_multiplier)
				if _audio_cash and not _muted:
					_audio_cash.play()
				current_drift_score = 0.0
				drift_multiplier = 1
				drift_distance_m = 0.0

	# Update brake light glow
	var brake_glow := 3.6 if (brk_in > 0.15 or hb_in) else 1.15
	for bm in _brake_materials:
		bm.emission_energy_multiplier = brake_glow

	# Realistic automatic 6-speed gearbox + RPM readout
	var spd_kmh := hspd * 3.6
	if forward_speed < -0.5:
		gear = "R"
		rpm_norm = clampf(0.20 + absf(forward_speed) / MAX_REVERSE_MS * 0.72, 0.15, 0.95)
	elif spd_kmh < 2.0 and thr_in < 0.05:
		gear = "N"
		rpm_norm = lerpf(rpm_norm, 0.13, delta * 6.0)
	else:
		var gear_idx := 1
		var thresholds := [0.0, 34.0, 62.0, 94.0, 128.0, 162.0, 210.0]
		for g in range(1, 7):
			if spd_kmh >= thresholds[g - 1]:
				gear_idx = g
		gear = str(gear_idx)
		var lo: float = thresholds[gear_idx - 1]
		var hi: float = thresholds[gear_idx]
		var target_rpm := clampf(0.24 + (spd_kmh - lo) / maxf(1.0, hi - lo) * 0.68 + (0.08 if drifting else 0.0), 0.18, 0.96)
		rpm_norm = lerpf(rpm_norm, target_rpm, clampf(delta * 8.5, 0.0, 1.0))

	# Dynamic audio pitch & mix
	if not _muted:
		if _audio_idle:
			_audio_idle.pitch_scale = lerpf(0.82, 2.05, rpm_norm)
			_audio_idle.volume_db = lerpf(-11.0, -18.0, rpm_norm)
		if _audio_high:
			_audio_high.pitch_scale = lerpf(0.68, 1.72, rpm_norm)
			_audio_high.volume_db = lerpf(-26.0, -8.5, clampf(rpm_norm * (0.65 + 0.35 * thr_in), 0.0, 1.0))
		if _audio_screech:
			var scr_vol := lerpf(-48.0, -12.0, skid_intensity) if skid_intensity > 0.15 else -55.0
			_audio_screech.volume_db = lerpf(_audio_screech.volume_db, scr_vol, clampf(delta * 10.0, 0.0, 1.0))
			_audio_screech.pitch_scale = lerpf(0.92, 1.18, clampf(spd_kmh / 110.0, 0.0, 1.0))
