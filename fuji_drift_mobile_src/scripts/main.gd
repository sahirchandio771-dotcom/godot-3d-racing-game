extends Node3D

@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var sun_light: DirectionalLight3D = $SunLight
@onready var track_builder: TrackBuilder = $TrackBuilder
@onready var skid_marks: SkidMarks = $SkidMarks
@onready var car: CarController = $Car
@onready var chase_cam: ChaseCamera = $ChaseCamera
@onready var hud: HUDController = $HUD

var settings: GraphicsSettings

func _ready() -> void:
	settings = GraphicsSettings.new()
	settings.name = "GraphicsSettings"
	settings.load_settings()
	add_child(settings)

	_setup_sky_and_lighting()

	# Build Fuji countryside loop & place ALL user downloaded 3D models
	track_builder.build_world()

	# Connect car -> track, skid marks, chase camera
	car.track_builder = track_builder
	car.skid_marks = skid_marks
	car.chase_camera = chase_cam
	car.set_paint_color(settings.get_paint_color())
	car.set_muted(settings.muted)
	car.reset_to_spawn(track_builder.get_spawn_transform())

	# Configure close Fuji Drift chase camera (~25% screen width!)
	chase_cam.set_target(car)
	chase_cam.set_distance(settings.camera_distance)
	chase_cam.snap_to_target()

	# Wire HUD & settings signals
	hud.bind(car, settings)
	hud.restart_requested.connect(_on_restart)
	hud.quality_selected.connect(_on_quality_selected)
	hud.camera_distance_changed.connect(_on_camera_dist_changed)
	hud.paint_selected.connect(_on_paint_selected)
	hud.mute_toggled.connect(_on_mute_toggled)

	_apply_graphics()

func _setup_sky_and_lighting() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY

	var sky := Sky.new()
	var sky_mat := PanoramaSkyMaterial.new()
	sky_mat.panorama = load("res://assets/textures/cloud_sky.jpg") as Texture2D
	sky_mat.energy_multiplier = 1.08
	sky.sky_material = sky_mat
	env.sky = sky

	# Bright Fuji morning ambient fill
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.76, 0.85, 0.96)
	env.ambient_light_sky_contribution = 0.72
	env.ambient_light_energy = 0.78

	# Atmospheric blue-white mountain haze
	env.fog_enabled = true
	env.fog_light_color = Color(0.78, 0.86, 0.94)
	env.fog_density = 0.0017
	env.fog_sky_affect = 0.14

	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.25
	env.glow_bloom = 0.10
	world_env.environment = env

	# Morning sun positioned front-left casting golden-white light & realistic shadows toward right
	sun_light.light_color = Color(1.0, 0.95, 0.86)
	sun_light.light_energy = 1.38
	sun_light.rotation_degrees = Vector3(-34.0, -28.0, 0.0)
	sun_light.shadow_enabled = true
	sun_light.shadow_bias = 0.06
	sun_light.shadow_normal_bias = 1.2
	sun_light.directional_shadow_max_distance = 85.0

func _apply_graphics() -> void:
	settings.apply_to_scene(
		sun_light,
		world_env,
		track_builder.grass_container,
		track_builder.petals_particles,
		track_builder.extra_trees_container,
		get_viewport()
	)
	car.set_smoke_enabled(settings.quality != GraphicsSettings.Quality.LOW)

func _on_restart() -> void:
	car.reset_to_spawn(track_builder.get_spawn_transform())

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
