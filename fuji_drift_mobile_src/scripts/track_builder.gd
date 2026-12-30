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
	_build_multimesh_foliage_and_rocks()
	_build_falling_sakura_petals()
	_build_morning_mist()

func _prepare_materials() -> void:
	var sky_tex := load("res://assets/textures/cloud_sky.jpg") as Texture2D

	_road_mat = ShaderMaterial.new()
	_road_mat.shader = load("res://shaders/road_wet_puddle.gdshader") as Shader
	_road_mat.set_shader_parameter("albedo_tex", load("res://assets/textures/road_albedo.jpg") as Texture2D)
	_road_mat.set_shader_parameter("roughness_tex", load("res://assets/textures/road_roughness.png") as Texture2D)
	_road_mat.set_shader_parameter("normal_tex", load("res://assets/textures/road_normal.png") as Texture2D)
	_road_mat.set_shader_parameter("puddle_tex", load("res://assets/textures/road_puddles.png") as Texture2D)
	_road_mat.set_shader_parameter("sky_reflect_tex", sky_tex)
	_road_mat.set_shader_parameter("puddle_strength", 0.58)
	_road_mat.set_shader_parameter("puddle_uv_scale", 0.032)

	# Warm brown muddy forest mountain off-road trail PBR (extracted from seamless_muddy_forest_ground_pbr_texture.glb!)
	_dirt_road_mat = StandardMaterial3D.new()
	_dirt_road_mat.albedo_texture = load("res://assets/textures/dirt_road_albedo.jpg") as Texture2D
	_dirt_road_mat.roughness_texture = load("res://assets/textures/dirt_road_roughness.png") as Texture2D
	_dirt_road_mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	_dirt_road_mat.roughness = 0.94
	_dirt_road_mat.normal_enabled = true
	_dirt_road_mat.normal_texture = load("res://assets/textures/dirt_road_normal.png") as Texture2D
	_dirt_road_mat.normal_scale = 0.95
	_dirt_road_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_curb_mat = StandardMaterial3D.new()
	_curb_mat.albedo_texture = load("res://assets/textures/curb_concrete.jpg") as Texture2D
	_curb_mat.albedo_color = Color(0.74, 0.72, 0.68)
	_curb_mat.roughness = 0.92

	# Textured brushed galvanized metal guardrail
	_rail_mat = StandardMaterial3D.new()
	_rail_mat.albedo_texture = load("res://assets/textures/guardrail_metal.jpg") as Texture2D
	_rail_mat.albedo_color = Color(0.78, 0.80, 0.78)
	_rail_mat.metallic = 0.76
	_rail_mat.roughness = 0.30

	_ground_mat = StandardMaterial3D.new()
	_ground_mat.albedo_texture = load("res://assets/textures/ground_albedo.jpg") as Texture2D
	_ground_mat.albedo_color = Color(0.46, 0.54, 0.38)
	_ground_mat.roughness_texture = load("res://assets/textures/ground_roughness.png") as Texture2D
	_ground_mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	_ground_mat.roughness = 0.96
	_ground_mat.normal_enabled = true
	_ground_mat.normal_texture = load("res://assets/textures/ground_normal.png") as Texture2D
	_ground_mat.normal_scale = 0.72
	_ground_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_water_mat = ShaderMaterial.new()
	_water_mat.shader = load("res://shaders/water_river.gdshader") as Shader
	_water_mat.set_shader_parameter("normal_tex", load("res://assets/textures/water_normal.png") as Texture2D)
	_water_mat.set_shader_parameter("sky_reflect_tex", sky_tex)
	_water_mat.set_shader_parameter("use_planar", 0.0)

	_pole_mat = StandardMaterial3D.new()
	_pole_mat.albedo_color = Color(0.39, 0.38, 0.36)
	_pole_mat.roughness = 0.92
	_wire_mat = StandardMaterial3D.new()
	_wire_mat.albedo_color = Color(0.06, 0.06, 0.07)
	_wire_mat.roughness = 0.65

	_rock_mat = StandardMaterial3D.new()
	_rock_mat.albedo_color = Color(0.16, 0.17, 0.19)
	_rock_mat.roughness = 0.34
	_rock_mat.metallic = 0.06

	_wall_mat = StandardMaterial3D.new()
	_wall_mat.albedo_texture = load("res://assets/textures/curb_concrete.jpg") as Texture2D
	_wall_mat.albedo_color = Color(0.76, 0.68, 0.66) # Subtle warm sakura tint on village walls!
	_wall_mat.roughness = 0.92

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
	_pine_mat.roughness = 0.88

	_azalea_mat = StandardMaterial3D.new()
	_azalea_mat.albedo_texture = load("res://assets/textures/azalea_bush.png") as Texture2D
	_azalea_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_azalea_mat.alpha_scissor_threshold = 0.40
	_azalea_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_azalea_mat.roughness = 0.84

	_grass_tex1 = load("res://assets/textures/grass_tuft.png") as Texture2D
	_grass_tex2 = load("res://assets/textures/grass_clump2.png") as Texture2D

func _setup_planar_reflection() -> void:
	# Lean 256x144 SubViewport used ONLY on HIGH preset so default/MEDIUM runs super smoothly on Android!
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
	_refl_cam.near = 0.5
	_refl_cam.far = 1800.0
	_refl_viewport.add_child(_refl_cam)
	add_child(_refl_viewport)

	_water_mat.set_shader_parameter("planar_reflect_tex", _refl_viewport.get_texture())
	_water_mat.set_shader_parameter("use_planar", 0.0)

func set_planar_reflection_enabled(enabled: bool) -> void:
	_planar_enabled = enabled
	if _refl_viewport:
		_refl_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if enabled else SubViewport.UPDATE_DISABLED
	if _water_mat:
		_water_mat.set_shader_parameter("use_planar", 1.0 if enabled else 0.0)

func set_puddle_strength(strength: float) -> void:
	if _road_mat:
		_road_mat.set_shader_parameter("puddle_strength", clampf(strength, 0.0, 1.0))

func update_planar_reflection(main_cam: Camera3D) -> void:
	if not _planar_enabled or main_cam == null or _refl_cam == null:
		return
	var pos := main_cam.global_position
	var fwd := -main_cam.global_transform.basis.z
	var up := main_cam.global_transform.basis.y
	var mpos := Vector3(pos.x, 2.0 * RIVER_WATER_Y - pos.y, pos.z)
	var mfwd := Vector3(fwd.x, -fwd.y, fwd.z).normalized()
	var mup := Vector3(-up.x, up.y, -up.z).normalized()
	_refl_cam.global_position = mpos
	_refl_cam.look_at(mpos + mfwd * 20.0, mup)
	_refl_cam.fov = main_cam.fov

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
	road_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(road_mi)

	st_dirt.generate_normals(); st_dirt.generate_tangents()
	var dirt_mi := MeshInstance3D.new()
	dirt_mi.name = "MountainDirtTrail"
	dirt_mi.mesh = st_dirt.commit()
	dirt_mi.material_override = _dirt_road_mat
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
	floor_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor_mi)

func _terrain_point(road_pt: Vector3, right_vec: Vector3, lat: float) -> Vector3:
	var wp := road_pt + right_vec * lat
	var y := road_pt.y + 0.02
	var abs_lat := absf(lat)

	var in_river_z := wp.z < 52.0 and wp.z > -205.0 and lat > 0.0
	if in_river_z:
		var z_fade := clampf(minf((52.0 - wp.z) / 22.0, (wp.z - (-205.0)) / 30.0), 0.0, 1.0)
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
	# Wide scenic turquoise river/lake hugging right side of starting curve!
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z_start := 52.0
	var z_end := -202.0
	var segs := 40
	for i in range(segs):
		var t0 := float(i) / float(segs)
		var t1 := float(i + 1) / float(segs)
		var z0 := lerpf(z_start, z_end, t0)
		var z1 := lerpf(z_start, z_end, t1)
		# Gently curve lake left edge matching the curving starting road!
		var curve_x0 := -4.0 * clampf((-z0 - 30.0) / 80.0, 0.0, 1.0)
		var curve_x1 := -4.0 * clampf((-z1 - 30.0) / 80.0, 0.0, 1.0)
		_add_quad_uv(
			st,
			Vector3(7.0 + curve_x0, RIVER_WATER_Y, z0),
			Vector3(7.0 + curve_x1, RIVER_WATER_Y, z1),
			Vector3(40.0, RIVER_WATER_Y, z1),
			Vector3(40.0, RIVER_WATER_Y, z0),
			Vector2(0.0, t0 * 9.0),
			Vector2(0.0, t1 * 9.0),
			Vector2(1.0, t1 * 9.0),
			Vector2(1.0, t0 * 9.0)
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

	for d in range(20, 360, 30):
		var s := get_sample_at_dist(float(d))
		var pr: Vector3 = s["pos"] + s["right"] * 6.9
		pole_positions_r.append(pr)
		_add_utility_pole(st_poles, pr, s["right"], 8.8)
		if d < 220:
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
	for seg in [[-10.0, -48.0, -10.2], [-54.0, -96.0, -11.4]]:
		var z0: float = seg[0]; var z1: float = seg[1]; var x: float = seg[2]
		_add_wall_box(st, Vector3(x, 0.0, z0), Vector3(x, 0.0, z1), 1.32, 0.28)
	st.generate_normals()
	var wmi := MeshInstance3D.new()
	wmi.name = "VillageStoneWalls"
	wmi.mesh = st.commit()
	wmi.material_override = _wall_mat
	add_child(wmi)

func _build_user_downloaded_assets() -> void:
	# 1. ALL Traditional Japanese houses strictly on LEFT side (ZERO houses on RIGHT starting bank!)
	# Subtle warm sakura-pink tint on house walls/eaves for cohesive Fuji spring vibe!
	var house_a_scene := load("res://assets/models/houses/dae_final_assignment_milestone_house.glb") as PackedScene
	if house_a_scene:
		for cfg in [
			{"n": "JapaneseHouse_Left1", "p": Vector3(-17.4, 0.0, -28.0), "r": 92.0, "s": 1.02},
			{"n": "JapaneseHouse_Left2", "p": Vector3(-19.6, 0.0, -84.0), "r": 84.0, "s": 1.04},
		]:
			var h := _place_grounded(house_a_scene, cfg["n"], cfg["p"], cfg["r"], cfg["s"])
			if h: _tint_house_sakura(h)
		var hv := _place_along_track(house_a_scene, "JapaneseHouse_Village1", 285.0, -18.0, 90.0, 1.0)
		if hv: _tint_house_sakura(hv)

	var house_b_scene := load("res://assets/models/houses/japanese_house/scene.gltf") as PackedScene
	if house_b_scene:
		for cfg in [
			{"n": "JapaneseHouseB_Left1", "p": Vector3(-17.2, 0.0, -56.0), "r": 88.0, "s": 1.18},
			{"n": "JapaneseHouseB_Left2", "p": Vector3(-21.2, 0.0, -116.0), "r": 80.0, "s": 1.12},
		]:
			var h := _place_grounded(house_b_scene, cfg["n"], cfg["p"], cfg["r"], cfg["s"])
			if h: _tint_house_sakura(h)
		var hbv := _place_along_track(house_b_scene, "JapaneseHouseB_Village", 242.0, -17.5, 90.0, 1.12)
		if hbv: _tint_house_sakura(hbv)

	# 2. Japanese Gas Station along roadside village turnout
	var gas_scene := load("res://assets/models/gas_station/cubicle_japanese_gas_station.glb") as PackedScene
	if gas_scene:
		_place_along_track(gas_scene, "JapaneseGasStation", 380.0, -18.5, 90.0, 0.92)

	# 3. Torii Gate framing the BROWN mountain forest off-road pass!
	var torii_scene := load("res://assets/models/torii/japanese_tori_gate.glb") as PackedScene
	if torii_scene:
		var s := get_sample_at_dist(605.0)
		var gate := _place_grounded(torii_scene, "JapaneseToriiGate", s["pos"], 0.0, 1.08)
		if gate:
			gate.rotation.y = atan2(-s["fwd"].x, -s["fwd"].z)

	# 4. Rich dense Sakura Cherry Blossom trees arching along LEFT village, river far bank & mountain dirt trail!
	var sakura_scene := load("res://assets/models/trees/japanese_cherry_tree_low-poly.glb") as PackedScene
	if sakura_scene:
		var hero_sakura := [
			{"p": Vector3(-10.0, 0.0, -10.0), "s": 1.25, "r": 12.0},
			{"p": Vector3(-11.2, 0.0, -22.0), "s": 1.18, "r": 44.0},
			{"p": Vector3(-10.8, 0.0, -36.0), "s": 1.38, "r": 74.0},
			{"p": Vector3(-11.6, 0.0, -48.0), "s": 1.22, "r": 102.0},
			{"p": Vector3(-12.4, 0.0, -68.0), "s": 1.34, "r": 135.0},
			{"p": Vector3(-13.8, 0.0, -96.0), "s": 1.30, "r": 172.0},
			{"p": Vector3(-16.0, 0.2, -128.0), "s": 1.40, "r": 210.0},
			{"p": Vector3(-20.0, 0.4, -158.0), "s": 1.28, "r": 265.0},
			# Right side pure nature: sakura scattered organically inside green forest beyond lake!
			{"p": Vector3(38.0, 0.8, -28.0), "s": 1.30, "r": 28.0},
			{"p": Vector3(39.0, 1.0, -66.0), "s": 1.38, "r": 84.0},
			{"p": Vector3(38.5, 1.0, -108.0), "s": 1.28, "r": 145.0},
			{"p": Vector3(39.0, 1.2, -150.0), "s": 1.40, "r": 190.0},
		]
		for i in range(hero_sakura.size()):
			var sp: Dictionary = hero_sakura[i]
			var t := _place_grounded(sakura_scene, "SakuraHero_" + str(i), sp["p"], sp["r"], sp["s"])
			if t: _fix_foliage_alpha(t, 240.0)
		for d in range(195, 1000, 46):
			var side := -1.0 if (d / 46) % 2 == 0 else 1.0
			var st := _place_along_track(sakura_scene, "SakuraLoop_" + str(d), float(d), side * 11.4, fmod(float(d) * 3.7, 360.0), randf_range(1.05, 1.38))
			if st: _fix_foliage_alpha(st, 220.0)

	# 5. Street lights along asphalt village avenue (culled cleanly for Android FPS!)
	var lamp_scene := load("res://assets/models/lights/lily_of_the_valley_street_lights.glb") as PackedScene
	if lamp_scene:
		for d in [16.0, 56.0, 96.0, 142.0, 196.0, 260.0, 325.0, 845.0, 920.0]:
			var side := -1.0 if int(d) % 4 == 0 else 1.0
			var lamp := _place_along_track(lamp_scene, "StreetLight_" + str(int(d)), d, side * 6.75, 90.0 if side < 0 else -90.0, 1.0)
			if lamp: _optimize_static_prop(lamp, 135.0)

	# 6. ONE lightweight hero instance of user's simple_grass_chunks.glb (hiding 52k-tri ground micro-mesh to stop Android lag!)
	var grass_glb := load("res://assets/models/grass/simple_grass_chunks.glb") as PackedScene
	if grass_glb:
		var gnode := _place_grounded(grass_glb, "UserGrassHero", Vector3(-7.4, 0.0, -9.0), 32.0, 1.05)
		if gnode:
			_apply_grass_chunk_fix(gnode)
			gnode.get_parent().remove_child(gnode)
			grass_container.add_child(gnode)

	# 7. User's REAL Lake & Terrain Model (`large_stylized_japanese_terrain_mesh.glb`: Water.001_1 + Terrain_0)
	# Positioned visibly on the RIGHT side as the scenic Fuji lakeside & mountain backdrop!
	var terrain_scene := load("res://assets/models/terrain/large_stylized_japanese_terrain_mesh.glb") as PackedScene
	if terrain_scene:
		var t_node := terrain_scene.instantiate() as Node3D
		t_node.name = "JapaneseLakeTerrain"
		t_node.scale = Vector3(0.45, 0.45, 0.45)
		t_node.position = Vector3(265.0, -0.35, -130.0)
		_prepare_lake_terrain_model(t_node)
		add_child(t_node)

	# 8. Majestic Mount Fuji rising on the horizon through golden morning mist!
	var fuji_scene := load("res://assets/models/terrain/mount_fuji_volcano_wide_area_model_-_japan.glb") as PackedScene
	if fuji_scene:
		var fuji := fuji_scene.instantiate() as Node3D
		fuji.name = "MountFujiBackdrop"
		fuji.scale = Vector3(0.025, 0.044, 0.025)
		fuji.position = Vector3(-92.0, -18.0, -700.0)
		fuji.rotation_degrees = Vector3(0.0, 22.0, 0.0)
		_disable_shadows_recursive(fuji)
		add_child(fuji)

func _build_multimesh_foliage_and_rocks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026

	# A. Jagged wet dark river boulders right along the right lake shoreline (1 draw call!)
	var rock_mesh := _make_jagged_rock_mesh()
	var rock_mm := MultiMesh.new()
	rock_mm.transform_format = MultiMesh.TRANSFORM_3D
	rock_mm.mesh = rock_mesh
	var rock_count := 125
	rock_mm.instance_count = rock_count
	for i in range(rock_count):
		var rz := rng.randf_range(-192.0, 44.0)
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

	# B. Dense organic Red Azalea Flower Bushes hugging right lake guardrail & forest trail! (1 draw call!)
	var bush_mesh := _make_crossed_card_mesh(1.85, 1.40)
	var flw_mm := MultiMesh.new()
	flw_mm.transform_format = MultiMesh.TRANSFORM_3D
	flw_mm.mesh = bush_mesh
	var flw_count := 104
	flw_mm.instance_count = flw_count
	for i in range(flw_count):
		var fx: float; var fy: float; var fz: float
		if i < 58:
			fz = rng.randf_range(-132.0, -4.0)
			var cx := -4.0 * clampf((-fz - 30.0) / 80.0, 0.0, 1.0)
			fx = rng.randf_range(7.2 + cx, 9.4 + cx)
			fy = 0.08 + rng.randf_range(0.0, 0.25)
		else:
			var s := get_sample_at_dist(rng.randf_range(DIRT_START_M - 30.0, DIRT_END_M + 30.0))
			var side := 1.0 if rng.randf() > 0.5 else -1.0
			var p: Vector3 = s["pos"] + s["right"] * (side * rng.randf_range(6.8, 9.5))
			fx = p.x; fy = p.y + 0.14; fz = p.z
		var sc := rng.randf_range(0.85, 1.50)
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

	for i in range(540):
		var d: float; var side: float; var lat: float
		if i < 180:
			d = rng.randf_range(0.0, 210.0)
			side = 1.0 if i % 3 != 0 else -1.0
			lat = rng.randf_range(38.0, 88.0) if side > 0.0 else rng.randf_range(24.0, 62.0)
		elif i < 310:
			# Extra lush overhanging jungle bushes/trees framing the BROWN forest mountain dirt trail!
			d = rng.randf_range(DIRT_START_M - 20.0, DIRT_END_M + 20.0)
			side = 1.0 if i % 2 == 0 else -1.0
			lat = rng.randf_range(8.5, 42.0)
		else:
			d = rng.randf_range(0.0, total_length)
			side = 1.0 if rng.randf() > 0.46 else -1.0
			lat = rng.randf_range(38.0, 84.0) if (d < 200.0 and side > 0.0) else rng.randf_range(14.0, 60.0)
		var s := get_sample_at_dist(d)
		var wp := _terrain_point(s["pos"], s["right"], lat * side)
		if d < 145.0 and side < 0.0 and lat < 23.0: continue
		if d > 350.0 and d < 420.0 and side < 0.0 and lat < 30.0: continue
		var sc := rng.randf_range(0.95, 2.25)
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

	# D. Optimized roadside grass tufts (460 tufts in 1 draw call!)
	var tuft_mesh := _make_crossed_card_mesh(1.15, 0.92)
	var grass_mat := StandardMaterial3D.new()
	grass_mat.albedo_texture = _grass_tex1
	grass_mat.albedo_color = Color(0.82, 0.94, 0.70)
	grass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	grass_mat.alpha_scissor_threshold = 0.42
	grass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	grass_mat.roughness = 0.9

	var g_mm := MultiMesh.new()
	g_mm.transform_format = MultiMesh.TRANSFORM_3D; g_mm.mesh = tuft_mesh
	var g_count := 460
	g_mm.instance_count = g_count
	for i in range(g_count):
		var d := rng.randf_range(0.0, 175.0) if i < 180 else rng.randf_range(0.0, total_length)
		var s := get_sample_at_dist(d)
		var side := -1.0 if i % 2 == 0 else 1.0
		var lat := rng.randf_range(6.6, 12.8) if side < 0.0 else rng.randf_range(6.6, 8.2)
		var wp := _terrain_point(s["pos"], s["right"], lat * side)
		var sc := rng.randf_range(0.65, 1.48)
		g_mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc, sc)), wp + Vector3.UP * (0.34 * sc)))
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
				if mat is BaseMaterial3D and mat.resource_name.to_lower().contains("blossom"):
					var nm := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
					nm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					nm.alpha_scissor_threshold = 0.36
					nm.cull_mode = BaseMaterial3D.CULL_DISABLED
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
				nm.albedo_color = Color(0.84, 0.94, 0.72)
				nm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				nm.alpha_scissor_threshold = 0.42
				nm.cull_mode = BaseMaterial3D.CULL_DISABLED
				nm.roughness = 0.9
				mi.set_surface_override_material(s, nm)
	for c in root.get_children(): _apply_grass_chunk_fix(c)

func _optimize_static_prop(root: Node, vis_end: float) -> void:
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = vis_end
	for c in root.get_children(): _optimize_static_prop(c, vis_end)

func _disable_shadows_recursive(root: Node) -> void:
	if root is MeshInstance3D:
		(root as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in root.get_children(): _disable_shadows_recursive(c)

func _make_crossed_card_mesh(w: float, h: float) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ang_deg in [0.0, 90.0]: # 2 crisp crossed quads = 33% less mobile overdraw!
		var a := deg_to_rad(ang_deg)
		var dx := cos(a) * (w * 0.5); var dz := sin(a) * (w * 0.5)
		_add_quad_uv(st, Vector3(-dx, -h * 0.45, -dz), Vector3(dx, -h * 0.45, dz), Vector3(dx, h * 0.55, dz), Vector3(-dx, h * 0.55, -dz), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0))
	st.generate_normals(); return st.commit()

func _make_tiered_pine_foliage_mesh() -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# 3 lush crossed tiers (half the alpha overdraw of 4x3 cards while looking equally dense!)
	for tr in [{"y": 2.4, "w": 6.4, "h": 4.4}, {"y": 5.2, "w": 4.6, "h": 4.2}, {"y": 7.9, "w": 2.8, "h": 3.4}]:
		var y0: float = tr["y"]; var hw: float = tr["w"] * 0.5; var hh: float = tr["h"] * 0.5
		for ang_deg in [0.0, 90.0]:
			var a := deg_to_rad(ang_deg)
			var dx := cos(a) * hw; var dz := sin(a) * hw
			_add_quad_uv(st, Vector3(-dx, y0 - hh * 0.4, -dz), Vector3(dx, y0 - hh * 0.4, dz), Vector3(dx, y0 + hh, dz), Vector3(-dx, y0 + hh, -dz), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0))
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
