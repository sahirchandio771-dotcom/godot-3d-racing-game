extends Camera3D
class_name ChaseCamera

@export var target_path: NodePath
@export var base_distance: float = 5.15 # Car spans ~23-25% screen width like Fuji Drift screenshot
@export var base_height: float = 1.78
@export var look_height: float = 0.92
@export var look_ahead: float = 3.2
@export var base_fov: float = 60.0
@export var max_fov: float = 70.0
@export var follow_stiffness: float = 8.5
@export var rot_stiffness: float = 5.8

var _target: Node3D
var _smoothed_yaw: float = 0.0
var _initialized: bool = false
var _shake: float = 0.0

func _ready() -> void:
	if target_path != NodePath():
		_target = get_node_or_null(target_path) as Node3D
	fov = base_fov
	near = 0.25
	far = 2600.0
	current = true

func set_target(t: Node3D) -> void:
	_target = t
	_initialized = false

func set_distance(d: float) -> void:
	base_distance = clampf(d, 4.1, 7.6)

func add_bump(amount: float) -> void:
	_shake = clampf(_shake + amount, 0.0, 0.35)

func snap_to_target() -> void:
	if _target == null:
		return
	var back := _target.global_transform.basis.z
	back.y = 0.0
	if back.length_squared() < 0.001:
		back = Vector3.BACK
	back = back.normalized()
	_smoothed_yaw = atan2(back.x, back.z)
	global_position = _target.global_position + back * base_distance + Vector3.UP * base_height
	look_at(_target.global_position - back * look_ahead + Vector3.UP * look_height, Vector3.UP)
	_initialized = true

func _physics_process(delta: float) -> void:
	if _target == null:
		return
	if not _initialized:
		snap_to_target()
		return

	var car_back := _target.global_transform.basis.z
	car_back.y = 0.0
	if car_back.length_squared() < 0.001:
		car_back = Vector3.BACK
	car_back = car_back.normalized()

	var speed_norm := 0.0
	var drift_side := 0.0
	var is_drifting := false
	if _target.has_method("get_speed_kmh"):
		speed_norm = clampf(float(_target.call("get_speed_kmh")) / 185.0, 0.0, 1.0)
	if _target.has_method("get_velocity_world"):
		var vel: Vector3 = _target.call("get_velocity_world")
		var horiz := Vector3(vel.x, 0.0, vel.z)
		if horiz.length() > 6.5:
			# Blend slightly between car heading and travel vector for cinematic drift swing
			var travel_back := -horiz.normalized()
			car_back = car_back.lerp(travel_back, 0.28).normalized()
	if _target.has_method("get_drift_angle_rad"):
		drift_side = clampf(float(_target.call("get_drift_angle_rad")), -0.85, 0.85)
	if _target.has_method("is_drifting"):
		is_drifting = bool(_target.call("is_drifting"))

	var target_yaw := atan2(car_back.x, car_back.z)
	_smoothed_yaw = lerp_angle(_smoothed_yaw, target_yaw, clampf(rot_stiffness * delta, 0.0, 1.0))

	var back_dir := Vector3(sin(_smoothed_yaw), 0.0, cos(_smoothed_yaw))
	var right_dir := Vector3(cos(_smoothed_yaw), 0.0, -sin(_smoothed_yaw))

	# Camera subtly widens on high speed/drifts while staying close to rear bumper
	var dyn_dist := base_distance + speed_norm * 0.42 + (0.28 if is_drifting else 0.0)
	var dyn_height := base_height + speed_norm * 0.10 + (base_distance - 5.15) * 0.16
	var side_offset := clampf(-drift_side * 0.48, -0.42, 0.42)

	var desired_pos := _target.global_position + back_dir * dyn_dist + right_dir * side_offset + Vector3.UP * dyn_height
	global_position = global_position.lerp(desired_pos, clampf(follow_stiffness * delta, 0.0, 1.0))

	if _shake > 0.001:
		global_position += Vector3(
			randf_range(-_shake, _shake),
			randf_range(-_shake, _shake) * 0.6,
			0.0
		) * 0.38
		_shake = maxf(0.0, _shake - delta * 1.9)

	var look_pt := _target.global_position - back_dir * look_ahead + right_dir * (side_offset * -0.25) + Vector3.UP * look_height
	look_at(look_pt, Vector3.UP)

	var target_fov := lerpf(base_fov, max_fov, speed_norm * 0.8 + (0.18 if is_drifting else 0.0))
	fov = lerpf(fov, target_fov, clampf(delta * 5.0, 0.0, 1.0))
