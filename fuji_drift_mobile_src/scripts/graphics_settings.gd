extends Node
class_name GraphicsSettings

signal settings_changed

enum Quality { LOW = 0, MEDIUM = 1, HIGH = 2 }

const SAVE_PATH := "user://fuji_drift_settings.cfg"

# Default MEDIUM: ultra-smooth 30-60 FPS on mid-range Android with crisp graphics & zero duplicate SubViewport lag!
var quality: int = Quality.MEDIUM
var camera_distance: float = 4.25
var car_paint_index: int = 1 # 1 = Fuji Blue
var muted: bool = false

const PAINT_OPTIONS := [
	{"name": "Nismo Red", "color": Color(0.78, 0.08, 0.04)},
	{"name": "Bayside Blue", "color": Color(0.025, 0.125, 0.56)},
	{"name": "Pearl White", "color": Color(0.88, 0.90, 0.93)},
	{"name": "Gunmetal", "color": Color(0.18, 0.21, 0.25)},
]

func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		quality = clampi(int(cfg.get_value("video", "quality", Quality.MEDIUM)), 0, 2)
		camera_distance = clampf(float(cfg.get_value("camera", "distance", 4.25)), 3.55, 6.8)
		car_paint_index = clampi(int(cfg.get_value("car", "paint", 1)), 0, PAINT_OPTIONS.size() - 1)
		muted = bool(cfg.get_value("audio", "muted", false))

func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("video", "quality", quality)
	cfg.set_value("camera", "distance", camera_distance)
	cfg.set_value("car", "paint", car_paint_index)
	cfg.set_value("audio", "muted", muted)
	cfg.save(SAVE_PATH)

func set_quality(q: int) -> void:
	quality = clampi(q, 0, 2)
	save_settings()
	emit_signal("settings_changed")

func set_camera_distance(d: float) -> void:
	camera_distance = clampf(d, 3.55, 6.8)
	save_settings()
	emit_signal("settings_changed")

func set_car_paint(idx: int) -> void:
	car_paint_index = clampi(idx, 0, PAINT_OPTIONS.size() - 1)
	save_settings()
	emit_signal("settings_changed")

func set_muted(m: bool) -> void:
	muted = m
	save_settings()
	emit_signal("settings_changed")

func get_paint_color() -> Color:
	return PAINT_OPTIONS[car_paint_index]["color"]

func apply_to_scene(sun: DirectionalLight3D, world_env: WorldEnvironment, grass_node: Node3D, petals: CPUParticles3D, extra_trees: Node3D, track_builder: Node, viewport: Viewport) -> void:
	if sun:
		match quality:
			Quality.LOW:
				sun.shadow_enabled = false
			Quality.MEDIUM:
				sun.shadow_enabled = true
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
				sun.directional_shadow_max_distance = 92.0
				sun.shadow_blur = 0.0
			Quality.HIGH:
				sun.shadow_enabled = true
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
				sun.directional_shadow_max_distance = 128.0
				sun.shadow_blur = 1.0

	if world_env and world_env.environment:
		var env := world_env.environment
		env.glow_enabled = false
		env.tonemap_exposure = 0.96
		env.adjustment_enabled = true
		env.adjustment_brightness = 0.98
		env.adjustment_contrast = 1.18
		env.adjustment_saturation = 1.20
		match quality:
			Quality.LOW:
				env.fog_enabled = true
				env.fog_density = 0.00075
				env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
			Quality.MEDIUM:
				env.fog_enabled = true
				env.fog_density = 0.00058
				env.tonemap_mode = Environment.TONE_MAPPER_ACES
			Quality.HIGH:
				env.fog_enabled = true
				env.fog_density = 0.00046
				env.tonemap_mode = Environment.TONE_MAPPER_ACES

	if grass_node:
		grass_node.visible = (quality != Quality.LOW)
	if petals:
		petals.emitting = (quality != Quality.LOW)
		petals.amount = 34 if quality == Quality.MEDIUM else 64
	if extra_trees:
		extra_trees.visible = true

	# Planar SubViewport mirror renders scene twice -> enable ONLY on HIGH for smooth 30-60 FPS default!
	if track_builder and track_builder.has_method("set_planar_reflection_enabled"):
		track_builder.call("set_planar_reflection_enabled", quality == Quality.HIGH)
	if track_builder and track_builder.has_method("set_puddle_strength"):
		track_builder.call("set_puddle_strength", 0.16 if quality == Quality.LOW else (0.28 if quality == Quality.MEDIUM else 0.42))

	if viewport:
		match quality:
			Quality.LOW:
				viewport.scaling_3d_scale = 0.72
			Quality.MEDIUM:
				viewport.scaling_3d_scale = 0.85
			Quality.HIGH:
				viewport.scaling_3d_scale = 1.0
