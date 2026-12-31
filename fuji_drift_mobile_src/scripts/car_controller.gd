extends Node3D
class_name CarController

signal drift_banked(amount: int, multiplier: int)
signal drift_lost
signal lap_completed(lap_time: float, lap_num: int)

@export var car_model_path: String = "res://assets/models/car/1999_nissan_skyline_gt-r_r34.glb"

# Physics tuning (punchy, weighty & super fun Fuji touge drifting!)
const MAX_SPEED_MS := 54.0       # ~194 km/h
const MAX_REVERSE_MS := 14.5
const ENGINE_ACCEL := 21.5
const BRAKE_DECEL := 32.0
const COAST_DRAG := 3.8
const STEER_SPEED := 6.6
const MAX_STEER_RAD := 0.54
const ROAD_HALF_CLEARANCE := 4.05

# Input state
var input_steer: float = 0.0
var input_throttle: float = 0.0
var input_brake: float = 0.0
var input_handbrake: bool = false
var controls_locked: bool = true # Locked during Start Screen!

# External refs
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
var gear: String = "N"
var _last_gear_int: int = 0
var rpm_norm: float = 0.14
var boost_charge: float = 0.0
var dirt_amount: float = 0.0 # Builds up dynamically on rear/lower body as you drive & drift!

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
var _paint_materials: Array[ShaderMaterial] = []
var _brake_materials: Array[StandardMaterial3D] = []
var _front_wheel_steer_pivots: Array[Node3D] = []
var _wheel_spin_pivots: Array[Node3D] = []
var _wheel_radii: Array[float] = []
var _contact_shadow: MeshInstance3D

var _smoke_left: CPUParticles3D
var _smoke_right: CPUParticles3D
var _spray_left: CPUParticles3D
var _spray_right: CPUParticles3D
var _rear_left_local := Vector3(-0.74, 0.0, 1.32)
var _rear_right_local := Vector3(0.74, 0.0, 1.32)

var _body_roll: float = 0.0
var _body_pitch: float = 0.0
var _ground_normal := Vector3.UP
var _bump_cooldown: float = 0.0

# Audio (RB26DETT inline-6 twin-turbo layers)
var _audio_idle: AudioStreamPlayer
var _audio_mid: AudioStreamPlayer
var _audio_high: AudioStreamPlayer
var _audio_bov: AudioStreamPlayer
var _audio_screech: AudioStreamPlayer
var _audio_cash: AudioStreamPlayer
var _audio_pop: AudioStreamPlayer
var _muted: bool = false
var _prev_thr: float = 0.0
var _bov_cooldown: float = 0.0

func _ready() -> void:
	_body_pivot = Node3D.new()
	_body_pivot.name = "BodyPivot"
	add_child(_body_pivot)

	_setup_contact_shadow()
	_load_car_model()
	_setup_particles()
	_setup_audio()

func _setup_contact_shadow() -> void:
	# Soft grounded ambient-occlusion decal right beneath the chassis & tyres (zero floating look!)
	_contact_shadow = MeshInstance3D.new()
	_contact_shadow.name = "ContactShadow"
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.45, 5.15)
	_contact_shadow.mesh = pm
	_contact_shadow.position = Vector3(0.0, 0.024, 0.0)
	_contact_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/textures/car_shadow.png") as Texture2D
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_contact_shadow.material_override = mat
	add_child(_contact_shadow)

func _load_car_model() -> void:
	var packed: PackedScene = load(car_model_path) as PackedScene
	if packed == null:
		push_warning("Car model missing at " + car_model_path)
		return

	_model_root = packed.instantiate() as Node3D
	_model_root.name = "SkylineR34Model"
	var is_r34 := car_model_path.contains("r34")
	if is_r34:
		# 1999 Nissan Skyline GT-R R34 already faces Godot -Z forward! Raw min_y = -0.158m.
		_model_root.rotation_degrees = Vector3.ZERO
		_model_root.position = Vector3(0.0, 0.158, 0.0)
	else:
		_model_root.rotation_degrees = Vector3(0.0, 180.0, 0.0)
		_model_root.position = Vector3(0.0, 0.013, 0.0)
	_body_pivot.add_child(_model_root)

	_polish_materials_recursive(_model_root)
	_setup_wheel_pivots_by_aabb()
	if is_r34:
		_mount_r34_rear_plate()

func _mount_r34_rear_plate() -> void:
	# Mount crisp Shizuoka license plate (330 FUJI さ 34-77) flush inside R34 rear bumper recess
	var plate_tex := load("res://assets/textures/r34_plate.png") as Texture2D
	if plate_tex == null:
		return
	var pm := MeshInstance3D.new()
	pm.name = "R34RearLicensePlate"
	var q := QuadMesh.new()
	q.size = Vector2(0.335, 0.168)
	pm.mesh = q
	pm.position = Vector3(0.0, 0.468, 2.242)
	pm.rotation_degrees = Vector3(-4.0, 0.0, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = plate_tex
	mat.roughness = 0.36
	mat.metallic = 0.08
	mat.emission_enabled = true
	mat.emission_texture = plate_tex
	mat.emission_energy_multiplier = 0.22
	pm.material_override = mat
	pm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body_pivot.add_child(pm)

func _polish_materials_recursive(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var nm_l := mi.name.to_lower()
		var p_nm_l := mi.get_parent().name.to_lower() if mi.get_parent() else ""

		if p_nm_l.contains("rim_blur") or nm_l.contains("rim_blur"):
			mi.visible = false
			return

		if p_nm_l.contains("int_") or nm_l.contains("int_") or p_nm_l.contains("seat") or p_nm_l.contains("dash") or p_nm_l.contains("dial") or p_nm_l.contains("carpet") or p_nm_l.contains("gauge") or p_nm_l.contains("interior"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

		if mi.mesh:
			var paint_shader := load("res://shaders/car_paint_dirt.gdshader") as Shader
			var dirt_tex := load("res://assets/textures/dirt_noise.png") as Texture2D
			var sky_tex := load("res://assets/textures/cloud_sky.jpg") as Texture2D
			var plate_tex := load("res://assets/textures/r34_plate.png") as Texture2D
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(s)
				if mat == null or not (mat is BaseMaterial3D):
					continue
				var mname := mat.resource_name.to_lower()
				if mname.contains("r34_gt-r_paint") or mname.contains("ext_carpaint.004") or mname == "ext_carpaint":
					var sh_mat := ShaderMaterial.new()
					sh_mat.shader = paint_shader
					sh_mat.set_shader_parameter("paint_color", Color(0.025, 0.125, 0.56)) # Deep Bayside Blue TV2!
					sh_mat.set_shader_parameter("dirt_noise_tex", dirt_tex)
					sh_mat.set_shader_parameter("sky_reflect_tex", sky_tex)
					sh_mat.set_shader_parameter("dirt_amount", 0.0)
					mi.set_surface_override_material(s, sh_mat)
					_paint_materials.append(sh_mat)
				elif mname.contains("m_licenseplate") and plate_tex != null:
					var pm := StandardMaterial3D.new()
					pm.albedo_color = Color(0.10, 0.12, 0.14)
					pm.roughness = 0.65
					mi.set_surface_override_material(s, pm)
				elif mname.contains("red_glass") or mname.contains("ext_glass_light_int"):
					var bm := StandardMaterial3D.new()
					bm.albedo_color = Color(0.62, 0.02, 0.02)
					bm.emission_enabled = true
					bm.emission = Color(0.95, 0.04, 0.02)
					bm.emission_energy_multiplier = 1.25
					bm.roughness = 0.06
					bm.clearcoat_enabled = true
					bm.clearcoat = 1.0
					mi.set_surface_override_material(s, bm)
					_brake_materials.append(bm)
				elif mname.contains("orange_glass"):
					var om := StandardMaterial3D.new()
					om.albedo_color = Color(0.76, 0.12, 0.02)
					om.emission_enabled = true
					om.emission = Color(1.0, 0.18, 0.02)
					om.emission_energy_multiplier = 0.92
					om.roughness = 0.08
					om.clearcoat_enabled = true
					om.clearcoat = 1.0
					mi.set_surface_override_material(s, om)
				elif mname.contains("ext_glass_light_ext") and p_nm_l.contains("rear"):
					var rl := StandardMaterial3D.new()
					rl.albedo_color = Color(0.88, 0.05, 0.05, 0.72)
					rl.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					rl.emission_enabled = true
					rl.emission = Color(1.0, 0.05, 0.03)
					rl.emission_energy_multiplier = 1.65
					rl.roughness = 0.08
					mi.set_surface_override_material(s, rl)
					_brake_materials.append(rl)
				elif (mname.contains("glass_parts") or mname.contains("ext_glass_windows")) and not mname.contains("black"):
					var gm := StandardMaterial3D.new()
					gm.albedo_color = Color(0.05, 0.08, 0.14, 0.74)
					gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					gm.metallic = 0.45
					gm.roughness = 0.05
					gm.clearcoat_enabled = true
					gm.clearcoat = 0.9
					mi.set_surface_override_material(s, gm)
				elif mname.contains("r34_rim") or mname.contains("ext_rim"):
					var rm := StandardMaterial3D.new()
					rm.albedo_color = Color(0.32, 0.33, 0.36)
					rm.metallic = 0.90
					rm.roughness = 0.24
					mi.set_surface_override_material(s, rm)
				elif mname.contains("shared_tire") or mname.contains("ext_tyre"):
					var tm := StandardMaterial3D.new()
					tm.albedo_color = Color(0.06, 0.06, 0.065)
					tm.metallic = 0.0
					tm.roughness = 0.88
					mi.set_surface_override_material(s, tm)
				elif mname.contains("brake_caliper"):
					var cm := StandardMaterial3D.new()
					cm.albedo_color = Color(0.92, 0.62, 0.08) # Gold Brembo calipers!
					cm.metallic = 0.55
					cm.roughness = 0.28
					mi.set_surface_override_material(s, cm)
				elif mname.contains("ext_front_light"):
					var fm := StandardMaterial3D.new()
					fm.albedo_color = Color(0.98, 0.99, 1.0)
					fm.emission_enabled = true
					fm.emission = Color(1.0, 0.98, 0.92)
					fm.emission_energy_multiplier = 0.95
					fm.roughness = 0.10
					mi.set_surface_override_material(s, fm)
				elif mname.contains("chrome") or mname.contains("chrom_4"):
					var ch := StandardMaterial3D.new()
					ch.albedo_color = Color(0.86, 0.88, 0.92)
					ch.metallic = 0.96
					ch.roughness = 0.14
					mi.set_surface_override_material(s, ch)

	for c in node.get_children():
		_polish_materials_recursive(c)

func _setup_wheel_pivots_by_aabb() -> void:
	# Bulletproof quadrant-based wheel grouping using ACTUAL 3D AABB centers (works cleanly for R34 & Porsche!)
	var quads := {
		"FL": {"spin": [], "static": [], "tyre_center": Vector3.ZERO, "radius": 0.338, "steer": true},
		"FR": {"spin": [], "static": [], "tyre_center": Vector3.ZERO, "radius": 0.338, "steer": true},
		"RL": {"spin": [], "static": [], "tyre_center": Vector3.ZERO, "radius": 0.338, "steer": false},
		"RR": {"spin": [], "static": [], "tyre_center": Vector3.ZERO, "radius": 0.338, "steer": false},
	}

	var stack: Array = [_model_root]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		if nd is MeshInstance3D:
			var mi := nd as MeshInstance3D
			var par := mi.get_parent()
			if par == null or mi.mesh == null or not mi.visible:
				continue
			var pname := par.name.to_lower()
			if pname.contains("steering"):
				continue
			var is_spin := pname.contains("tyre") or pname.contains("tire") or pname.contains("rim") or pname.contains("disc") or pname.contains("wheelfl")
			var is_static := pname.contains("caliper") or pname.contains("hub")
			if is_spin or is_static:
				var world_aabb := mi.global_transform * mi.mesh.get_aabb()
				var c := world_aabb.get_center()
				var key := ("F" if c.z < 0.0 else "R") + ("L" if c.x < 0.0 else "R")
				if is_spin:
					quads[key]["spin"].append(mi)
					if pname.contains("tyre") or pname.contains("tire"):
						quads[key]["tyre_center"] = c - global_position
						quads[key]["radius"] = world_aabb.size.y * 0.5
				else:
					quads[key]["static"].append(mi)
		for c in nd.get_children():
			stack.append(c)

	for qkey in ["FL", "FR", "RL", "RR"]:
		var info: Dictionary = quads[qkey]
		var spin_list: Array = info["spin"]
		if spin_list.is_empty():
			continue
		var wp: Vector3 = info["tyre_center"]

		var steer_pivot := Node3D.new()
		steer_pivot.name = "WheelSteer_" + qkey
		_body_pivot.add_child(steer_pivot)
		steer_pivot.position = wp

		var spin_pivot := Node3D.new()
		spin_pivot.name = "WheelSpin_" + qkey
		steer_pivot.add_child(spin_pivot)

		# Reparent every tyre, rim & disc cleanly around exact tyre axle center (keeping exact world transform!)
		for m_var in spin_list:
			var mi := m_var as MeshInstance3D
			var wt := mi.global_transform
			mi.get_parent().remove_child(mi)
			spin_pivot.add_child(mi)
			mi.global_transform = wt

		# Front brake calipers & hubs steer with front wheels without spinning!
		for s_var in info["static"]:
			var smi := s_var as MeshInstance3D
			var wt := smi.global_transform
			smi.get_parent().remove_child(smi)
			steer_pivot.add_child(smi)
			smi.global_transform = wt

		if bool(info["steer"]):
			_front_wheel_steer_pivots.append(steer_pivot)
		_wheel_spin_pivots.append(spin_pivot)
		_wheel_radii.append(float(info["radius"]))

func set_paint_color(col: Color) -> void:
	for sm in _paint_materials:
		sm.set_shader_parameter("paint_color", col)

func clean_car() -> void:
	dirt_amount = 0.0
	for sm in _paint_materials:
		sm.set_shader_parameter("dirt_amount", 0.0)

func _setup_particles() -> void:
	var tex := load("res://assets/textures/smoke_puff.png") as Texture2D
	_smoke_left = _make_smoke_emitter("SmokeLeft", _rear_left_local + Vector3(-0.08, 0.16, 0.18), tex, 1.15, 3.05, Color(0.95, 0.96, 0.99, 0.68))
	_smoke_right = _make_smoke_emitter("SmokeRight", _rear_right_local + Vector3(0.08, 0.16, 0.18), tex, 1.15, 3.05, Color(0.95, 0.96, 0.99, 0.68))
	_smoke_left.amount = 40; _smoke_right.amount = 40
	_smoke_left.lifetime = 1.05; _smoke_right.lifetime = 1.05
	_smoke_left.spread = 42.0; _smoke_right.spread = 42.0
	# Wet road water/mist spray kicked up when driving fast!
	_spray_left = _make_smoke_emitter("SprayLeft", _rear_left_local + Vector3(0.0, 0.10, 0.28), tex, 0.45, 1.25, Color(0.84, 0.89, 0.95, 0.26))
	_spray_right = _make_smoke_emitter("SprayRight", _rear_right_local + Vector3(0.0, 0.10, 0.28), tex, 0.45, 1.25, Color(0.84, 0.89, 0.95, 0.26))
	add_child(_smoke_left)
	add_child(_smoke_right)
	add_child(_spray_left)
	add_child(_spray_right)

func _make_smoke_emitter(ename: String, pos: Vector3, tex: Texture2D, s_min: float, s_max: float, col: Color) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = ename
	p.position = pos
	p.amount = 28
	p.lifetime = 0.82
	p.emitting = false
	p.local_coords = false
	p.direction = Vector3(0.0, 0.55, 1.0)
	p.spread = 30.0
	p.gravity = Vector3(0.0, 1.2, 0.0)
	p.initial_velocity_min = 0.9
	p.initial_velocity_max = 2.8
	p.scale_amount_min = s_min
	p.scale_amount_max = s_max
	p.color = col

	var grad := Gradient.new()
	grad.set_color(0, Color(col.r, col.g, col.b, 0.0))
	grad.add_point(0.14, col)
	grad.add_point(0.55, Color(col.r, col.g, col.b, col.a * 0.55))
	grad.set_color(grad.get_point_count() - 1, Color(col.r, col.g, col.b, 0.0))
	p.color_ramp = grad

	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.albedo_color = Color(col.r, col.g, col.b, col.a)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = false
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	quad.material = mat
	p.mesh = quad
	return p

func _setup_audio() -> void:
	_audio_idle = _make_player("EngineIdle", "res://assets/audio/engine_idle.wav", true, -18.0)
	_audio_mid = _make_player("EngineMid", "res://assets/audio/engine_mid.wav", true, -48.0)
	_audio_high = _make_player("EngineHigh", "res://assets/audio/engine_high.wav", true, -52.0)
	_audio_bov = _make_player("TurboBOV", "res://assets/audio/turbo_bov.wav", false, -13.5)
	_audio_screech = _make_player("TireScreech", "res://assets/audio/tire_screech.wav", true, -55.0)
	_audio_cash = _make_player("DriftCash", "res://assets/audio/drift_cash.wav", false, -7.0)
	_audio_pop = _make_player("ShiftPop", "res://assets/audio/shift_pop.wav", false, -10.5)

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
	for a in [_audio_idle, _audio_mid, _audio_high, _audio_bov, _audio_screech, _audio_cash, _audio_pop]:
		if a: a.stream_paused = m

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
	_last_gear_int = 0
	_body_roll = 0.0
	_body_pitch = 0.0
	clean_car()
	for p in [_smoke_left, _smoke_right, _spray_left, _spray_right]:
		if p: p.emitting = false
	if skid_marks: skid_marks.reset_trails()
	if chase_camera: chase_camera.snap_to_target()

func set_smoke_enabled(enabled: bool) -> void:
	if not enabled:
		for p in [_smoke_left, _smoke_right, _spray_left, _spray_right]:
			if p: p.emitting = false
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

	# Keep paint shader uniforms updated even while parked on Start Screen / 360° orbit!
	var back_world := global_transform.basis.z.normalized()
	for sm in _paint_materials:
		sm.set_shader_parameter("car_origin", global_position)
		sm.set_shader_parameter("car_back_dir", back_world)
		sm.set_shader_parameter("dirt_amount", dirt_amount)

	if controls_locked:
		# Soft, calm RB26DETT inline-6 idle while parked on the title screen
		rpm_norm = 0.12 + sin(Time.get_ticks_msec() * 0.011) * 0.010
		if not _muted:
			if _audio_idle:
				_audio_idle.pitch_scale = 0.88
				_audio_idle.volume_db = -21.0
			if _audio_mid:
				_audio_mid.volume_db = -48.0
			if _audio_high:
				_audio_high.volume_db = -52.0
			if _audio_screech:
				_audio_screech.volume_db = -60.0
		return

	lap_time += delta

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
	# Progressive steering curve: razor-smooth small corrections & punchy full drifts!
	var shaped_steer := signf(steer_in) * pow(absf(steer_in), 1.25)
	steer_visual = lerpf(steer_visual, shaped_steer, clampf(STEER_SPEED * delta, 0.0, 1.0))

	var on_dirt := false
	if track_builder != null and track_builder.has_method("is_on_dirt_trail"):
		on_dirt = bool(track_builder.call("is_on_dirt_trail", global_position))

	var fwd := Vector3(-sin(heading_yaw), 0.0, -cos(heading_yaw))
	var right := Vector3(cos(heading_yaw), 0.0, -sin(heading_yaw))

	var hvel := Vector3(velocity_world.x, 0.0, velocity_world.z)
	forward_speed = hvel.dot(fwd)
	lateral_speed = hvel.dot(right)

	if thr_in > 0.01:
		if forward_speed < -0.6:
			forward_speed += BRAKE_DECEL * thr_in * delta
		else:
			var speed_factor := lerpf(1.0, 0.40, clampf(forward_speed / MAX_SPEED_MS, 0.0, 1.0))
			var hb_scale := 0.42 if hb_in else 1.0
			forward_speed += ENGINE_ACCEL * thr_in * speed_factor * hb_scale * delta
	elif brk_in > 0.01:
		if forward_speed > 0.8:
			forward_speed -= BRAKE_DECEL * brk_in * delta
		else:
			forward_speed -= ENGINE_ACCEL * 0.54 * brk_in * delta
	else:
		var decel := COAST_DRAG * delta
		if absf(forward_speed) <= decel:
			forward_speed = 0.0
		else:
			forward_speed -= signf(forward_speed) * decel

	if hb_in:
		var hb_decel := 5.4 if thr_in > 0.2 else 9.0
		forward_speed = move_toward(forward_speed, 0.0, hb_decel * delta)

	forward_speed = clampf(forward_speed, -MAX_REVERSE_MS, MAX_SPEED_MS)

	var speed_abs := absf(forward_speed)
	var steer_authority := clampf(speed_abs / 6.2, 0.0, 1.0)
	var high_spd_damp := lerpf(1.0, 0.68, clampf((speed_abs - 18.0) / 36.0, 0.0, 1.0))
	var dir_sign := 1.0 if forward_speed >= -0.2 else -1.0
	var drift_yaw_boost := 1.42 if hb_in else (1.18 if drifting else 1.0)
	var yaw_rate := steer_visual * 1.92 * steer_authority * high_spd_damp * drift_yaw_boost * dir_sign
	heading_yaw += yaw_rate * delta

	fwd = Vector3(-sin(heading_yaw), 0.0, -cos(heading_yaw))
	right = Vector3(cos(heading_yaw), 0.0, -sin(heading_yaw))

	var natural_oversteer := clampf((speed_abs - 11.0) / 22.0, 0.0, 1.0) * absf(steer_visual)
	var lat_grip := 1.80 if hb_in else lerpf(6.5, 2.30, natural_oversteer)
	lateral_speed = move_toward(lateral_speed, 0.0, (lat_grip * maxf(1.2, absf(lateral_speed) * 0.36)) * delta)
	lateral_speed = clampf(lateral_speed, -22.0, 22.0)

	hvel = fwd * forward_speed + right * lateral_speed
	global_position += hvel * delta

	var hspd := hvel.length()
	if hspd > 2.5:
		var vel_norm := hvel / hspd
		var dot_f := clampf(fwd.dot(vel_norm), -1.0, 1.0)
		drift_angle_rad = acos(dot_f) * signf(right.dot(vel_norm))
		if absf(drift_angle_rad) > 1.05:
			var excess := (absf(drift_angle_rad) - 1.05) * signf(drift_angle_rad)
			heading_yaw -= excess * clampf(delta * 5.2, 0.0, 0.5)
	else:
		drift_angle_rad = 0.0

	if track_builder != null and track_builder.has_method("query_road_state"):
		var st: Dictionary = track_builder.call("query_road_state", global_position)
		var road_pt: Vector3 = st["point"]
		var road_right: Vector3 = st["right"]
		var road_normal: Vector3 = st["normal"]
		var road_offset: float = st["lateral"]
		var progress: float = st["progress"]

		if absf(road_offset) > ROAD_HALF_CLEARANCE:
			var side_sign := signf(road_offset)
			var overshoot := absf(road_offset) - ROAD_HALF_CLEARANCE
			global_position -= road_right * side_sign * overshoot
			var out_v := hvel.dot(road_right * side_sign)
			if out_v > 0.0:
				hvel -= road_right * side_sign * (out_v * 1.12)
				hvel *= lerpf(0.988, 0.90, clampf((out_v - 2.0) / 14.0, 0.0, 1.0))
				forward_speed = hvel.dot(fwd)
				lateral_speed = hvel.dot(right)
				if out_v > 5.0 and _bump_cooldown <= 0.0:
					_bump_cooldown = 0.40
					if chase_camera:
						chase_camera.add_bump(clampf(out_v * 0.022, 0.05, 0.24))
					if current_drift_score > 80.0 and out_v > 9.5:
						current_drift_score = 0.0
						drift_multiplier = 1
						drift_combo_timer = 0.0
						emit_signal("drift_lost")

		# Exact road surface contact — zero floating tyres!
		global_position.y = road_pt.y
		_ground_normal = _ground_normal.lerp(road_normal, clampf(12.0 * delta, 0.0, 1.0)).normalized()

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

	var base_basis := Basis(Vector3.UP, heading_yaw)
	var align_fwd := base_basis.z.slide(_ground_normal).normalized()
	var align_right := _ground_normal.cross(align_fwd).normalized()
	global_transform.basis = Basis(align_right, _ground_normal, align_fwd).orthonormalized()

	var target_roll := clampf(lateral_speed * 0.008 - steer_visual * 0.028, -0.085, 0.085)
	var target_pitch := clampf((brk_in * 0.036 if forward_speed > 2.0 else 0.0) - thr_in * 0.026 * clampf(1.0 - forward_speed / MAX_SPEED_MS, 0.2, 1.0), -0.048, 0.048)
	_body_roll = lerpf(_body_roll, target_roll, clampf(delta * 9.0, 0.0, 1.0))
	_body_pitch = lerpf(_body_pitch, target_pitch, clampf(delta * 9.0, 0.0, 1.0))
	_body_pivot.rotation = Vector3(_body_pitch, 0.0, _body_roll)

	# Spin & steer accurately centered wheels!
	for sp in _front_wheel_steer_pivots:
		sp.rotation.y = steer_visual * MAX_STEER_RAD
	for i in range(_wheel_spin_pivots.size()):
		var r := _wheel_radii[i]
		if r > 0.05:
			_wheel_spin_pivots[i].rotate_x(-forward_speed * delta / r)

	# Progressive realistic dirt/road grime buildup (faster on brown forest mountain trail!)
	var dirt_rate := (0.025 if on_dirt else 0.008) * (hspd / 22.0) + (0.048 if (drifting and on_dirt) else (0.032 if drifting else 0.0))
	dirt_amount = minf(1.0, dirt_amount + dirt_rate * delta)

	var slip_deg := absf(rad_to_deg(drift_angle_rad))
	drifting = hspd > 6.0 and (slip_deg > 10.0 or (hb_in and hspd > 7.0))
	var smoke_allowed := bool(get_meta("smoke_allowed", true))
	var skid_intensity := 0.0
	if drifting:
		skid_intensity = clampf((slip_deg - 7.5) / 26.0 + (0.45 if hb_in else 0.0), 0.20, 1.0)
	elif hb_in and hspd > 5.0:
		skid_intensity = 0.72
	elif brk_in > 0.5 and forward_speed > 12.0:
		skid_intensity = 0.35

	var puff_col := Color(0.56, 0.44, 0.30, 0.56) if on_dirt else Color(0.95, 0.96, 0.98, 0.66)
	var spray_col := Color(0.50, 0.38, 0.26, 0.40) if on_dirt else Color(0.80, 0.85, 0.90, 0.30)
	for smk in [_smoke_left, _smoke_right]:
		if smk and smk.mesh and smk.mesh.material is StandardMaterial3D:
			(smk.mesh.material as StandardMaterial3D).albedo_color = puff_col
	for spr in [_spray_left, _spray_right]:
		if spr and spr.mesh and spr.mesh.material is StandardMaterial3D:
			(spr.mesh.material as StandardMaterial3D).albedo_color = spray_col

	if _smoke_left and _smoke_right:
		_smoke_left.emitting = smoke_allowed and skid_intensity > 0.20
		_smoke_right.emitting = smoke_allowed and skid_intensity > 0.20
	if _spray_left and _spray_right:
		var spraying := smoke_allowed and hspd > (7.0 if on_dirt else 12.0)
		_spray_left.emitting = spraying
		_spray_right.emitting = spraying

	if skid_marks != null:
		skid_marks.add_pair(to_global(_rear_left_local), to_global(_rear_right_local), right, skid_intensity)

	if drifting:
		current_drift_score += (slip_deg * 2.0 + hspd * 1.5) * delta * 8.5
		drift_distance_m += hspd * delta
		drift_combo_timer = 1.65
		drift_multiplier = clampi(1 + int(current_drift_score / 1100.0), 1, 5)
		boost_charge = minf(1.0, boost_charge + delta * 0.28)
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

	var brake_glow := 4.0 if (brk_in > 0.15 or hb_in) else 1.45
	for bm in _brake_materials:
		bm.emission_energy_multiplier = brake_glow

	var spd_kmh := hspd * 3.6
	if forward_speed < -0.5:
		gear = "R"
		_last_gear_int = -1
		rpm_norm = clampf(0.20 + absf(forward_speed) / MAX_REVERSE_MS * 0.72, 0.15, 0.95)
	elif spd_kmh < 2.0 and thr_in < 0.05:
		gear = "N"
		_last_gear_int = 0
		rpm_norm = lerpf(rpm_norm, 0.13, delta * 6.0)
	else:
		var gear_idx := 1
		var thresholds := [0.0, 34.0, 62.0, 94.0, 128.0, 162.0, 210.0]
		for g in range(1, 7):
			if spd_kmh >= thresholds[g - 1]:
				gear_idx = g
		if gear_idx > _last_gear_int and _last_gear_int > 0:
			if _audio_pop and not _muted:
				_audio_pop.play()
			if _audio_bov and not _muted and rpm_norm > 0.56 and _bov_cooldown <= 0.0:
				_audio_bov.pitch_scale = randf_range(0.95, 1.08)
				_audio_bov.play()
				_bov_cooldown = 0.65
			if chase_camera:
				chase_camera.add_bump(0.06)
		_last_gear_int = gear_idx
		gear = str(gear_idx)
		var lo: float = thresholds[gear_idx - 1]
		var hi: float = thresholds[gear_idx]
		var target_rpm := clampf(0.22 + (spd_kmh - lo) / maxf(1.0, hi - lo) * 0.70 + (0.07 if drifting else 0.0), 0.16, 0.98)
		rpm_norm = lerpf(rpm_norm, target_rpm, clampf(delta * 8.5, 0.0, 1.0))

	_bov_cooldown = maxf(0.0, _bov_cooldown - delta)
	if not _muted and _audio_bov and _prev_thr > 0.65 and thr_in < 0.12 and rpm_norm > 0.58 and _bov_cooldown <= 0.0:
		_audio_bov.pitch_scale = randf_range(0.92, 1.12)
		_audio_bov.play()
		_bov_cooldown = 0.85
	_prev_thr = thr_in

	if not _muted:
		# Quiet & calm when cruising slowly; builds into a real RB26DETT inline-6 twin-turbo howl under speed/throttle!
		var load_f := 0.45 + 0.55 * thr_in
		var mid_mix := clampf((rpm_norm - 0.16) / 0.54, 0.0, 1.0)
		var high_mix := pow(clampf((rpm_norm - 0.28) / 0.68, 0.0, 1.0), 1.35)
		if _audio_idle:
			_audio_idle.pitch_scale = lerpf(0.86, 1.72, rpm_norm)
			_audio_idle.volume_db = lerpf(-20.0, -32.0, clampf(rpm_norm * 1.15, 0.0, 1.0))
		if _audio_mid:
			_audio_mid.pitch_scale = lerpf(0.68, 1.62, rpm_norm)
			var mid_db := lerpf(-44.0, -10.5, mid_mix * load_f)
			_audio_mid.volume_db = lerpf(_audio_mid.volume_db, mid_db, clampf(delta * 9.0, 0.0, 1.0))
		if _audio_high:
			_audio_high.pitch_scale = lerpf(0.68, 1.56, rpm_norm)
			var high_db := lerpf(-50.0, -7.2, high_mix * load_f)
			_audio_high.volume_db = lerpf(_audio_high.volume_db, high_db, clampf(delta * 9.0, 0.0, 1.0))
		if _audio_screech:
			var scr_vol := lerpf(-46.0, -12.5, skid_intensity) if skid_intensity > 0.18 else -58.0
			_audio_screech.volume_db = lerpf(_audio_screech.volume_db, scr_vol, clampf(delta * 10.0, 0.0, 1.0))
			_audio_screech.pitch_scale = lerpf(0.92, 1.16, clampf(spd_kmh / 115.0, 0.0, 1.0))
