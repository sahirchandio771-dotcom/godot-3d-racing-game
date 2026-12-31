extends Camera3D
class_name ChaseCamera

enum Mode { TITLE = 0, CHASE = 1, LOW = 2, HOOD = 3, ORBIT_360 = 4 }

@export var target_path: NodePath
@export var base_distance: float = 4.25 # Glued tightly behind rear bumper!
@export var base_height: float = 1.48
@export var look_height: float = 0.82
@export var look_ahead: float = 3.6
@export var base_fov: float = 58.0

var mode: int = Mode.TITLE
var orbit_yaw_deg: float = 205.0 # Start screen shows gorgeous rear-3/4 angle of Porsche + Fuji road!
var orbit_pitch_deg: float = 11.0
var orbit_dist: float = 5.4

var _target: Node3D
var _smoothed_yaw: float = 0.0
var _initialized: bool = false
var _shake: float = 0.0
var _title_time: float = 0.0

func _ready() -> void:
	if target_path != NodePath():
		_target = get_node_or_null(target_path) as Node3D
	fov = base_fov
	near = 0.20
	far = 2600.0
	current = true

func set_target(t: Node3D) -> void:
	_target = t
	_initialized = false

func set_distance(d: float) -> void:
	base_distance = clampf(d, 3.55, 6.8)

func set_mode(m: int) -> void:
	mode = m
	if m == Mode.CHASE or m == Mode.LOW or m == Mode.HOOD:
		_initialized = false
		fov = base_fov if m != Mode.LOW else 62.0

func cycle_drive_mode() -> int:
	match mode:
		Mode.CHASE:
			mode = Mode.LOW
		Mode.LOW:
			mode = Mode.HOOD
		Mode.HOOD:
			mode = Mode.ORBIT_360
			orbit_yaw_deg = 160.0
			orbit_pitch_deg = 14.0
		_:
			mode = Mode.CHASE
			_initialized = false
	return mode

func get_mode_label() -> String:
	match mode:
		Mode.CHASE: return "CHASE"
		Mode.LOW: return "LOW"
		Mode.HOOD: return "HOOD"
		Mode.ORBIT_360: return "360°"
		_: return "TITLE"

func add_orbit_delta(dx_deg: float, dy_deg: float) -> void:
	orbit_yaw_deg = fposmod(orbit_yaw_deg + dx_deg, 360.0)
	orbit_pitch_deg = clampf(orbit_pitch_deg + dy_deg, 3.0, 62.0)

func set_orbit_angle_deg(deg: float) -> void:
	orbit_yaw_deg = fposmod(deg, 360.0)

func add_bump(amount: float) -> void:
	_shake = clampf(_shake + amount, 0.0, 0.25)

func snap_to_target() -> void:
	if _target == null:
		return
	var back := _target.global_transform.basis.z
	back.y = 0.0
	if back.length_squared() < 0.001:
		back = Vector3.BACK
	back = back.normalized()
	_smoothed_yaw = atan2(back.x, back.z)
	if mode == Mode.CHASE or mode == Mode.LOW:
		global_position = _target.global_position + back * base_distance + Vector3.UP * base_height
		look_at(_target.global_position - back * look_ahead + Vector3.UP * look_height, Vector3.UP)
	_initialized = true

func _physics_process(delta: float) -> void:
	if _target == null:
		return

	var car_pos := _target.global_position
	var car_back := _target.global_transform.basis.z
	car_back.y = 0.0
	if car_back.length_squared() < 0.001:
		car_back = Vector3.BACK
	car_back = car_back.normalized()
	var car_yaw := atan2(car_back.x, car_back.z)

	# 1. Cinematic Start Screen intro swoop around the R34 GT-R showing Fuji, sakura & village!
	if mode == Mode.TITLE:
		_title_time += delta
		var intro := 1.0 - pow(1.0 - clampf(_title_time / 2.8, 0.0, 1.0), 3.0)
		var sway_deg := lerpf(-48.0, 0.0, intro) + 9.0 * sin(_title_time * 0.34)
		var yaw_rad := car_yaw + deg_to_rad(sway_deg)
		var d := lerpf(6.8, 4.95, intro)
		var h := lerpf(1.22, 1.62, intro) + 0.08 * sin(_title_time * 0.45)
		var off := Vector3(sin(yaw_rad) * d, h, cos(yaw_rad) * d)
		global_position = car_pos + off
		var look_ahead_m := lerpf(1.2, 4.4, intro)
		look_at(car_pos - car_back * look_ahead_m + Vector3.UP * 0.72, Vector3.UP)
		fov = lerpf(50.0, 56.0, intro)
		return

	# 2. Full 360-degree Inspect Orbit camera around car (drag or slider!)
	if mode == Mode.ORBIT_360:
		var yaw_rad := car_yaw + deg_to_rad(orbit_yaw_deg - 180.0)
		var pitch_rad := deg_to_rad(orbit_pitch_deg)
		var horiz := cos(pitch_rad) * orbit_dist
		var vert := sin(pitch_rad) * orbit_dist + 0.65
		var off := Vector3(sin(yaw_rad) * horiz, vert, cos(yaw_rad) * horiz)
		var desired := car_pos + off
		global_position = global_position.lerp(desired, clampf(delta * 14.0, 0.0, 1.0))
		look_at(car_pos + Vector3.UP * 0.68, Vector3.UP)
		fov = lerpf(fov, 54.0, clampf(delta * 8.0, 0.0, 1.0))
		return

	# 3. Hood / Bumper adrenaline view
	if mode == Mode.HOOD:
		var hood_pos := car_pos - car_back * 0.45 + Vector3.UP * 1.14
		global_position = hood_pos
		look_at(car_pos - car_back * 16.0 + Vector3.UP * 0.92, Vector3.UP)
		fov = lerpf(fov, 64.0, clampf(delta * 6.0, 0.0, 1.0))
		return

	# 4. GLUED-TIGHT CHASE / LOW CAM (ZERO speed lag pullback — stays locked close to the Porsche even at 190 km/h!)
	if not _initialized:
		snap_to_target()
		return

	var drift_side := 0.0
	var is_drifting := false
	if _target.has_method("get_velocity_world"):
		var vel: Vector3 = _target.call("get_velocity_world")
		var horiz := Vector3(vel.x, 0.0, vel.z)
		if horiz.length() > 7.0:
			var travel_back := -horiz.normalized()
			car_back = car_back.lerp(travel_back, 0.22).normalized()
	if _target.has_method("get_drift_angle_rad"):
		drift_side = clampf(float(_target.call("get_drift_angle_rad")), -0.75, 0.75)
	if _target.has_method("is_drifting"):
		is_drifting = bool(_target.call("is_drifting"))

	var target_yaw := atan2(car_back.x, car_back.z)
	# Tight snappy yaw tracking so car stays solidly centered
	_smoothed_yaw = lerp_angle(_smoothed_yaw, target_yaw, clampf(delta * 8.8, 0.0, 1.0))

	var back_dir := Vector3(sin(_smoothed_yaw), 0.0, cos(_smoothed_yaw))
	var right_dir := Vector3(cos(_smoothed_yaw), 0.0, -sin(_smoothed_yaw))

	# Rigid distance locked directly to car_pos — NEVER lags behind during acceleration!
	var d := base_distance if mode == Mode.CHASE else maxf(3.5, base_distance - 0.55)
	var h := base_height if mode == Mode.CHASE else 1.16
	var side_off := clampf(-drift_side * 0.34, -0.32, 0.32) if is_drifting else 0.0

	global_position = car_pos + back_dir * d + right_dir * side_off + Vector3.UP * h
	if _shake > 0.001:
		global_position += Vector3(randf_range(-_shake, _shake), randf_range(-_shake, _shake) * 0.5, 0.0) * 0.28
		_shake = maxf(0.0, _shake - delta * 2.2)

	var look_pt := car_pos - back_dir * look_ahead + right_dir * (side_off * -0.2) + Vector3.UP * look_height
	look_at(look_pt, Vector3.UP)

	# Keep FOV rock-steady (tiny 2-degree punch only when drifting, NO pulling car far away!)
	var target_fov := (base_fov if mode == Mode.CHASE else 61.0) + (2.5 if is_drifting else 0.0)
	fov = lerpf(fov, target_fov, clampf(delta * 6.0, 0.0, 1.0))
