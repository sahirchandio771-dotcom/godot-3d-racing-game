extends Node3D
class_name TrackBuilder

const ROAD_HALF_WIDTH := 6.2
const CURB_WIDTH := 0.44
const CURB_HEIGHT := 0.17
const RAIL_X := 6.52
const SAMPLE_STEP := 2.4
const RIVER_WATER_Y := -0.68
const DIRT_START_M := 420.0
const DIRT_END_M := 790.0

var curve: Curve3D
var samples: Array[Dictionary] = []
var total_length: float = 1.0

var grass_container: Node3D
var extra_trees_container: Node3D
var petals_particles: CPUParticles3D
var mist_particles: CPUParticles3D

var _road_mat: ShaderMaterial
var _dirt_road_mat: StandardMaterial3D
var _curb_mat: StandardMaterial3D
var _rail_mat: StandardMaterial3D
var _ground_mat: StandardMaterial3D
var _water_mat: ShaderMaterial
var fuji_mat: ShaderMaterial
var rain_particles: CPUParticles3D
var _pole_mat: StandardMaterial3D
var _wire_mat: StandardMaterial3D
var _rock_mat: StandardMaterial3D
var _wall_mat: StandardMaterial3D
var _wood_mat: StandardMaterial3D
var _trunk_mat: StandardMaterial3D
var _pine_mat: StandardMaterial3D
var _azalea_mat: StandardMaterial3D

var _grass_tex1: Texture2D
var _grass_tex2: Texture2D

var _refl_viewport: SubViewport
var _refl_cam: Camera3D
var _planar_enabled: bool = false

func build_world() -> void:
	_prepare_materials()
	_build_curve()
	_sample_curve()

	grass_container = Node3D.new()
	grass_container.name = "RoadsideGrass"
	add_child(grass_container)

	extra_trees_container = Node3D.new()
	extra_trees_container.name = "ForestTrees"
	add_child(extra_trees_container)

	_setup_planar_reflection()
	_build_road_and_curbs()
	_build_guardrails()
	_build_terrain_skirt()
	_build_river_channel()
	_build_utility_poles_and_wires()
	_build_user_downloaded_assets()
	_build_village_garden_walls()
	_build_reference_landmarks()
	_build_multimesh_foliage_and_rocks()
	_build_falling_sakura_petals()
	_build_morning_mist()

func _prepare_materials() -> void:
	var sky_tex := load("res://assets/textures/cloud_sky.jpg") as Texture2D

	_road_mat = ShaderMaterial.new()
	_road_mat.shader = load("res://shaders/road_wet_puddle.gdshader") as Shader
	_road_mat.set_shader_parameter("albedo_tex", load("res://assets/textures/road_village_albedo.jpg") as Texture2D)
	_road_mat.set_shader_parameter("roughness_tex", load("res://assets/textures/road_roughness.png") as Texture2D)
	_road_mat.set_shader_parameter("normal_tex", load("res://assets/textures/cdw/asphalt_02_nor_gl_1k.jpg") as Texture2D)
	_road_mat.set_shader_parameter("puddle_tex", load("res://assets/textures/road_puddles.png") as Texture2D)
	_road_mat.set_shader_parameter("sky_reflect_tex", sky_tex)
	_road_mat.set_shader_parameter("wet_strength", 0.72)
	_road_mat.set_shader_parameter("normal_strength", 1.25)

	# Real 1K PolyHaven gravel_road PBR for the forest mountain off-road trail!
	_dirt_road_mat = StandardMaterial3D.new()
	_dirt_road_mat.albedo_texture = load("res://assets/textures/cdw/gravel_road_diff_1k.jpg") as Texture2D
	_dirt_road_mat.albedo_color = Color(0.56, 0.48, 0.38)
	_dirt_road_mat.roughness = 0.90
	_dirt_road_mat.metallic = 0.0
	_dirt_road_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	_dirt_road_mat.normal_enabled = true
	_dirt_road_mat.normal_texture = load("res://assets/textures/cdw/gravel_road_nor_gl_1k.jpg") as Texture2D
	_dirt_road_mat.normal_scale = 1.25
	_dirt_road_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_curb_mat = StandardMaterial3D.new()
	_curb_mat.albedo_texture = load("res://assets/textures/curb_concrete.jpg") as Texture2D
	_curb_mat.albedo_color = Color(0.52, 0.52, 0.49)
	_curb_mat.roughness = 0.92

	# Weathered brushed galvanized metal guardrail
	_rail_mat = StandardMaterial3D.new()
	_rail_mat.albedo_texture = load("res://assets/textures/guardrail_metal.jpg") as Texture2D
	_rail_mat.albedo_color = Color(0.64, 0.66, 0.64)
	_rail_mat.metallic = 0.72
	_rail_mat.roughness = 0.36

	# Real 1K PolyHaven forrest_ground_01 PBR for authentic Japanese mountain moss & pine soil!
	_ground_mat = StandardMaterial3D.new()
	_ground_mat.albedo_texture = load("res://assets/textures/cdw/forrest_ground_01_diff_1k.jpg") as Texture2D
	_ground_mat.albedo_color = Color(0.52, 0.62, 0.44)
	_ground_mat.roughness = 0.96
	_ground_mat.metallic = 0.0
	_ground_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	_ground_mat.normal_enabled = true
	_ground_mat.normal_texture = load("res://assets/textures/cdw/forrest_ground_01_nor_gl_1k.jpg") as Texture2D
	_ground_mat.normal_scale = 1.15
	_ground_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_water_mat = ShaderMaterial.new()
	_water_mat.shader = load("res://shaders/water_river.gdshader") as Shader
	_water_mat.set_shader_parameter("normal_tex", load("res://assets/textures/water_normal.png") as Texture2D)
	_water_mat.set_shader_parameter("sky_reflect_tex", sky_tex)
	_water_mat.set_shader_parameter("use_planar", 0.0)

	_pole_mat = StandardMaterial3D.new()
	_pole_mat.albedo_color = Color(0.30, 0.24, 0.19)
	_pole_mat.roughness = 0.92
	_wire_mat = StandardMaterial3D.new()
	_wire_mat.albedo_color = Color(0.05, 0.05, 0.06)
	_wire_mat.roughness = 0.65

	# Real 1K PolyHaven rock_face PBR for river boulders!
	_rock_mat = StandardMaterial3D.new()
	_rock_mat.albedo_texture = load("res://assets/textures/cdw/rock_face_diff_1k.jpg") as Texture2D
	_rock_mat.normal_enabled = true
	_rock_mat.normal_texture = load("res://assets/textures/cdw/rock_face_nor_gl_1k.jpg") as Texture2D
	_rock_mat.normal_scale = 1.15
	_rock_mat.albedo_color = Color(0.72, 0.76, 0.74)
	_rock_mat.roughness = 0.84
	_rock_mat.metallic = 0.02

	_wall_mat = StandardMaterial3D.new()
	_wall_mat.albedo_texture = load("res://assets/textures/stone_wall.jpg") as Texture2D
	_wall_mat.normal_enabled = true
	_wall_mat.normal_texture = load("res://assets/textures/stone_wall_normal.png") as Texture2D
	_wall_mat.normal_scale = 1.25
	_wall_mat.roughness = 0.88

	_wood_mat = StandardMaterial3D.new()
	_wood_mat.albedo_color = Color(0.30, 0.19, 0.11)
	_wood_mat.roughness = 0.90

	_trunk_mat = StandardMaterial3D.new()
	_trunk_mat.albedo_color = Color(0.25, 0.17, 0.11)
	_trunk_mat.roughness = 0.96

	_pine_mat = StandardMaterial3D.new()
	_pine_mat.albedo_texture = load("res://assets/textures/pine_foliage.png") as Texture2D
	_pine_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_pine_mat.alpha_scissor_threshold = 0.40
	_pine_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_pine_mat.roughness = 0.90
	_pine_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED

	_azalea_mat = StandardMaterial3D.new()
	_azalea_mat.albedo_texture = load("res://assets/textures/azalea_bush.png") as Texture2D
	_azalea_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_azalea_mat.alpha_scissor_threshold = 0.40
	_azalea_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_azalea_mat.roughness = 0.86

	_grass_tex1 = load("res://assets/textures/grass_tuft.png") as Texture2D
	_grass_tex2 = load("res://assets/textures/grass_clump2.png") as Texture2D

func _setup_planar_reflection() -> void:
	# Fast 256x144 real-time planar mirror VP reflecting car, trees, houses, poles & Mount Fuji!
	# Rippled wet asphalt & lake Fresnel hide the lower pixel count while cutting mirror GPU cost 4x.
	_refl_viewport = SubViewport.new()
	_refl_viewport.name = "PlanarReflectionVP"
	_refl_viewport.size = Vector2i(256, 144)
	_refl_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_refl_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_refl_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_refl_viewport.handle_input_locally = false

	_refl_cam = Camera3D.new()
	_refl_cam.name = "PlanarMirrorCam"
	_refl_cam.cull_mask = 1
	_refl_cam.near = 0.35
	_refl_cam.far = 2200.0
	_refl_viewport.add_child(_refl_cam)
	add_child(_refl_viewport)

	var rt := _refl_viewport.get_texture()
	_water_mat.set_shader_parameter("planar_reflect_tex", rt)
	_water_mat.set_shader_parameter("use_planar", 0.0)
	_road_mat.set_shader_parameter("planar_reflect_tex", rt)
	_road_mat.set_shader_parameter("use_planar", 0.0)

func set_planar_reflection_enabled(enabled: bool) -> void:
	_planar_enabled = enabled
	if _refl_viewport:
		_refl_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE if enabled else SubViewport.UPDATE_DISABLED
	if _water_mat:
		_water_mat.set_shader_parameter("use_planar", 1.0 if enabled else 0.0)
	if _road_mat:
		_road_mat.set_shader_parameter("use_planar", 1.0 if enabled else 0.0)

func set_puddle_strength(strength: float) -> void:
	if _road_mat:
		_road_mat.set_shader_parameter("wet_strength", clampf(strength, 0.0, 1.0))

func update_planar_reflection(main_cam: Camera3D) -> void:
	if not _planar_enabled or main_cam == null or _refl_cam == null or _refl_viewport == null:
		return
	var pos := main_cam.global_position
	var fwd := -main_cam.global_transform.basis.z
	var up := main_cam.global_transform.basis.y
	# Mirror cleanly across the wet road puddle surface (y = 0.02) for razor-accurate R34 & scenery reflection!
	var plane_y := 0.02
	var mpos := Vector3(pos.x, 2.0 * plane_y - pos.y, pos.z)
	var mfwd := Vector3(fwd.x, -fwd.y, fwd.z).normalized()
	var mup := Vector3(-up.x, up.y, -up.z).normalized()
	_refl_cam.global_position = mpos
	_refl_cam.look_at(mpos + mfwd * 20.0, mup)
	_refl_cam.fov = main_cam.fov
	_refl_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

func _build_curve() -> void:
	curve = Curve3D.new()
	curve.bake_interval = 1.0
	# Scenic Japanese countryside + brown mountain off-road loop with natural flowing S-curves!
	var pts: Array[Vector3] = [
		Vector3(   0.0,  0.0,   20.0),
		Vector3(   0.0,  0.0,  -38.0),
		Vector3(  -4.0,  0.0,  -98.0), # Gentle scenic bend right down the riverside road!
		Vector3( -18.0,  0.6, -162.0),
		Vector3( -72.0,  2.5, -226.0),
		Vector3(-148.0,  6.2, -242.0),
		Vector3(-226.0, 10.6, -206.0), # Brown forest off-road mountain trail begins!
		Vector3(-262.0, 13.0, -124.0), # High Torii Gate forest pass!
		Vector3(-234.0, 10.2,  -36.0),
		Vector3(-164.0,  5.6,   28.0),
		Vector3(-124.0,  2.6,  100.0),
		Vector3( -64.0,  0.8,  128.0),
		Vector3(  -6.0,  0.1,   84.0),
	]
	for i in range(pts.size()):
		var prev: Vector3 = pts[(i - 1 + pts.size()) % pts.size()]
		var curr: Vector3 = pts[i]
		var nxt: Vector3 = pts[(i + 1) % pts.size()]
		var tangent: Vector3 = (nxt - prev).normalized() * (minf(curr.distance_to(prev), curr.distance_to(nxt)) * 0.34)
		if i == 0:
			tangent = Vector3(0.0, 0.0, -18.0)
		elif i == 1:
			tangent = Vector3(-0.8, 0.0, -20.0)
		curve.add_point(curr, -tangent, tangent)
	curve.add_point(pts[0], Vector3(0.0, 0.0, 18.0), Vector3(0.0, 0.0, -18.0))
	total_length = curve.get_baked_length()

func _sample_curve() -> void:
	samples.clear()
	var count := int(floor(total_length / SAMPLE_STEP))
	for i in range(count):
		var d := float(i) * SAMPLE_STEP
		var p := curve.sample_baked(d, true)
		var p_next := curve.sample_baked(fmod(d + 1.2, total_length), true)
		var fwd := (p_next - p).normalized()
		var right := fwd.cross(Vector3.UP).normalized()
		var up := right.cross(fwd).normalized()
		samples.append({"pos": p, "fwd": fwd, "right": right, "up": up, "dist": d, "progress": d / total_length})

func get_spawn_transform() -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.0))

func get_sample_at_dist(d: float) -> Dictionary:
	var wd := fposmod(d, total_length)
	return samples[clampi(int(round(wd / SAMPLE_STEP)) % samples.size(), 0, samples.size() - 1)]

func is_dist_dirt(d: float) -> bool:
	return d >= DIRT_START_M and d <= DIRT_END_M

func is_on_dirt_trail(world_pos: Vector3) -> bool:
	var st := query_road_state(world_pos)
	return is_dist_dirt(float(st["dist"]))

func query_road_state(world_pos: Vector3) -> Dictionary:
	var best_idx := 0
	var best_d2 := 1e18
	for i in range(samples.size()):
		var p: Vector3 = samples[i]["pos"]
		var dx := world_pos.x - p.x
		var dz := world_pos.z - p.z
		var d2 := dx * dx + dz * dz
		if d2 < best_d2:
			best_d2 = d2
			best_idx = i
	var s0: Dictionary = samples[best_idx]
	var s_prev: Dictionary = samples[(best_idx - 1 + samples.size()) % samples.size()]
	var s_next: Dictionary = samples[(best_idx + 1) % samples.size()]
	var seg_vec: Vector3 = s_next["pos"] - s_prev["pos"]
	var seg_dir := seg_vec / maxf(0.001, seg_vec.length())
	var rel: Vector3 = world_pos - s0["pos"]
	var road_pt: Vector3 = s0["pos"] + seg_dir * clampf(rel.dot(seg_dir), -SAMPLE_STEP, SAMPLE_STEP)
	var right: Vector3 = seg_dir.cross(Vector3.UP).normalized()
	var normal: Vector3 = right.cross(seg_dir).normalized()
	if normal.y < 0.0: normal = -normal
	return {
		"point": road_pt,
		"forward": seg_dir,
		"right": right,
		"normal": normal,
		"lateral": (world_pos - road_pt).dot(right),
		"progress": float(s0["progress"]),
		"dist": float(s0["dist"]),
	}

func _build_road_and_curbs() -> void:
	var st_asp := SurfaceTool.new()
	st_asp.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_dirt := SurfaceTool.new()
	st_dirt.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_curb := SurfaceTool.new()
	st_curb.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := samples.size()
	var tile_len := 10.2

	for i in range(n):
		var s0 := samples[i]
		var s1 := samples[(i + 1) % n]
		var p0: Vector3 = s0["pos"]; var r0: Vector3 = s0["right"]
		var p1: Vector3 = s1["pos"]; var r1: Vector3 = s1["right"]
		var v0 := float(s0["dist"]) / tile_len
		var v1 := (float(s1["dist"]) if i + 1 < n else total_length) / tile_len
		var dirt := is_dist_dirt(float(s0["dist"]))

		var l0 := p0 - r0 * ROAD_HALF_WIDTH
		var rr0 := p0 + r0 * ROAD_HALF_WIDTH
		var l1 := p1 - r1 * ROAD_HALF_WIDTH
		var rr1 := p1 + r1 * ROAD_HALF_WIDTH
		if dirt:
			_add_quad_uv(st_dirt, l0, l1, rr1, rr0, Vector2(0, v0), Vector2(0, v1), Vector2(1, v1), Vector2(1, v0))
		else:
			_add_quad_uv(st_asp, l0, l1, rr1, rr0, Vector2(0, v0), Vector2(0, v1), Vector2(1, v1), Vector2(1, v0))
			for side: float in [-1.0, 1.0]:
				var in_off: float = ROAD_HALF_WIDTH * side
				var out_off: float = (ROAD_HALF_WIDTH + CURB_WIDTH) * side
				var i0_b: Vector3 = p0 + r0 * in_off; var i1_b: Vector3 = p1 + r1 * in_off
				var i0_t: Vector3 = i0_b + Vector3.UP * CURB_HEIGHT; var i1_t: Vector3 = i1_b + Vector3.UP * CURB_HEIGHT
				var o0_t: Vector3 = p0 + r0 * out_off + Vector3.UP * CURB_HEIGHT; var o1_t: Vector3 = p1 + r1 * out_off + Vector3.UP * CURB_HEIGHT
				var o0_b: Vector3 = p0 + r0 * out_off - Vector3.UP * 0.6; var o1_b: Vector3 = p1 + r1 * out_off - Vector3.UP * 0.6
				if side > 0:
					_add_quad_uv(st_curb, i0_b, i1_b, i1_t, i0_t, Vector2(0, v0), Vector2(0, v1), Vector2(0.25, v1), Vector2(0.25, v0))
					_add_quad_uv(st_curb, i0_t, i1_t, o1_t, o0_t, Vector2(0.25, v0), Vector2(0.25, v1), Vector2(0.75, v1), Vector2(0.75, v0))
					_add_quad_uv(st_curb, o0_t, o1_t, o1_b, o0_b, Vector2(0.75, v0), Vector2(0.75, v1), Vector2(1, v1), Vector2(1, v0))
				else:
					_add_quad_uv(st_curb, i1_b, i0_b, i0_t, i1_t, Vector2(0, v1), Vector2(0, v0), Vector2(0.25, v0), Vector2(0.25, v1))
					_add_quad_uv(st_curb, i1_t, i0_t, o0_t, o1_t, Vector2(0.25, v1), Vector2(0.25, v0), Vector2(0.75, v0), Vector2(0.75, v1))
					_add_quad_uv(st_curb, o1_t, o0_t, o0_b, o1_b, Vector2(0.75, v1), Vector2(0.75, v0), Vector2(1, v0), Vector2(1, v1))

	st_asp.generate_normals(); st_asp.generate_tangents()
	var road_mi := MeshInstance3D.new()
	road_mi.name = "AsphaltRoad"
	road_mi.mesh = st_asp.commit()
	road_mi.material_override = _road_mat
	road_mi.layers = 2
	road_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(road_mi)

	st_dirt.generate_normals(); st_dirt.generate_tangents()
	var dirt_mi := MeshInstance3D.new()
	dirt_mi.name = "MountainDirtTrail"
	dirt_mi.mesh = st_dirt.commit()
	dirt_mi.material_override = _dirt_road_mat
	dirt_mi.layers = 2
	dirt_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dirt_mi)

	st_curb.generate_normals()
	var curb_mi := MeshInstance3D.new()
	curb_mi.name = "ConcreteCurbs"
	curb_mi.mesh = st_curb.commit()
	curb_mi.material_override = _curb_mat
	add_child(curb_mi)

func _build_guardrails() -> void:
	var st_metal := SurfaceTool.new()
	st_metal.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_wood := SurfaceTool.new()
	st_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rail_heights: Array[float] = [0.36, 0.62, 0.88]
	var rail_thick: float = 0.044
	var n := samples.size()

	for i in range(n):
		var s0 := samples[i]; var s1 := samples[(i + 1) % n]
		var p0: Vector3 = s0["pos"]; var r0: Vector3 = s0["right"]
		var p1: Vector3 = s1["pos"]; var r1: Vector3 = s1["right"]
		var dist_m: float = s0["dist"]
		var dirt := is_dist_dirt(dist_m)
		if side_skip_guardrails(dist_m):
			continue
		for side: float in [-1.0, 1.0]:
			var base0: Vector3 = p0 + r0 * (RAIL_X * side)
			var base1: Vector3 = p1 + r1 * (RAIL_X * side)
			if side < 0.0 and dist_m > 362.0 and dist_m < 398.0:
				continue
			if dirt:
				# Rustic timber trail rail along brown mountain forest pass!
				_add_beam(st_wood, base0 + Vector3.UP * 0.68, base1 + Vector3.UP * 0.68, 0.07, r0 * side)
				if i % 2 == 0:
					_add_post(st_wood, base0 - Vector3.UP * 0.15, base0 + Vector3.UP * 0.88, 0.085)
			else:
				for rh: float in rail_heights:
					_add_beam(st_metal, base0 + Vector3.UP * rh, base1 + Vector3.UP * rh, rail_thick, r0 * side)
				if dist_m < 170.0 or i % 2 == 0:
					_add_post(st_metal, base0 + Vector3.UP * (CURB_HEIGHT - 0.05), base0 + Vector3.UP * 0.96, 0.052)

	st_metal.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "MetalGuardrails"
	mi.mesh = st_metal.commit()
	mi.material_override = _rail_mat
	add_child(mi)

	st_wood.generate_normals()
	var wmi := MeshInstance3D.new()
	wmi.name = "MountainWoodRails"
	wmi.mesh = st_wood.commit()
	wmi.material_override = _wood_mat
	add_child(wmi)

func _build_terrain_skirt() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var offsets_right: Array[float] = [6.6, 8.2, 11.2, 17.5, 26.0, 34.5, 43.0, 62.0, 86.0]
	var offsets_left: Array[float] = [-6.6, -9.4, -17.0, -29.0, -44.0, -60.0]
	var n := samples.size()

	for side_cfg in [
		{"offs": offsets_right, "is_right": true},
		{"offs": offsets_left, "is_right": false},
	]:
		var offs: Array = side_cfg["offs"]
		var is_right: bool = side_cfg["is_right"]
		for i in range(n):
			var s0 := samples[i]; var s1 := samples[(i + 1) % n]
			var p0: Vector3 = s0["pos"]; var r0: Vector3 = s0["right"]
			var p1: Vector3 = s1["pos"]; var r1: Vector3 = s1["right"]
			var v0 := float(s0["dist"]) * 0.09
			var v1 := (float(s1["dist"]) if i + 1 < n else total_length) * 0.09
			for k in range(offs.size() - 1):
				var o_a: float = offs[k]; var o_b: float = offs[k + 1]
				var a0 := _terrain_point(p0, r0, o_a); var b0 := _terrain_point(p0, r0, o_b)
				var a1 := _terrain_point(p1, r1, o_a); var b1 := _terrain_point(p1, r1, o_b)
				var ua := absf(o_a) * 0.09; var ub := absf(o_b) * 0.09
				if is_right:
					_add_quad_uv(st, a0, a1, b1, b0, Vector2(ua, v0), Vector2(ua, v1), Vector2(ub, v1), Vector2(ub, v0))
				else:
					_add_quad_uv(st, b0, b1, a1, a0, Vector2(ub, v0), Vector2(ub, v1), Vector2(ua, v1), Vector2(ua, v0))

	st.generate_normals(); st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.name = "CountrysideTerrain"
	mi.mesh = st.commit()
	mi.material_override = _ground_mat
	mi.layers = 2
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

	var floor_mi := MeshInstance3D.new()
	floor_mi.name = "ValleyFloorBase"
	var pm := PlaneMesh.new()
	pm.size = Vector2(2000, 2000)
	floor_mi.mesh = pm
	floor_mi.position = Vector3(-120, -2.8, -100)
	var fmat := _ground_mat.duplicate() as StandardMaterial3D
	fmat.uv1_scale = Vector3(54, 54, 1)
	floor_mi.material_override = fmat
	floor_mi.layers = 2
	floor_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor_mi)

func _terrain_point(road_pt: Vector3, right_vec: Vector3, lat: float) -> Vector3:
	var wp := road_pt + right_vec * lat
	var y := road_pt.y + 0.02
	var abs_lat := absf(lat)

	# Opening right-side elevated mossy stone terrace holding lanterns, sakura & Chureito Pagoda (matches qmpx00.png!)
	var in_pagoda_terrace := wp.z <= 28.0 and wp.z >= -72.0 and lat >= 7.0
	var in_river_z := wp.z < -72.0 and wp.z > -205.0 and lat > 0.0
	if in_pagoda_terrace:
		var z_blend := clampf(minf((28.0 - wp.z) / 10.0, (wp.z - (-72.0)) / 10.0), 0.0, 1.0)
		var base_t := 2.02 * z_blend
		if lat <= 24.0:
			y = road_pt.y + base_t
		else:
			var mt := minf(lat - 24.0, 72.0)
			var hill := pow(mt * 0.036, 1.24) * 10.0
			var ridge := (sin(wp.z * 0.026 + wp.x * 0.015) * 0.5 + 0.5) * minf(mt * 0.09, 5.5)
			y = road_pt.y + base_t + minf(hill + ridge, 22.0)
	elif in_river_z:
		var z_fade := clampf(minf((-72.0 - wp.z) / 16.0, (wp.z - (-205.0)) / 30.0), 0.0, 1.0)
		if lat >= 6.8 and lat <= 36.2:
			var t := (lat - 6.8) / 29.4
			y -= sin(t * PI) * 2.15 * z_fade
		elif lat > 36.2:
			var mt := minf(lat - 36.2, 85.0)
			var hill := pow(mt * 0.036, 1.28) * 10.5
			var ridge := (sin(wp.z * 0.025 + wp.x * 0.014) * 0.5 + 0.5) * minf(mt * 0.09, 6.0)
			y += minf((hill + ridge) * (0.55 + 0.45 * z_fade), 24.0)
	else:
		if abs_lat > 24.0:
			var ht := minf(abs_lat - 24.0, 72.0)
			var wave := (sin(wp.x * 0.021) * cos(wp.z * 0.022) * 0.5 + 0.5) * 4.5
			var north_fade := clampf((wp.z - (-360.0)) / 180.0, 0.25, 1.0)
			y += minf((pow(ht * 0.026, 1.22) * 6.5 + wave * clampf(ht / 40.0, 0.0, 1.0)) * north_fade, 13.5)
		elif abs_lat > 7.0:
			y -= 0.05 + sin(wp.z * 0.06 + wp.x * 0.04) * 0.08
	wp.y = y
	return wp

func _build_river_channel() -> void:
	# Wide scenic turquoise river/lake hugging right bank just past the pagoda stone terrace!
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z_start := -72.0
	var z_end := -204.0
	var segs := 28
	for i in range(segs):
		var t0 := float(i) / float(segs)
		var t1 := float(i + 1) / float(segs)
		var z0 := lerpf(z_start, z_end, t0)
		var z1 := lerpf(z_start, z_end, t1)
		var curve_x0 := -4.0 * clampf((-z0 - 30.0) / 80.0, 0.0, 1.0)
		var curve_x1 := -4.0 * clampf((-z1 - 30.0) / 80.0, 0.0, 1.0)
		_add_quad_uv(
			st,
			Vector3(7.0 + curve_x0, RIVER_WATER_Y, z0),
			Vector3(7.0 + curve_x1, RIVER_WATER_Y, z1),
			Vector3(40.0, RIVER_WATER_Y, z1),
			Vector3(40.0, RIVER_WATER_Y, z0),
			Vector2(0.0, t0 * 7.0),
			Vector2(0.0, t1 * 7.0),
			Vector2(1.0, t1 * 7.0),
			Vector2(1.0, t0 * 7.0)
		)
	st.generate_normals()
	var river := MeshInstance3D.new()
	river.name = "FujiRiver"
	river.mesh = st.commit()
	river.material_override = _water_mat
	river.layers = 2
	river.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(river)

func _build_utility_poles_and_wires() -> void:
	var st_poles := SurfaceTool.new()
	st_poles.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_wires := SurfaceTool.new()
	st_wires.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pole_positions_r: Array[Vector3] = []
	var pole_positions_l: Array[Vector3] = []

	for d in range(108, 360, 32):
		var s := get_sample_at_dist(float(d))
		var pr: Vector3 = s["pos"] + s["right"] * 6.9
		pole_positions_r.append(pr)
		_add_utility_pole(st_poles, pr, s["right"], 8.8)
		if d < 260:
			var pl: Vector3 = s["pos"] - s["right"] * 7.2
			pole_positions_l.append(pl)
			_add_utility_pole(st_poles, pl, -s["right"], 8.5)

	_connect_wires(st_wires, pole_positions_r, 8.2)
	_connect_wires(st_wires, pole_positions_l, 7.9)

	st_poles.generate_normals()
	var pm := MeshInstance3D.new()
	pm.name = "UtilityPoles"
	pm.mesh = st_poles.commit()
	pm.material_override = _pole_mat
	add_child(pm)

	st_wires.generate_normals()
	var wm := MeshInstance3D.new()
	wm.name = "OverheadWires"
	wm.mesh = st_wires.commit()
	wm.material_override = _wire_mat
	wm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wm)

func _add_utility_pole(st: SurfaceTool, base: Vector3, right_v: Vector3, h: float) -> void:
	_add_post(st, base - Vector3.UP * 0.4, base + Vector3.UP * h, 0.14)
	_add_beam(st, base + Vector3.UP * (h - 0.5) - right_v * 1.2, base + Vector3.UP * (h - 0.5) + right_v * 1.2, 0.06, right_v)
	_add_beam(st, base + Vector3.UP * (h - 1.35) - right_v * 0.9, base + Vector3.UP * (h - 1.35) + right_v * 0.9, 0.05, right_v)

func _connect_wires(st: SurfaceTool, pts: Array[Vector3], h: float) -> void:
	for i in range(pts.size() - 1):
		var a := pts[i] + Vector3.UP * h
		var b := pts[i + 1] + Vector3.UP * h
		for off in [-0.55, 0.55]:
			var off_v := Vector3(off, 0.0, 0.0)
			for k in range(3):
				var t0 := float(k) / 3.0; var t1 := float(k + 1) / 3.0
				var p0 := a.lerp(b, t0) + off_v + Vector3(0, -sin(t0 * PI) * 0.60, 0)
				var p1 := a.lerp(b, t1) + off_v + Vector3(0, -sin(t1 * PI) * 0.60, 0)
				_add_beam(st, p0, p1, 0.022, Vector3.RIGHT)

func _build_village_garden_walls() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for seg in [[-54.0, -96.0, -11.8], [-104.0, -138.0, -14.2]]:
		var z0: float = seg[0]; var z1: float = seg[1]; var x: float = seg[2]
		_add_wall_box(st, Vector3(x, 0.0, z0), Vector3(x, 0.0, z1), 1.32, 0.28)
	st.generate_normals()
	var wmi := MeshInstance3D.new()
	wmi.name = "VillageStoneWalls"
	wmi.mesh = st.commit()
	wmi.material_override = _wall_mat
	add_child(wmi)

func side_skip_guardrails(dist_m: float) -> bool:
	# Keep opening village road (Photo 1!) free of modern highway guardrails so postbox, wooden houses & stalls shine!
	return dist_m < 96.0

func _build_reference_landmarks() -> void:
	var root := Node3D.new()
	root.name = "ReferenceLandmarks"
	add_child(root)

	# 1. Right-side low mossy dry-stone retaining wall hugging the village curve (Photo 1 right side!)
	var st_wall := SurfaceTool.new()
	st_wall.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wall_segs := 14
	for i in range(wall_segs):
		var z0 := lerpf(24.0, -70.0, float(i) / float(wall_segs))
		var z1 := lerpf(24.0, -70.0, float(i + 1) / float(wall_segs))
		var cx0 := -4.0 * clampf((-z0 - 30.0) / 80.0, 0.0, 1.0)
		var cx1 := -4.0 * clampf((-z1 - 30.0) / 80.0, 0.0, 1.0)
		_add_wall_box(st_wall, Vector3(6.88 + cx0, -0.15, z0), Vector3(6.88 + cx1, -0.15, z1), 2.12, 0.72)
	st_wall.generate_normals(); st_wall.generate_tangents()
	var rwall := MeshInstance3D.new()
	rwall.name = "MossyStoneRetainingWall"
	rwall.mesh = st_wall.commit()
	rwall.material_override = _wall_mat
	rwall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(rwall)

	# 2. Vintage Red Japanese Postbox (〒) on stone base (Photo 1 left!)
	root.add_child(_make_japanese_postbox(Vector3(-8.2, 0.0, -14.2)))

	# 3. Wooden directional signpost (← 舟着場 / Boat Pier) (Photo 1 left!)
	root.add_child(_make_wood_signpost(Vector3(-8.1, 0.0, -18.5), "res://assets/textures/sign_pier.png", Vector2(1.45, 0.50), 16.0))

	# 4. Roadside Unmanned Vegetable Stall (朝採り野菜 + blue やさい cloth banner!) (Photo 5 row 3!)
	var veg := _make_vegetable_stall()
	veg.position = Vector3(-9.8, 0.0, -34.5)
	veg.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	root.add_child(veg)

	# 5. General Store sign (山麓商店) + striped red/white/blue awning beside Old Japanese Store (Photo 5 row 4!)
	var awning_grp := Node3D.new()
	awning_grp.position = Vector3(-13.8, 0.0, -56.0)
	awning_grp.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	var aw_mat := StandardMaterial3D.new()
	aw_mat.albedo_texture = load("res://assets/textures/shop_awning.png") as Texture2D
	aw_mat.roughness = 0.85
	aw_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var aw_m := MeshInstance3D.new()
	var aq := QuadMesh.new(); aq.size = Vector2(5.6, 1.55)
	aw_m.mesh = aq; aw_m.position = Vector3(0.0, 2.75, 2.15); aw_m.rotation_degrees = Vector3(-52.0, 0.0, 0.0)
	aw_m.material_override = aw_mat
	awning_grp.add_child(aw_m)
	var ss_mat := StandardMaterial3D.new()
	ss_mat.albedo_texture = load("res://assets/textures/shop_sign.png") as Texture2D
	ss_mat.roughness = 0.82
	var ss_m := MeshInstance3D.new()
	var sq := QuadMesh.new(); sq.size = Vector2(2.6, 0.88)
	ss_m.mesh = sq; ss_m.position = Vector3(0.0, 3.85, 2.08); ss_m.material_override = ss_mat
	awning_grp.add_child(ss_m)
	root.add_child(awning_grp)

	# 6. Traditional dark-wood Shinto Shrine hall right beside Torii gate on mountain pass (Photo 2 & 4!)
	var s_gate := get_sample_at_dist(605.0)
	var shrine := _make_compact_shrine()
	shrine.position = s_gate["pos"] + s_gate["right"] * 12.0 + Vector3.UP * 0.4
	shrine.rotation.y = atan2(-s_gate["right"].x, -s_gate["right"].z)
	root.add_child(shrine)

	# 7. Vibrant yellow Sunflower fields (MultiMesh, 1 draw call!) on sunny hillside terraces (Photo 2!)
	var sf_mat := StandardMaterial3D.new()
	sf_mat.albedo_texture = load("res://assets/textures/sunflower_card.png") as Texture2D
	sf_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	sf_mat.alpha_scissor_threshold = 0.38
	sf_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	sf_mat.roughness = 0.86
	var sf_mesh := _make_crossed_card_mesh(2.6, 1.95)
	var sf_mm := MultiMesh.new()
	sf_mm.transform_format = MultiMesh.TRANSFORM_3D
	sf_mm.mesh = sf_mesh
	var rng := RandomNumberGenerator.new(); rng.seed = 404
	var sf_count := 120
	sf_mm.instance_count = sf_count
	for i in range(sf_count):
		var sx: float; var sz: float; var sy: float
		if i < 65:
			# Sunny yellow hillside pocket overlooking the opening right stone wall & lake!
			sz = rng.randf_range(-62.0, -8.0)
			sx = rng.randf_range(10.5, 22.0)
			sy = 1.95
		else:
			# Second yellow sunflower patch past the bend!
			sz = rng.randf_range(-168.0, -96.0)
			sx = rng.randf_range(38.0, 56.0)
			sy = 1.4
		var sc := rng.randf_range(0.75, 1.35)
		sf_mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc, sc)), Vector3(sx, sy + 0.55 * sc, sz)))
	var sf_mmi := MultiMeshInstance3D.new()
	sf_mmi.name = "SunflowerFields"
	sf_mmi.multimesh = sf_mm
	sf_mmi.material_override = sf_mat
	sf_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(sf_mmi)

	# 8. Lush forest ferns (extracted from realistic_fern_plant_bush.glb!) along wet forest trail & stone wall (Photo 3!)
	var fern_mat := StandardMaterial3D.new()
	fern_mat.albedo_texture = load("res://assets/textures/fern_frond.png") as Texture2D
	fern_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	fern_mat.alpha_scissor_threshold = 0.38
	fern_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	fern_mat.roughness = 0.85
	var fern_mesh := _make_crossed_card_mesh(1.5, 1.15)
	var fm_mm := MultiMesh.new()
	fm_mm.transform_format = MultiMesh.TRANSFORM_3D
	fm_mm.mesh = fern_mesh
	var fm_count := 115
	fm_mm.instance_count = fm_count
	for i in range(fm_count):
		var p: Vector3
		if i < 36:
			var fz := rng.randf_range(-68.0, 12.0)
			var cx := -4.0 * clampf((-fz - 30.0) / 80.0, 0.0, 1.0)
			p = Vector3(rng.randf_range(8.1 + cx, 10.6 + cx), 1.48, fz)
		else:
			var s := get_sample_at_dist(rng.randf_range(DIRT_START_M - 30.0, DIRT_END_M + 30.0))
			var side := 1.0 if i % 2 == 0 else -1.0
			p = _terrain_point(s["pos"], s["right"], side * rng.randf_range(6.8, 12.5))
		var sc := rng.randf_range(0.85, 1.62)
		fm_mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc, sc)), p + Vector3.UP * (0.35 * sc)))
	var fm_mmi := MultiMeshInstance3D.new()
	fm_mmi.name = "ForestFerns"
	fm_mmi.multimesh = fm_mm
	fm_mmi.material_override = fern_mat
	fm_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(fm_mmi)

func _make_japanese_postbox(pos: Vector3) -> Node3D:
	var g := Node3D.new(); g.name = "JapanesePostbox"; g.position = pos
	var stone := StandardMaterial3D.new(); stone.albedo_color = Color(0.45, 0.45, 0.43); stone.roughness = 0.92
	var red := StandardMaterial3D.new(); red.albedo_color = Color(0.74, 0.09, 0.08); red.roughness = 0.36; red.metallic = 0.25
	var face := StandardMaterial3D.new(); face.albedo_texture = load("res://assets/textures/postbox_mark.png") as Texture2D; face.roughness = 0.34
	var base := MeshInstance3D.new(); var bb := BoxMesh.new(); bb.size = Vector3(0.56, 0.22, 0.56)
	base.mesh = bb; base.position = Vector3(0, 0.11, 0); base.material_override = stone; g.add_child(base)
	var ped := MeshInstance3D.new(); var pb := BoxMesh.new(); pb.size = Vector3(0.28, 0.58, 0.28)
	ped.mesh = pb; ped.position = Vector3(0, 0.51, 0); ped.material_override = red; g.add_child(ped)
	var body := MeshInstance3D.new(); var mb := BoxMesh.new(); mb.size = Vector3(0.62, 0.80, 0.50)
	body.mesh = mb; body.position = Vector3(0, 1.18, 0); body.material_override = red; g.add_child(body)
	var cap := MeshInstance3D.new(); var cb := BoxMesh.new(); cb.size = Vector3(0.68, 0.10, 0.56)
	cap.mesh = cb; cap.position = Vector3(0, 1.62, 0); cap.material_override = red; g.add_child(cap)
	var front := MeshInstance3D.new(); var fq := QuadMesh.new(); fq.size = Vector2(0.52, 0.52)
	front.mesh = fq; front.position = Vector3(0, 1.18, 0.26); front.material_override = face; g.add_child(front)
	return g

func _make_wood_signpost(pos: Vector3, tex_path: String, sz: Vector2, yaw_deg: float) -> Node3D:
	var g := Node3D.new(); g.position = pos; g.rotation_degrees = Vector3(0, yaw_deg, 0)
	var post_m := MeshInstance3D.new(); var pm := BoxMesh.new(); pm.size = Vector3(0.14, 1.85, 0.14)
	post_m.mesh = pm; post_m.position = Vector3(0, 0.92, 0); post_m.material_override = _wood_mat; g.add_child(post_m)
	var board_m := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(sz.x, sz.y, 0.08)
	var smat := StandardMaterial3D.new(); smat.albedo_texture = load(tex_path) as Texture2D; smat.roughness = 0.82
	board_m.mesh = bm; board_m.position = Vector3(0, 1.62, 0.05); board_m.material_override = smat; g.add_child(board_m)
	return g

func _make_vegetable_stall() -> Node3D:
	var g := Node3D.new(); g.name = "VegetableStall"
	var roof_mat := StandardMaterial3D.new(); roof_mat.albedo_texture = load("res://assets/textures/pagoda_roof.jpg") as Texture2D; roof_mat.roughness = 0.78
	for px in [-1.3, 1.3]:
		for pz in [-0.6, 0.6]:
			var post := MeshInstance3D.new(); var pb := BoxMesh.new(); pb.size = Vector3(0.12, 2.25, 0.12)
			post.mesh = pb; post.position = Vector3(px, 1.12, pz); post.material_override = _wood_mat; g.add_child(post)
	var table := MeshInstance3D.new(); var tb := BoxMesh.new(); tb.size = Vector3(2.85, 0.85, 1.25)
	table.mesh = tb; table.position = Vector3(0, 0.42, 0); table.material_override = _wood_mat; g.add_child(table)
	var roof := MeshInstance3D.new(); var rb := BoxMesh.new(); rb.size = Vector3(3.35, 0.14, 1.95)
	roof.mesh = rb; roof.position = Vector3(0, 2.30, 0.08); roof.rotation_degrees = Vector3(14, 0, 0); roof.material_override = roof_mat; g.add_child(roof)
	# Produce crates (yellow, orange, green, red!)
	var c_cols: Array[Color] = [Color(0.90, 0.70, 0.14), Color(0.20, 0.56, 0.22), Color(0.86, 0.34, 0.14), Color(0.18, 0.38, 0.72)]
	for ci in range(4):
		var crate := MeshInstance3D.new(); var cb := BoxMesh.new(); cb.size = Vector3(0.58, 0.34, 0.52)
		var cm := StandardMaterial3D.new(); cm.albedo_color = c_cols[ci]; cm.roughness = 0.86
		crate.mesh = cb; crate.position = Vector3(-0.96 + float(ci) * 0.64, 1.02, 0.12); crate.material_override = cm; g.add_child(crate)
	# Signboard (朝採り野菜) + Blue vertical banner (やさい!)
	var vs_mat := StandardMaterial3D.new(); vs_mat.albedo_texture = load("res://assets/textures/veg_sign.png") as Texture2D; vs_mat.roughness = 0.82
	var vs := MeshInstance3D.new(); var vsq := QuadMesh.new(); vsq.size = Vector2(1.85, 0.55)
	vs.mesh = vsq; vs.position = Vector3(0, 1.92, 0.68); vs.material_override = vs_mat; g.add_child(vs)
	var vb_mat := StandardMaterial3D.new(); vb_mat.albedo_texture = load("res://assets/textures/veg_banner.png") as Texture2D; vb_mat.cull_mode = BaseMaterial3D.CULL_DISABLED; vb_mat.roughness = 0.90
	var bpole := MeshInstance3D.new(); var bpm := CylinderMesh.new(); bpm.top_radius = 0.03; bpm.bottom_radius = 0.03; bpm.height = 2.65
	bpole.mesh = bpm; bpole.position = Vector3(-1.82, 1.32, 0.65); bpole.material_override = _wood_mat; g.add_child(bpole)
	var banner := MeshInstance3D.new(); var bq := QuadMesh.new(); bq.size = Vector2(0.72, 1.55)
	banner.mesh = bq; banner.position = Vector3(-1.46, 1.75, 0.65); banner.material_override = vb_mat; g.add_child(banner)
	return g

func _make_compact_shrine() -> Node3D:
	var g := Node3D.new(); g.name = "ShintoShrineHall"
	var roof_mat := StandardMaterial3D.new(); roof_mat.albedo_texture = load("res://assets/textures/pagoda_roof.jpg") as Texture2D; roof_mat.roughness = 0.68
	var plinth := MeshInstance3D.new(); var plb := BoxMesh.new(); plb.size = Vector3(8.5, 1.2, 6.2)
	plinth.mesh = plb; plinth.position = Vector3(0, 0.6, 0); plinth.material_override = _wall_mat; g.add_child(plinth)
	var hall := MeshInstance3D.new(); var hb := BoxMesh.new(); hb.size = Vector3(6.8, 3.6, 4.6)
	hall.mesh = hb; hall.position = Vector3(0, 3.0, 0); hall.material_override = _wood_mat; g.add_child(hall)
	var roof := MeshInstance3D.new(); var rc := CylinderMesh.new(); rc.top_radius = 0.4; rc.bottom_radius = 5.4; rc.height = 2.6; rc.radial_segments = 4
	roof.mesh = rc; roof.position = Vector3(0, 6.0, 0); roof.rotation_degrees = Vector3(0, 45, 0); roof.scale = Vector3(1.25, 1.0, 0.92); roof.material_override = roof_mat; g.add_child(roof)
	return g

func _build_user_downloaded_assets() -> void:
	# 1. OLD WEATHERED WOODEN JAPANESE VILLAGE HOUSES (Photo 1 & 2!) — STRICTLY LEFT side of starting road!
	var old_jp_scene := load("res://assets/models/houses/old_japan_house.glb") as PackedScene
	if old_jp_scene:
		for cfg in [
			{"n": "OldJapanHouse_LeftHero", "p": Vector3(-16.5, 0.0, -18.0), "r": 90.0, "s": 0.017},
			{"n": "OldJapanHouse_Village", "p": Vector3(-19.5, 0.0, -112.0), "r": 82.0, "s": 0.016},
		]:
			var h := _place_grounded_centered(old_jp_scene, cfg["n"], cfg["p"], cfg["r"], cfg["s"])
			if h:
				_optimize_static_prop(h, 280.0)
				if cfg["n"] == "OldJapanHouse_LeftHero":
					_enable_shadows_recursive(h)

	var house_a_scene := load("res://assets/models/houses/dae_final_assignment_milestone_house.glb") as PackedScene
	if house_a_scene:
		var ha := _place_grounded_centered(house_a_scene, "JapaneseHouse_Left2", Vector3(-20.2, 0.0, -42.0), 90.0, 1.0)
		if ha:
			_optimize_static_prop(ha, 280.0)
			_enable_shadows_recursive(ha)
		_place_along_track(house_a_scene, "JapaneseHouse_Village1", 285.0, -18.0, 90.0, 1.0)

	var ep74_scene := load("res://assets/models/houses/episode_74_-_old_japanese_house.glb") as PackedScene
	if ep74_scene:
		for cfg in [
			{"n": "OldVillageHouse_Lake1", "p": Vector3(22.0, 0.0, -108.0), "r": -85.0, "s": 5.8},
			{"n": "OldVillageHouse_Loop", "p": Vector3(-18.5, 0.0, -138.0), "r": 82.0, "s": 6.0},
		]:
			var h := _place_grounded_centered(ep74_scene, cfg["n"], cfg["p"], cfg["r"], cfg["s"])
			if h: _optimize_static_prop(h, 260.0)

	var trad_house_scene := load("res://assets/models/houses/traditional_japanese_house.glb") as PackedScene
	if trad_house_scene:
		var th := _place_grounded_centered(trad_house_scene, "TraditionalJapaneseHouse_1", Vector3(-22.0, 0.0, -68.0), 88.0, 0.88)
		if th: _optimize_static_prop(th, 250.0)

	var store_scene := load("res://assets/models/houses/old_japanese_store__lowpoly.glb") as PackedScene
	if store_scene:
		var st_n := _place_grounded_centered(store_scene, "RuralJapaneseStore", Vector3(-16.0, 0.0, -56.0), 90.0, 0.88)
		if st_n: _optimize_static_prop(st_n, 260.0)

	var house_b_scene := load("res://assets/models/houses/japanese_house/scene.gltf") as PackedScene
	if house_b_scene:
		_place_along_track(house_b_scene, "JapaneseHouseB_Village", 242.0, -17.5, 90.0, 1.12)

	# 2. Japanese Gas Station along roadside turnout
	var gas_scene := load("res://assets/models/gas_station/cubicle_japanese_gas_station.glb") as PackedScene
	if gas_scene:
		_place_along_track(gas_scene, "JapaneseGasStation", 380.0, -18.5, 90.0, 0.92)

	# 3. Torii Gate framing the forest mountain pass!
	var torii_scene := load("res://assets/models/torii/japanese_tori_gate.glb") as PackedScene
	if torii_scene:
		var s := get_sample_at_dist(605.0)
		var gate := _place_grounded(torii_scene, "JapaneseToriiGate", s["pos"], 0.0, 1.08)
		if gate:
			gate.rotation.y = atan2(-s["fwd"].x, -s["fwd"].z)

	# 4. HERO REALISTIC YOSHINO SAKURA TREE (1x, Photo 1!) + pale-pink low-poly sakura avenue!
	var real_sakura_scene := load("res://assets/models/trees/cherry_blossom_sakura_tree_realistic_model.glb") as PackedScene
	if real_sakura_scene:
		var hero_t := _place_grounded_centered(real_sakura_scene, "HeroYoshinoSakura", Vector3(-11.2, 0.0, -25.5), 18.0, 3.65)
		if hero_t:
			_fix_foliage_alpha(hero_t, 280.0)
			# Skip 281k tris inside PlanarMirrorCam (cull_mask=1) & cull past 115m for smooth mobile FPS!
			var stack: Array[Node] = [hero_t]
			while not stack.is_empty():
				var n: Node = stack.pop_back()
				if n is GeometryInstance3D:
					var gi := n as GeometryInstance3D
					gi.layers = 4
					gi.visibility_range_end = 115.0
				for ch in n.get_children():
					stack.append(ch)

	var sakura_scene := load("res://assets/models/trees/japanese_cherry_tree_low-poly.glb") as PackedScene
	if sakura_scene:
		var hero_sakura := [
			{"p": Vector3(-13.8, 0.0, -48.0), "s": 1.38, "r": 48.0},
			{"p": Vector3(-16.2, 0.0, -78.0), "s": 1.32, "r": 102.0},
			{"p": Vector3(-18.5, 0.2, -112.0), "s": 1.36, "r": 172.0},
			{"p": Vector3(13.5, 1.5, -24.0), "s": 1.28, "r": 28.0},
			{"p": Vector3(16.2, 1.5, -54.0), "s": 1.34, "r": 140.0},
			{"p": Vector3(34.0, 1.0, -108.0), "s": 1.28, "r": 145.0},
			{"p": Vector3(36.0, 1.2, -150.0), "s": 1.38, "r": 190.0},
		]
		for i in range(hero_sakura.size()):
			var sp: Dictionary = hero_sakura[i]
			var t := _place_grounded(sakura_scene, "SakuraHero_" + str(i), sp["p"], sp["r"], sp["s"])
			if t: _fix_foliage_alpha(t, 240.0)
		for d in range(195, 1000, 48):
			var side := -1.0 if (d / 48) % 2 == 0 else 1.0
			var st := _place_along_track(sakura_scene, "SakuraLoop_" + str(d), float(d), side * 11.4, fmod(float(d) * 3.7, 360.0), randf_range(1.05, 1.38))
			if st: _fix_foliage_alpha(st, 220.0)

	# 5. Tall Japanese Sugi Cedar trees (uploaded slender_cypress_tree.glb!) with rich matte forest green!
	var cedar_scene := load("res://assets/models/trees/slender_cypress_tree.glb") as PackedScene
	if cedar_scene:
		for ccfg in [
			{"p": Vector3(17.5, 1.7, -18.0), "s": 16.5, "r": 14.0},
			{"p": Vector3(20.5, 1.9, -36.0), "s": 18.0, "r": 72.0},
			{"p": Vector3(22.5, 2.1, -52.0), "s": 19.0, "r": 124.0},
		]:
			var ct := _place_grounded_centered(cedar_scene, "HeroSugiCedar", ccfg["p"], ccfg["r"], ccfg["s"])
			if ct: _fix_matte_tint(ct, Color(0.20, 0.34, 0.17), 260.0, true)
		for d in [430.0, 464.0, 498.0, 536.0, 574.0, 616.0, 660.0, 712.0]:
			var side := 1.0 if int(d) % 2 == 0 else -1.0
			var c_trail := _place_along_track(cedar_scene, "TrailSugi_" + str(int(d)), d, side * 11.5, fmod(d * 2.3, 360.0), randf_range(16.0, 20.0))
			if c_trail: _fix_matte_tint(c_trail, Color(0.18, 0.32, 0.16), 220.0)

	# 6. AUTHENTIC WOODEN UTILITY POLES (uploaded wooden_utility_pole__overhead_wires.glb!)
	var wpole_scene := load("res://assets/models/props/wooden_utility_pole__overhead_wires.glb") as PackedScene
	if wpole_scene:
		for z_p in [-18.0, -52.0, -88.0, -124.0]:
			var cx := -4.0 * clampf((-z_p - 30.0) / 80.0, 0.0, 1.0)
			var up := _place_grounded_centered(wpole_scene, "WoodUtilityPoleR", Vector3(7.4 + cx, 0.0, z_p), 90.0, 1.78)
			if up:
				_optimize_static_prop(up, 220.0)
				if z_p >= -55.0:
					_enable_shadows_recursive(up)

	# 7. SCENIC OVERLOOK WOODEN GAZEBO (Photo 4!) overlooking the lake & Mount Fuji!
	var gazebo_scene := load("res://assets/models/props/wooden_gazebo_structure.glb") as PackedScene
	if gazebo_scene:
		var gz := _place_grounded_centered(gazebo_scene, "FujiOverlookGazebo", Vector3(13.8, 1.48, -64.0), -25.0, 5.6)
		if gz: _fix_matte_tint(gz, Color(0.14, 0.09, 0.06), 260.0, true)

	# 8. LAKE WOODEN BOAT PIERS, FISHING BOATS & CONCRETE BRIDGE (Photo 2 & 4!)
	var pier_scene := load("res://assets/models/lake/simple_wooden_pier_or_dock.glb") as PackedScene
	if pier_scene:
		var p1 := _place_grounded_centered(pier_scene, "LakePier1", Vector3(14.0, -0.58, -96.0), 90.0, 0.62)
		if p1: _optimize_static_prop(p1, 240.0)
		var p2 := _place_grounded_centered(pier_scene, "LakePier2", Vector3(15.5, -0.58, -138.0), 90.0, 0.56)
		if p2: _optimize_static_prop(p2, 240.0)

	var boat_scene := load("res://assets/models/lake/wooden_fishing_boat.glb") as PackedScene
	if boat_scene:
		var b1 := _place_grounded_centered(boat_scene, "FishingBoat1", Vector3(24.0, -0.78, -96.0), 22.0, 0.13)
		if b1: _optimize_static_prop(b1, 200.0)
		var b2 := _place_grounded_centered(boat_scene, "FishingBoat2", Vector3(28.5, -0.78, -142.0), -18.0, 0.12)
		if b2: _optimize_static_prop(b2, 200.0)

	var bridge_scene := load("res://assets/models/props/concrete_bridge.glb") as PackedScene
	if bridge_scene:
		var br := _place_grounded_centered(bridge_scene, "RiverConcreteBridge", Vector3(18.0, -0.60, -76.0), 90.0, 0.085)
		if br: _optimize_static_prop(br, 240.0)

	# 9. ORANGE CONVEX TRAFFIC MIRROR (Photo 3!) on wet forest switchback bend!
	var mirror_scene := load("res://assets/models/props/a_traffic_mirror.glb") as PackedScene
	if mirror_scene:
		var ms := get_sample_at_dist(548.0)
		var mp: Vector3 = ms["pos"] + ms["right"] * 6.8
		var mir := _place_grounded_centered(mirror_scene, "ForestCurveMirror", mp, rad_to_deg(atan2(-ms["fwd"].x, -ms["fwd"].z)) + 225.0, 1.0)
		if mir: _optimize_static_prop(mir, 95.0)

	# 10. LUMBERYARD STACKED FIREWOOD / LOGS (Photo 2!) beside forest turnout
	var logs_scene := load("res://assets/models/props/low_poly_firewood__game_ready.glb") as PackedScene
	if logs_scene:
		for d_log in [470.0, 476.0]:
			var l_node := _place_along_track(logs_scene, "LumberyardLogs_" + str(int(d_log)), d_log, -10.8, fmod(d_log * 7.0, 360.0), 3.4)
			if l_node: _optimize_static_prop(l_node, 160.0)

	# 11. Hero 3D Fern Bush (uploaded realistic_fern_plant_bush.glb!) along wet forest trail edge
	var fern_scene := load("res://assets/models/flora/realistic_fern_plant_bush.glb") as PackedScene
	if fern_scene:
		for df in [442.0, 512.0, 578.0]:
			var fn := _place_along_track(fern_scene, "HeroFern_" + str(int(df)), df, 7.6, fmod(df * 5.0, 360.0), 0.55)
			if fn: _optimize_static_prop(fn, 110.0)

	# 12. Existing Street lights along outer asphalt loop
	var lamp_scene := load("res://assets/models/lights/lily_of_the_valley_street_lights.glb") as PackedScene
	if lamp_scene:
		for d in [142.0, 196.0, 260.0, 325.0, 845.0, 920.0]:
			var side := -1.0 if int(d) % 4 == 0 else 1.0
			var lamp := _place_along_track(lamp_scene, "StreetLight_" + str(int(d)), d, side * 6.75, 90.0 if side < 0 else -90.0, 1.0)
			if lamp: _optimize_static_prop(lamp, 135.0)

	# 13. User's simple_grass_chunks.glb (hiding 52k-tri ground micro-mesh to stop Android lag!)
	var grass_glb := load("res://assets/models/grass/simple_grass_chunks.glb") as PackedScene
	if grass_glb:
		var gnode := _place_grounded(grass_glb, "UserGrassHero", Vector3(-7.4, 0.0, -9.0), 32.0, 1.05)
		if gnode:
			_apply_grass_chunk_fix(gnode)
			gnode.get_parent().remove_child(gnode)
			grass_container.add_child(gnode)

	# 14. User's REAL Lake & Terrain Model cleanly east of road
	var terrain_scene := load("res://assets/models/terrain/large_stylized_japanese_terrain_mesh.glb") as PackedScene
	if terrain_scene:
		var t_node := terrain_scene.instantiate() as Node3D
		t_node.name = "JapaneseLakeTerrain"
		t_node.scale = Vector3(0.45, 0.45, 0.45)
		t_node.position = Vector3(345.0, -0.74, -135.0)
		_prepare_lake_terrain_model(t_node)
		add_child(t_node)

	# 15. ICONIC HUGE SNOW-CAPPED MOUNT FUJI positioned cleanly beyond the entire track (z = -780) so its apron NEVER clips the road/lake!
	var fuji_scene := load("res://assets/models/terrain/mount_fuji_volcano_wide_area_model_-_japan.glb") as PackedScene
	if fuji_scene:
		var fuji := fuji_scene.instantiate() as Node3D
		fuji.name = "MountFujiBackdrop"
		fuji.scale = Vector3(0.029, 0.072, 0.029)
		fuji.position = Vector3(-56.0, -18.0, -780.0)
		fuji.rotation_degrees = Vector3(0.0, 18.0, 0.0)
		var fmat := ShaderMaterial.new()
		fmat.shader = load("res://shaders/mount_fuji.gdshader") as Shader
		fmat.set_shader_parameter("rock_tex", load("res://assets/textures/cdw/rock_face_diff_1k.jpg") as Texture2D)
		fmat.set_shader_parameter("snow_tex", load("res://assets/textures/cdw/snow_02_diff_1k.jpg") as Texture2D)
		fmat.set_shader_parameter("snow_height", 118.0)
		fmat.set_shader_parameter("peak_height", 225.0)
		fmat.set_shader_parameter("peak_center", Vector2(-46.0, -781.0))
		fuji_mat = fmat
		_apply_material_recursive(fuji, fmat)
		_disable_shadows_recursive(fuji)
		add_child(fuji)

	_build_distant_mountain_ring()

func _build_distant_mountain_ring() -> void:
	# Continuous 360° layered forested mountain ranges sealing the valley horizon (zero floating Fuji base!)
	var rings := [
		{"name": "FoothillRangeInner", "center": Vector3(-30.0, -6.0, -140.0), "rx": 300.0, "rz": 265.0, "base_h": 28.0, "amp": 22.0, "col": Color(0.14, 0.25, 0.16), "seed": 1.3},
		{"name": "FoothillRangeOuter", "center": Vector3(-42.0, -8.0, -175.0), "rx": 420.0, "rz": 370.0, "base_h": 42.0, "amp": 32.0, "col": Color(0.14, 0.23, 0.30), "seed": 3.7},
	]
	for cfg in rings:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var segs := 96
		var c: Vector3 = cfg["center"]
		var rx: float = cfg["rx"]; var rz: float = cfg["rz"]
		var bh: float = cfg["base_h"]; var amp: float = cfg["amp"]; var sd: float = cfg["seed"]
		for i in range(segs):
			var a0 := float(i) / float(segs) * TAU
			var a1 := float(i + 1) / float(segs) * TAU
			# Leave a clean scenic low saddle right in front of Mount Fuji (north, a ≈ -PI/2) so Fuji towers grandly!
			var h0 := bh + amp * (0.5 + 0.5 * sin(a0 * 5.0 + sd)) * (0.65 + 0.35 * cos(a0 * 11.0 - sd * 2.0))
			var h1 := bh + amp * (0.5 + 0.5 * sin(a1 * 5.0 + sd)) * (0.65 + 0.35 * cos(a1 * 11.0 - sd * 2.0))
			var d_n0 := absf(wrapf(a0 + PI * 0.5, -PI, PI))
			var d_n1 := absf(wrapf(a1 + PI * 0.5, -PI, PI))
			h0 *= lerpf(0.46, 1.0, smoothstep(0.0, 0.72, d_n0))
			h1 *= lerpf(0.46, 1.0, smoothstep(0.0, 0.72, d_n1))
			var p0_b := Vector3(c.x + cos(a0) * rx, c.y, c.z + sin(a0) * rz)
			var p1_b := Vector3(c.x + cos(a1) * rx, c.y, c.z + sin(a1) * rz)
			var p0_t := Vector3(c.x + cos(a0) * (rx + 42.0), c.y + h0, c.z + sin(a0) * (rz + 42.0))
			var p1_t := Vector3(c.x + cos(a1) * (rx + 42.0), c.y + h1, c.z + sin(a1) * (rz + 42.0))
			var u0 := float(i) * 0.25; var u1 := float(i + 1) * 0.25
			_add_quad_uv(st, p0_b, p1_b, p1_t, p0_t, Vector2(u0, 1.0), Vector2(u1, 1.0), Vector2(u1, 0.0), Vector2(u0, 0.0))
		st.generate_normals()
		var mi := MeshInstance3D.new()
		mi.name = cfg["name"]
		mi.mesh = st.commit()
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = load("res://assets/textures/cdw/forrest_ground_01_diff_1k.jpg") as Texture2D
		mat.albedo_color = cfg["col"]
		mat.roughness = 0.98
		mat.metallic = 0.0
		mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

func _build_multimesh_foliage_and_rocks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026

	# A. Jagged wet dark river boulders along the river shoreline beyond the pagoda terrace (1 draw call!)
	var rock_mesh := _make_jagged_rock_mesh()
	var rock_mm := MultiMesh.new()
	rock_mm.transform_format = MultiMesh.TRANSFORM_3D
	rock_mm.mesh = rock_mesh
	var rock_count := 95
	rock_mm.instance_count = rock_count
	for i in range(rock_count):
		var rz := rng.randf_range(-196.0, -76.0)
		var cx := -4.0 * clampf((-rz - 30.0) / 80.0, 0.0, 1.0)
		var rx := rng.randf_range(7.8 + cx, 34.5)
		var sx := rng.randf_range(0.65, 2.35)
		var sy := rng.randf_range(0.42, 1.05)
		var sz := rng.randf_range(0.65, 2.15)
		var ry := RIVER_WATER_Y + sy * 0.26
		rock_mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sx, sy, sz)), Vector3(rx, ry, rz)))
	var rock_mmi := MultiMeshInstance3D.new()
	rock_mmi.name = "RiverBoulders"
	rock_mmi.multimesh = rock_mm
	rock_mmi.material_override = _rock_mat
	rock_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rock_mmi)

	# B. Dense organic Red Azalea Flower Bushes hugging river bank, pagoda terrace top & forest trail! (1 draw call!)
	var bush_mesh := _make_crossed_card_mesh(1.85, 1.40)
	var flw_mm := MultiMesh.new()
	flw_mm.transform_format = MultiMesh.TRANSFORM_3D
	flw_mm.mesh = bush_mesh
	var flw_count := 104
	flw_mm.instance_count = flw_count
	for i in range(flw_count):
		var fx: float; var fy: float; var fz: float
		if i < 32:
			# Along right river edge beyond pagoda terrace
			fz = rng.randf_range(-148.0, -76.0)
			var cx := -4.0 * clampf((-fz - 30.0) / 80.0, 0.0, 1.0)
			fx = rng.randf_range(7.4 + cx, 9.8 + cx)
			fy = 0.08 + rng.randf_range(0.0, 0.24)
		elif i < 58:
			# Tucked along the top moss edge of the right stone retaining wall & left garden edge!
			fz = rng.randf_range(-68.0, -6.0)
			var cx := -4.0 * clampf((-fz - 30.0) / 80.0, 0.0, 1.0)
			if i % 2 == 0:
				fx = rng.randf_range(8.2 + cx, 10.6 + cx)
				fy = 2.02
			else:
				fx = rng.randf_range(-10.2 + cx, -8.2 + cx)
				fy = 0.06
		else:
			var s := get_sample_at_dist(rng.randf_range(DIRT_START_M - 30.0, DIRT_END_M + 30.0))
			var side := 1.0 if rng.randf() > 0.5 else -1.0
			var p: Vector3 = s["pos"] + s["right"] * (side * rng.randf_range(6.8, 9.5))
			fx = p.x; fy = p.y + 0.14; fz = p.z
		var sc := rng.randf_range(0.82, 1.42)
		flw_mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc, sc)), Vector3(fx, fy + 0.44 * sc, fz)))
	var flw_mmi := MultiMeshInstance3D.new()
	flw_mmi.name = "RedAzaleaFlowers"
	flw_mmi.multimesh = flw_mm
	flw_mmi.material_override = _azalea_mat
	flw_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flw_mmi)

	# C. Optimized dense Japanese cedar forest (540 trees, 3 tiers -> low overdraw, smooth 30-60 FPS on Android!)
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.20; trunk_mesh.bottom_radius = 0.42
	trunk_mesh.height = 6.2; trunk_mesh.radial_segments = 6

	var foliage_mesh := _make_tiered_pine_foliage_mesh()
	var t_xforms: Array[Transform3D] = []
	var f_xforms: Array[Transform3D] = []

	for i in range(440):
		var d: float; var side: float; var lat: float
		if i < 125:
			d = rng.randf_range(0.0, 210.0)
			side = 1.0 if i % 3 != 0 else -1.0
			lat = rng.randf_range(36.0, 88.0) if side > 0.0 else rng.randf_range(22.0, 62.0)
		elif i < 220:
			# Extra lush overhanging jungle bushes/trees framing the BROWN forest mountain dirt trail!
			d = rng.randf_range(DIRT_START_M - 20.0, DIRT_END_M + 20.0)
			side = 1.0 if i % 2 == 0 else -1.0
			lat = rng.randf_range(8.5, 48.0)
		else:
			d = rng.randf_range(0.0, total_length)
			side = 1.0 if rng.randf() > 0.46 else -1.0
			lat = rng.randf_range(36.0, 86.0) if (d < 200.0 and side > 0.0) else rng.randf_range(13.5, 72.0)
		var s := get_sample_at_dist(d)
		var wp := _terrain_point(s["pos"], s["right"], lat * side)
		if d < 145.0 and side < 0.0 and lat < 23.0: continue
		if d > 350.0 and d < 420.0 and side < 0.0 and lat < 30.0: continue
		var sc := rng.randf_range(1.15, 2.45)
		var rot := Basis(Vector3.UP, rng.randf() * TAU)
		t_xforms.append(Transform3D(rot.scaled(Vector3(sc, sc, sc)), wp + Vector3.UP * (1.8 * sc)))
		f_xforms.append(Transform3D(rot.scaled(Vector3(sc, sc * rng.randf_range(0.95, 1.25), sc)), wp + Vector3.UP * (0.4 * sc)))

	var tr_mm := MultiMesh.new()
	tr_mm.transform_format = MultiMesh.TRANSFORM_3D; tr_mm.mesh = trunk_mesh; tr_mm.instance_count = t_xforms.size()
	for i in range(t_xforms.size()): tr_mm.set_instance_transform(i, t_xforms[i])
	var tr_mmi := MultiMeshInstance3D.new()
	tr_mmi.name = "ForestTrunks"; tr_mmi.multimesh = tr_mm; tr_mmi.material_override = _trunk_mat
	tr_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_trees_container.add_child(tr_mmi)

	var fn_mm := MultiMesh.new()
	fn_mm.transform_format = MultiMesh.TRANSFORM_3D; fn_mm.mesh = foliage_mesh; fn_mm.instance_count = f_xforms.size()
	for i in range(f_xforms.size()): fn_mm.set_instance_transform(i, f_xforms[i])
	var fn_mmi := MultiMeshInstance3D.new()
	fn_mmi.name = "ForestCanopies"; fn_mmi.multimesh = fn_mm; fn_mmi.material_override = _pine_mat
	fn_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_trees_container.add_child(fn_mmi)

	# D. Optimized roadside grass tufts (260 tufts in 1 draw call!)
	var tuft_mesh := _make_crossed_card_mesh(1.15, 0.92)
	var grass_mat := StandardMaterial3D.new()
	grass_mat.albedo_texture = _grass_tex1
	grass_mat.albedo_color = Color(0.58, 0.72, 0.44)
	grass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	grass_mat.alpha_scissor_threshold = 0.42
	grass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	grass_mat.roughness = 0.94

	var g_mm := MultiMesh.new()
	g_mm.transform_format = MultiMesh.TRANSFORM_3D; g_mm.mesh = tuft_mesh
	var g_xforms: Array[Transform3D] = []
	for i in range(260):
		var d := rng.randf_range(0.0, 175.0) if i < 105 else rng.randf_range(0.0, total_length)
		var s := get_sample_at_dist(d)
		var side := -1.0 if i % 2 == 0 else 1.0
		var lat := rng.randf_range(6.9, 12.8) if side < 0.0 else rng.randf_range(6.9, 8.6)
		var wp := _terrain_point(s["pos"], s["right"], lat * side)
		# Keep grass tufts off the steep right stone retaining wall drop (z = -74..12)!
		if side > 0.0 and wp.z <= 12.0 and wp.z >= -74.0:
			continue
		var sc := rng.randf_range(0.65, 1.38)
		g_xforms.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc, sc)), wp + Vector3.UP * (0.28 * sc)))
	g_mm.instance_count = g_xforms.size()
	for i in range(g_xforms.size()):
		g_mm.set_instance_transform(i, g_xforms[i])
	var g_mmi := MultiMeshInstance3D.new()
	g_mmi.name = "GrassTuftsMultiMesh"; g_mmi.multimesh = g_mm; g_mmi.material_override = grass_mat
	g_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	grass_container.add_child(g_mmi)

func _build_falling_sakura_petals() -> void:
	petals_particles = CPUParticles3D.new()
	petals_particles.name = "SakuraPetals"
	petals_particles.position = Vector3(-2.0, 6.5, -35.0)
	petals_particles.amount = 42
	petals_particles.lifetime = 5.5
	petals_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	petals_particles.emission_box_extents = Vector3(24.0, 3.0, 44.0)
	petals_particles.direction = Vector3(0.6, -1.0, 0.25)
	petals_particles.spread = 35.0
	petals_particles.gravity = Vector3(0.2, -0.8, 0.1)
	petals_particles.initial_velocity_min = 0.8; petals_particles.initial_velocity_max = 2.0
	petals_particles.scale_amount_min = 0.16; petals_particles.scale_amount_max = 0.30
	petals_particles.angular_velocity_min = -90.0; petals_particles.angular_velocity_max = 90.0
	var q := QuadMesh.new(); q.size = Vector2(0.55, 0.55)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/textures/sakura_petal.png") as Texture2D
	mat.albedo_color = Color(1.0, 0.84, 0.90, 0.92)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	q.material = mat
	petals_particles.mesh = q
	add_child(petals_particles)

func _build_morning_mist() -> void:
	# Soft drifting low morning fog wisps over the lake & distant forest (1 draw call, zero lag!)
	mist_particles = CPUParticles3D.new()
	mist_particles.name = "MorningMistWisps"
	mist_particles.position = Vector3(16.0, 2.2, -85.0)
	mist_particles.amount = 16
	mist_particles.lifetime = 12.0
	mist_particles.preprocess = 6.0
	mist_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	mist_particles.emission_box_extents = Vector3(36.0, 2.5, 95.0)
	mist_particles.direction = Vector3(0.2, 0.05, 0.8)
	mist_particles.spread = 22.0
	mist_particles.gravity = Vector3.ZERO
	mist_particles.initial_velocity_min = 0.4; mist_particles.initial_velocity_max = 1.1
	mist_particles.scale_amount_min = 12.0; mist_particles.scale_amount_max = 22.0
	var q := QuadMesh.new(); q.size = Vector2(1.0, 0.5)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/textures/mist_wisp.png") as Texture2D
	mat.albedo_color = Color(0.92, 0.95, 0.99, 0.24)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	q.material = mat
	mist_particles.mesh = q
	add_child(mist_particles)

func _place_along_track(scene: PackedScene, node_name: String, dist_m: float, lat: float, yaw_add_deg: float, sc: float) -> Node3D:
	var s := get_sample_at_dist(dist_m)
	var wp: Vector3 = _terrain_point(s["pos"], s["right"], lat)
	return _place_grounded(scene, node_name, wp, rad_to_deg(atan2(-s["fwd"].x, -s["fwd"].z)) + yaw_add_deg, sc)

func _place_grounded(scene: PackedScene, node_name: String, pos: Vector3, yaw_deg: float, sc: float) -> Node3D:
	var wrapper := Node3D.new(); wrapper.name = node_name; add_child(wrapper)
	var inst := scene.instantiate() as Node3D; inst.scale = Vector3(sc, sc, sc); wrapper.add_child(inst)
	var aabb := _compute_combined_aabb(inst)
	if aabb.size.length_squared() > 0.001: inst.position.y -= aabb.position.y * sc
	wrapper.position = pos; wrapper.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	return wrapper

func _place_grounded_centered(scene: PackedScene, node_name: String, pos: Vector3, yaw_deg: float, sc: float) -> Node3D:
	var wrapper := Node3D.new(); wrapper.name = node_name; add_child(wrapper)
	var inst := scene.instantiate() as Node3D; inst.scale = Vector3(sc, sc, sc); wrapper.add_child(inst)
	var aabb := _compute_combined_aabb(inst)
	if aabb.size.length_squared() > 0.001:
		var c := aabb.get_center()
		inst.position = Vector3(-c.x * sc, -aabb.position.y * sc, -c.z * sc)
	wrapper.position = pos; wrapper.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	return wrapper

func _compute_combined_aabb(root: Node3D) -> AABB:
	var combined := AABB(); var found := false
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var item: Array = stack.pop_back(); var nd: Node = item[0]; var xf: Transform3D = item[1]
		if nd is Node3D:
			var n3 := nd as Node3D
			var cur_xf := xf * n3.transform if n3 != root else Transform3D.IDENTITY
			if n3 is MeshInstance3D:
				var mi := n3 as MeshInstance3D
				if mi.mesh:
					var b := cur_xf * mi.mesh.get_aabb()
					combined = b if not found else combined.merge(b); found = true
			for c in n3.get_children(): stack.append([c, cur_xf])
	return combined

func _tint_house_sakura(root: Node) -> void:
	# Gives Japanese houses a soft dreamy warm pink sakura ambiance matching the reference vibe!
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		if mi.mesh:
			mi.visibility_range_end = 260.0
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(s)
				if mat is BaseMaterial3D:
					var nm := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
					nm.albedo_color = nm.albedo_color * Color(1.04, 0.94, 0.96)
					mi.set_surface_override_material(s, nm)
	for c in root.get_children(): _tint_house_sakura(c)

func _prepare_lake_terrain_model(root: Node) -> void:
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var pnl := mi.get_parent().name.to_lower() if mi.get_parent() else ""
		if pnl.contains("water"):
			mi.material_override = _water_mat
			mi.layers = 2
		else:
			mi.material_override = _ground_mat
	for c in root.get_children(): _prepare_lake_terrain_model(c)

func _fix_foliage_alpha(root: Node, vis_end: float) -> void:
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		mi.visibility_range_end = vis_end
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh:
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(s)
				if mat is BaseMaterial3D:
					var mn := mat.resource_name.to_lower()
					if mn.contains("blossom") or mn.contains("sakura") or mn.contains("flower") or mn.contains("petal") or mn == "material" or mn == "material.003":
						var nm := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
						nm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
						nm.alpha_scissor_threshold = 0.34
						nm.cull_mode = BaseMaterial3D.CULL_DISABLED
						if mn.contains("blossom") or mn.contains("sakura") or mn.contains("flower") or mn.contains("petal"):
							nm.albedo_color = Color(1.22, 0.94, 1.00)
							nm.roughness = 0.78
							nm.emission_enabled = true
							nm.emission = Color(1.0, 0.84, 0.90)
							nm.emission_energy_multiplier = 0.22
						mi.set_surface_override_material(s, nm)
	for c in root.get_children(): _fix_foliage_alpha(c, vis_end)

func _apply_grass_chunk_fix(root: Node) -> void:
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 52.0
		var pnl := mi.get_parent().name.to_lower() if mi.get_parent() else ""
		# Hide the invisible 52,188-tri ground micro-mesh & 18k Forest001 to eliminate Android lag!
		if pnl.contains("ground") or pnl.contains("forest001"):
			mi.visible = false
			return
		if mi.mesh:
			for s in range(mi.mesh.get_surface_count()):
				var nm := StandardMaterial3D.new()
				nm.albedo_texture = _grass_tex2 if pnl.contains("r12") else _grass_tex1
				nm.albedo_color = Color(0.62, 0.76, 0.48)
				nm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				nm.alpha_scissor_threshold = 0.42
				nm.cull_mode = BaseMaterial3D.CULL_DISABLED
				nm.roughness = 0.94
				mi.set_surface_override_material(s, nm)
	for c in root.get_children(): _apply_grass_chunk_fix(c)

func _optimize_static_prop(root: Node, vis_end: float) -> void:
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = vis_end
	for c in root.get_children(): _optimize_static_prop(c, vis_end)

func _fix_matte_tint(root: Node, tint: Color, vis_end: float, cast_sh: bool = false) -> void:
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_sh else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = vis_end
		if mi.mesh:
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(s)
				if mat is BaseMaterial3D:
					var nm := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
					nm.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
					nm.albedo_color = tint
					nm.roughness = 0.94
					nm.metallic = 0.0
					nm.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
					nm.cull_mode = BaseMaterial3D.CULL_DISABLED
					mi.set_surface_override_material(s, nm)
	for c in root.get_children(): _fix_matte_tint(c, tint, vis_end, cast_sh)

func _enable_shadows_recursive(root: Node) -> void:
	if root is MeshInstance3D:
		(root as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for c in root.get_children(): _enable_shadows_recursive(c)

func _disable_shadows_recursive(root: Node) -> void:
	if root is MeshInstance3D:
		(root as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in root.get_children(): _disable_shadows_recursive(c)

func _apply_material_recursive(root: Node, mat: Material) -> void:
	if root is MeshInstance3D:
		(root as MeshInstance3D).material_override = mat
	for c in root.get_children(): _apply_material_recursive(c, mat)

func _make_crossed_card_mesh(w: float, h: float) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ang_deg in [0.0, 90.0]: # 2 crisp crossed quads = 33% less mobile overdraw!
		var a := deg_to_rad(ang_deg)
		var dx := cos(a) * (w * 0.5); var dz := sin(a) * (w * 0.5)
		_add_quad_uv(st, Vector3(-dx, -h * 0.45, -dz), Vector3(dx, -h * 0.45, dz), Vector3(dx, h * 0.55, dz), Vector3(-dx, h * 0.55, -dz), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0))
	st.generate_normals(); return st.commit()

func _make_tiered_pine_foliage_mesh() -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Full tall tapered Japanese Sugi cedar silhouette (3 intersecting angles = lush volume from every view!)
	for tr in [{"y": 0.4, "w": 5.8, "h": 11.2}, {"y": 4.2, "w": 4.0, "h": 7.6}]:
		var y0: float = tr["y"]; var hw: float = tr["w"] * 0.5; var h: float = tr["h"]
		for ang_deg in [0.0, 60.0, 120.0]:
			var a := deg_to_rad(ang_deg)
			var dx := cos(a) * hw; var dz := sin(a) * hw
			_add_quad_uv(st, Vector3(-dx, y0, -dz), Vector3(dx, y0, dz), Vector3(dx, y0 + h, dz), Vector3(-dx, y0 + h, -dz), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0))
	st.generate_normals(); return st.commit()

func _make_jagged_rock_mesh() -> ArrayMesh:
	var st := SurfaceTool.new(); var sm := SphereMesh.new()
	sm.radial_segments = 6; sm.rings = 4; sm.radius = 0.65; sm.height = 0.85
	st.create_from(sm, 0)
	var arr := st.commit_to_arrays(); var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in range(verts.size()):
		var v := verts[i]
		verts[i] = v * (0.78 + 0.34 * sin(v.x * 5.2 + v.z * 4.7) * cos(v.y * 6.1))
	arr[Mesh.ARRAY_VERTEX] = verts
	var out := ArrayMesh.new(); out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var st2 := SurfaceTool.new(); st2.create_from(out, 0); st2.generate_normals(); return st2.commit()

func _add_wall_box(st: SurfaceTool, a: Vector3, b: Vector3, h: float, thick: float) -> void:
	var dir := (b - a).normalized(); var side := dir.cross(Vector3.UP).normalized() * (thick * 0.5)
	var a0 := a - side; var a1 := a + side; var b0 := b - side; var b1 := b + side; var up := Vector3.UP * h
	var ln := a.distance_to(b) * 0.25
	_add_quad_uv(st, a1, b1, b1 + up, a1 + up, Vector2(0, 1), Vector2(ln, 1), Vector2(ln, 0), Vector2(0, 0))
	_add_quad_uv(st, b0, a0, a0 + up, b0 + up, Vector2(0, 1), Vector2(ln, 1), Vector2(ln, 0), Vector2(0, 0))
	_add_quad_uv(st, a0 + up, a1 + up, b1 + up, b0 + up, Vector2(0, 0), Vector2(0.2, 0), Vector2(0.2, ln), Vector2(0, ln))

func _add_quad_uv(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2) -> void:
	st.set_uv(ua); st.add_vertex(a); st.set_uv(ub); st.add_vertex(b); st.set_uv(uc); st.add_vertex(c)
	st.set_uv(ua); st.add_vertex(a); st.set_uv(uc); st.add_vertex(c); st.set_uv(ud); st.add_vertex(d)

func _add_beam(st: SurfaceTool, a: Vector3, b: Vector3, r: float, side_ref: Vector3) -> void:
	var dir := (b - a).normalized(); var s := dir.cross(Vector3.UP).normalized()
	if s.length_squared() < 0.01: s = side_ref.normalized()
	var u := s.cross(dir).normalized()
	var offs: Array[Vector3] = [s * r, u * r, -s * r, -u * r]
	for k in range(4):
		var o0: Vector3 = offs[k]; var o1: Vector3 = offs[(k + 1) % 4]
		_add_quad_uv(st, a + o0, a + o1, b + o1, b + o0, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))

func _add_post(st: SurfaceTool, a: Vector3, b: Vector3, r: float) -> void:
	var offs: Array[Vector3] = [Vector3(r, 0, r), Vector3(-r, 0, r), Vector3(-r, 0, -r), Vector3(r, 0, -r)]
	for k in range(4):
		var o0: Vector3 = offs[k]; var o1: Vector3 = offs[(k + 1) % 4]
		_add_quad_uv(st, a + o0, a + o1, b + o1, b + o0, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))
