extends Node3D

@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var sun_light: DirectionalLight3D = $SunLight
@onready var track_builder: TrackBuilder = $TrackBuilder
@onready var skid_marks: SkidMarks = $SkidMarks
@onready var car: CarController = $Car
@onready var chase_cam: ChaseCamera = $ChaseCamera
@onready var hud: HUDController = $HUD

var settings: GraphicsSettings
var _sky_mat: ShaderMaterial
var _env: Environment
var _rain_particles: CPUParticles3D
var _time_mode: int = 0 # 0 = Morning, 1 = Sunset, 2 = Night
var _rain_enabled: bool = false
var _headlights: Array[SpotLight3D] = []
var _refl_tick: int = 0

func _ready() -> void:
	settings = GraphicsSettings.new()
	settings.name = "GraphicsSettings"
	settings.load_settings()
	add_child(settings)

	_setup_sky_and_lighting()

	track_builder.build_world()

	car.track_builder = track_builder
	car.skid_marks = skid_marks
	car.chase_camera = chase_cam
	car.controls_locked = true
	car.set_paint_color(settings.get_paint_color())
	car.set_muted(settings.muted)
	car.reset_to_spawn(track_builder.get_spawn_transform())
	_setup_car_headlights()
	_setup_rain_particles()

	chase_cam.set_target(car)
	chase_cam.set_distance(settings.camera_distance)
	chase_cam.set_mode(ChaseCamera.Mode.TITLE)

	hud.bind(car, settings, chase_cam, track_builder)
	hud.start_game_requested.connect(_on_start_game)
	hud.restart_requested.connect(_on_restart)
	hud.clean_car_requested.connect(func(): car.clean_car())
	hud.quality_selected.connect(_on_quality_selected)
	hud.camera_distance_changed.connect(_on_camera_dist_changed)
	hud.paint_selected.connect(_on_paint_selected)
	hud.mute_toggled.connect(_on_mute_toggled)
	hud.camera_cycle_requested.connect(_on_camera_cycle)
	hud.orbit_drag.connect(func(dx: float, dy: float): chase_cam.add_orbit_delta(dx, dy))
	hud.orbit_angle_set.connect(func(deg: float): chase_cam.set_orbit_angle_deg(deg))
	if hud.has_signal("time_cycle_requested"):
		hud.connect("time_cycle_requested", _on_time_cycle)
	if hud.has_signal("rain_toggle_requested"):
		hud.connect("rain_toggle_requested", _on_rain_toggle)

	_apply_graphics()
	_apply_time_and_weather()

func _process(_delta: float) -> void:
	if track_builder and chase_cam and settings and settings.quality != GraphicsSettings.Quality.LOW:
		_refl_tick = (_refl_tick + 1) & 1
		if settings.quality == GraphicsSettings.Quality.HIGH or _refl_tick == 0:
			track_builder.update_planar_reflection(chase_cam)
	if _rain_particles and chase_cam and _rain_particles.emitting:
		_rain_particles.global_position = chase_cam.global_position + Vector3(0.0, 9.0, 0.0) - chase_cam.global_transform.basis.z * 8.0

func _setup_sky_and_lighting() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY

	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_PERLIN
	noise.frequency = 0.0085
	noise.fractal_octaves = 4
	var noise_tex := NoiseTexture2D.new()
	noise_tex.width = 512
	noise_tex.height = 512
	noise_tex.seamless = true
	noise_tex.noise = noise

	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = load("res://shaders/cdw_sky.gdshader") as Shader
	_sky_mat.set_shader_parameter("cloud_noise", noise_tex)
	_sky_mat.set_shader_parameter("cloud_coverage", 0.44)
	_sky_mat.set_shader_parameter("cloud_scale", 0.28)
	_sky_mat.set_shader_parameter("cloud_wind", Vector2(0.0055, 0.0022))

	var sky := Sky.new()
	sky.sky_material = _sky_mat
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	_env.sky = sky

	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.fog_enabled = true
	_env.fog_sky_affect = 0.02
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.adjustment_enabled = true
	_env.adjustment_brightness = 0.98
	_env.adjustment_contrast = 1.14
	_env.adjustment_saturation = 1.08
	_env.glow_enabled = false
	world_env.environment = _env

	sun_light.shadow_enabled = true
	sun_light.shadow_bias = 0.03
	sun_light.shadow_normal_bias = 0.85
	sun_light.shadow_blur = 0.0
	sun_light.directional_shadow_max_distance = 115.0

func _setup_car_headlights() -> void:
	for side_x in [-0.62, 0.62]:
		var sl := SpotLight3D.new()
		sl.name = "R34Headlight"
		sl.position = Vector3(side_x, 0.62, -2.18)
		sl.light_color = Color(1.0, 0.96, 0.86)
		sl.light_energy = 5.5
		sl.spot_range = 42.0
		sl.spot_angle = 32.0
		sl.spot_attenuation = 1.15
		sl.visible = false
		car.add_child(sl)
		_headlights.append(sl)

func _setup_rain_particles() -> void:
	_rain_particles = CPUParticles3D.new()
	_rain_particles.name = "RainFX"
	_rain_particles.amount = 180
	_rain_particles.lifetime = 0.65
	_rain_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain_particles.emission_box_extents = Vector3(18.0, 2.0, 18.0)
	_rain_particles.direction = Vector3(0.10, -1.0, 0.0)
	_rain_particles.spread = 3.0
	_rain_particles.initial_velocity_min = 24.0
	_rain_particles.initial_velocity_max = 30.0
	_rain_particles.gravity = Vector3.ZERO
	_rain_particles.emitting = false
	var qm := BoxMesh.new()
	qm.size = Vector3(0.024, 0.95, 0.024)
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.albedo_color = Color(0.78, 0.86, 0.98, 0.44)
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.material = rmat
	_rain_particles.mesh = qm
	add_child(_rain_particles)

func _apply_time_and_weather() -> void:
	var sun_rot := Vector3(-26.0, -54.0, 0.0)
	var sun_col := Color(1.0, 0.91, 0.74)
	var sun_en := 1.62
	var amb_col := Color(0.28, 0.40, 0.64)
	var amb_en := 0.28
	var fog_col := Color(0.58, 0.70, 0.86)
	var fog_d := 0.00048
	var zenith := Color(0.16, 0.40, 0.85)
	var horizon := Color(0.68, 0.82, 0.96)
	var glow_col := Color(1.0, 0.90, 0.72)
	var glow_str := 0.55
	var c_light := Color(1.0, 1.0, 1.0)
	var c_shadow := Color(0.54, 0.60, 0.72)
	var night_amt := 0.0
	var sky_en := 1.0
	var cov := 0.44
	var exp_v := 0.96
	var fuji_amb := 1.0
	var hl_on := false

	if _time_mode == 1: # SUNSET
		sun_rot = Vector3(-11.0, -32.0, 0.0)
		sun_col = Color(1.0, 0.58, 0.28)
		sun_en = 1.48
		amb_col = Color(0.46, 0.28, 0.34)
		amb_en = 0.26
		fog_col = Color(0.84, 0.52, 0.36)
		fog_d = 0.00062
		zenith = Color(0.16, 0.22, 0.48)
		horizon = Color(0.98, 0.48, 0.24)
		glow_col = Color(1.0, 0.45, 0.16)
		glow_str = 0.95
		c_light = Color(1.0, 0.62, 0.38)
		c_shadow = Color(0.36, 0.26, 0.38)
		exp_v = 1.02
		fuji_amb = 0.95
		hl_on = true
	elif _time_mode == 2: # NIGHT
		sun_rot = Vector3(-34.0, 42.0, 0.0)
		sun_col = Color(0.54, 0.68, 0.96)
		sun_en = 0.88
		amb_col = Color(0.20, 0.28, 0.48)
		amb_en = 0.85
		fog_col = Color(0.08, 0.12, 0.22)
		fog_d = 0.00058
		zenith = Color(0.03, 0.05, 0.13)
		horizon = Color(0.11, 0.16, 0.28)
		glow_col = Color(0.32, 0.44, 0.72)
		glow_str = 0.30
		c_light = Color(0.18, 0.22, 0.32)
		c_shadow = Color(0.05, 0.07, 0.11)
		night_amt = 1.0
		sky_en = 1.05
		exp_v = 1.65
		fuji_amb = 0.62
		hl_on = true

	if _rain_enabled:
		cov = 0.78
		sun_en *= 0.56
		fog_d += 0.00065
		fog_col = fog_col.lerp(Color(0.42, 0.46, 0.52), 0.55)
		c_light = c_light.lerp(Color(0.58, 0.62, 0.68), 0.55)
		c_shadow = c_shadow.lerp(Color(0.24, 0.27, 0.32), 0.55)
		zenith = zenith.lerp(Color(0.26, 0.30, 0.36), 0.65)
		horizon = horizon.lerp(Color(0.50, 0.54, 0.60), 0.65)
		hl_on = true

	sun_light.rotation_degrees = sun_rot
	sun_light.light_color = sun_col
	sun_light.light_energy = sun_en
	var sdir := -sun_light.global_transform.basis.z
	if _sky_mat:
		_sky_mat.set_shader_parameter("sun_direction", sdir.normalized())
		_sky_mat.set_shader_parameter("moon_direction", Vector3(-0.34, 0.48, -0.80).normalized())
		_sky_mat.set_shader_parameter("zenith_color", zenith)
		_sky_mat.set_shader_parameter("horizon_color", horizon)
		_sky_mat.set_shader_parameter("sun_glow_color", glow_col)
		_sky_mat.set_shader_parameter("sun_glow_strength", glow_str)
		_sky_mat.set_shader_parameter("cloud_light_color", c_light)
		_sky_mat.set_shader_parameter("cloud_shadow_color", c_shadow)
		_sky_mat.set_shader_parameter("cloud_coverage", cov)
		_sky_mat.set_shader_parameter("night_amount", night_amt)
		_sky_mat.set_shader_parameter("sky_energy", sky_en)
	if _env:
		_env.ambient_light_color = amb_col
		_env.ambient_light_energy = amb_en
		_env.fog_light_color = fog_col
		_env.fog_density = fog_d
		_env.tonemap_exposure = exp_v
	if track_builder and track_builder.fuji_mat:
		track_builder.fuji_mat.set_shader_parameter("sun_dir", sdir.normalized())
		track_builder.fuji_mat.set_shader_parameter("sun_tint", sun_col)
		track_builder.fuji_mat.set_shader_parameter("haze_color", fog_col)
		track_builder.fuji_mat.set_shader_parameter("ambient_scale", fuji_amb)
	if track_builder and track_builder.has_method("set_puddle_strength"):
		var base_wet := 0.34 if settings.quality == GraphicsSettings.Quality.LOW else (0.68 if settings.quality == GraphicsSettings.Quality.MEDIUM else 0.78)
		track_builder.call("set_puddle_strength", 0.94 if _rain_enabled else base_wet)
	if _rain_particles:
		_rain_particles.emitting = _rain_enabled
	for hl in _headlights:
		hl.visible = hl_on
	if hud.has_method("update_env_labels"):
		var t_names := ["DAY", "SUNSET", "NIGHT"]
		hud.call("update_env_labels", t_names[_time_mode], _rain_enabled)

func _on_time_cycle() -> void:
	_time_mode = (_time_mode + 1) % 3
	_apply_time_and_weather()

func _on_rain_toggle() -> void:
	_rain_enabled = not _rain_enabled
	_apply_time_and_weather()

func _apply_graphics() -> void:
	settings.apply_to_scene(
		sun_light,
		world_env,
		track_builder.grass_container,
		track_builder.petals_particles,
		track_builder.extra_trees_container,
		track_builder,
		get_viewport()
	)
	car.set_smoke_enabled(settings.quality != GraphicsSettings.Quality.LOW)
	_apply_time_and_weather()

func _on_start_game() -> void:
	car.controls_locked = false
	chase_cam.set_mode(ChaseCamera.Mode.CHASE)
	hud.update_camera_label(chase_cam.get_mode_label())

func _on_camera_cycle() -> void:
	chase_cam.cycle_drive_mode()
	hud.update_camera_label(chase_cam.get_mode_label())

func _on_restart() -> void:
	car.reset_to_spawn(track_builder.get_spawn_transform())
	if hud.in_title:
		car.controls_locked = true
		chase_cam.set_mode(ChaseCamera.Mode.TITLE)

func _on_quality_selected(q: int) -> void:
	settings.set_quality(q)
	_apply_graphics()

func _on_camera_dist_changed(d: float) -> void:
	settings.set_camera_distance(d)
	chase_cam.set_distance(d)

func _on_paint_selected(idx: int) -> void:
	settings.set_car_paint(idx)
	car.set_paint_color(settings.get_paint_color())

func _on_mute_toggled(m: bool) -> void:
	car.set_muted(m)
