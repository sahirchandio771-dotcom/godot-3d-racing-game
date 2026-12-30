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

	track_builder.build_world()

	car.track_builder = track_builder
	car.skid_marks = skid_marks
	car.chase_camera = chase_cam
	car.controls_locked = true # Parked hero car for live Start Screen!
	car.set_paint_color(settings.get_paint_color())
	car.set_muted(settings.muted)
	car.reset_to_spawn(track_builder.get_spawn_transform())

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

	_apply_graphics()

func _process(_delta: float) -> void:
	if track_builder and chase_cam:
		track_builder.update_planar_reflection(chase_cam)

func _setup_sky_and_lighting() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY

	var sky := Sky.new()
	var sky_mat := PanoramaSkyMaterial.new()
	sky_mat.panorama = load("res://assets/textures/cloud_sky.jpg") as Texture2D
	sky_mat.energy_multiplier = 0.88
	sky.sky_material = sky_mat
	env.sky = sky
	# Align crisp blue sky, fluffy cumulus clouds & glowing morning sun right ahead (-Z)!
	env.sky_rotation = Vector3(0.0, deg_to_rad(92.0), 0.0)

	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.56, 0.70, 0.88)
	env.ambient_light_sky_contribution = 0.65
	env.ambient_light_energy = 0.36

	env.fog_enabled = true
	env.fog_light_color = Color(0.60, 0.76, 0.92)
	env.fog_density = 0.0011
	env.fog_sky_affect = 0.06

	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.86
	env.glow_enabled = false
	world_env.environment = env

	sun_light.light_color = Color(1.0, 0.94, 0.82)
	sun_light.light_energy = 0.96
	sun_light.rotation_degrees = Vector3(-34.0, -24.0, 0.0)
	sun_light.shadow_enabled = true
	sun_light.shadow_bias = 0.04
	sun_light.shadow_normal_bias = 1.1
	sun_light.shadow_blur = 1.6
	sun_light.directional_shadow_max_distance = 135.0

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

func _on_start_game() -> void:
	car.controls_locked = false
	chase_cam.set_mode(ChaseCamera.Mode.CHASE)
	chase_cam.snap_to_target()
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
