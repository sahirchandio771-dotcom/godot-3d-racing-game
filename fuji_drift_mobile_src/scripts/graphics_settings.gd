extends Node
class_name GraphicsSettings

signal settings_changed

enum Quality { LOW = 0, MEDIUM = 1, HIGH = 2 }

const SAVE_PATH := "user://fuji_drift_settings.cfg"

var quality: int = Quality.MEDIUM
var camera_distance: float = 5.15 # Default puts Porsche ~23-25% screen width like Fuji Drift screenshot
var car_paint_index: int = 0 # 0=Original GT3 Red, 1=Fuji Blue, 2=Pearl White, 3=Midnight Silver
var muted: bool = false

const PAINT_OPTIONS := [
	{"name": "GT3 Red", "color": Color(0.84, 0.11, 0.05)},
	{"name": "Fuji Blue", "color": Color(0.11, 0.30, 0.78)},
	{"name": "Pearl White", "color": Color(0.92, 0.93, 0.95)},
	{"name": "Gunmetal", "color": Color(0.24, 0.27, 0.31)},
]

func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		quality = clampi(int(cfg.get_value("video", "quality", Quality.MEDIUM)), 0, 2)
		camera_distance = clampf(float(cfg.get_value("camera", "distance", 5.15)), 4.1, 7.6)
		car_paint_index = clampi(int(cfg.get_value("car", "paint", 0)), 0, PAINT_OPTIONS.size() - 1)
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
	camera_distance = clampf(d, 4.1, 7.6)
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

func apply_to_scene(sun: DirectionalLight3D, world_env: WorldEnvironment, grass_node: Node3D, petals: CPUParticles3D, extra_trees: Node3D, viewport: Viewport) -> void:
	if sun:
		match quality:
			Quality.LOW:
				sun.shadow_enabled = false
				sun.directional_shadow_max_distance = 50.0
			Quality.MEDIUM:
				sun.shadow_enabled = true
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
				sun.directional_shadow_max_distance = 85.0
				sun.shadow_blur = 0.8
			Quality.HIGH:
				sun.shadow_enabled = true
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
				sun.directional_shadow_max_distance = 135.0
				sun.shadow_blur = 1.2

	if world_env and world_env.environment:
		var env := world_env.environment
		match quality:
			Quality.LOW:
				env.fog_enabled = true
				env.fog_density = 0.0022
				env.glow_enabled = false
				env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
			Quality.MEDIUM:
				env.fog_enabled = true
				env.fog_density = 0.0017
				env.glow_enabled = true
				env.glow_intensity = 0.25
				env.glow_bloom = 0.10
				env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
			Quality.HIGH:
				env.fog_enabled = true
				env.fog_density = 0.0014
				env.glow_enabled = true
				env.glow_intensity = 0.35
				env.glow_bloom = 0.16
				env.tonemap_mode = Environment.TONE_MAPPER_ACES

	if grass_node:
		grass_node.visible = (quality != Quality.LOW)
	if petals:
		petals.emitting = (quality != Quality.LOW)
		petals.amount = 36 if quality == Quality.MEDIUM else 64
	if extra_trees:
		extra_trees.visible = true

	if viewport:
		match quality:
			Quality.LOW:
				viewport.scaling_3d_scale = 0.72
			Quality.MEDIUM:
				viewport.scaling_3d_scale = 0.85
			Quality.HIGH:
				viewport.scaling_3d_scale = 1.0
