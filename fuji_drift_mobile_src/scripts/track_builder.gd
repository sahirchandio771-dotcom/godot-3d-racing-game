extends Node3D
class_name TrackBuilder

const ROAD_HALF_WIDTH := 5.8
const CURB_WIDTH := 0.42
const CURB_HEIGHT := 0.16
const RAIL_X := 6.08
const SAMPLE_STEP := 2.4

var curve: Curve3D
var samples: Array[Dictionary] = [] # {pos, fwd, right, up, dist, progress}
var total_length: float = 1.0

# Exposed scene containers so GraphicsSettings can toggle quality smoothly
var grass_container: Node3D
var extra_trees_container: Node3D
var petals_particles: CPUParticles3D

var _road_mat: StandardMaterial3D
var _curb_mat: StandardMaterial3D
var _rail_mat: StandardMaterial3D
var _ground_mat: StandardMaterial3D
var _water_mat: ShaderMaterial
var _pole_mat: StandardMaterial3D
var _wire_mat: StandardMaterial3D
var _rock_mat: StandardMaterial3D
var _trunk_mat: StandardMaterial3D
var _green_leaf_mat: StandardMaterial3D
var _flower_mat: StandardMaterial3D

var _grass_tex1: Texture2D
var _grass_tex2: Texture2D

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

	_build_road_and_curbs()
	_build_guardrails()
	_build_terrain_skirt()
	_build_river_channel()
	_build_utility_poles_and_wires()
	_build_user_downloaded_assets()
	_build_multimesh_foliage_and_rocks()
	_build_falling_sakura_petals()

func _prepare_materials() -> void:
	# Road PBR extracted from user's asphalt_wet_flat_-_pbr_seamless.glb + faded yellow dashed line
	_road_mat = StandardMaterial3D.new()
	_road_mat.albedo_texture = load("res://assets/textures/road_albedo.jpg") as Texture2D
	_road_mat.roughness_texture = load("res://assets/textures/road_roughness.png") as Texture2D
	_road_mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	_road_mat.roughness = 0.88
	_road_mat.normal_enabled = true
	_road_mat.normal_texture = load("res://assets/textures/road_normal.png") as Texture2D
	_road_mat.normal_scale = 0.65
	_road_mat.metallic = 0.04
	_road_mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX

	# Concrete curb
	_curb_mat = StandardMaterial3D.new()
	_curb_mat.albedo_color = Color(0.64, 0.63, 0.59)
	_curb_mat.roughness = 0.90

	# Brushed silver galvanized steel guardrail (matches Fuji Drift screenshot!)
	_rail_mat = StandardMaterial3D.new()
	_rail_mat.albedo_color = Color(0.76, 0.77, 0.75)
	_rail_mat.metallic = 0.68
	_rail_mat.roughness = 0.34

	# Forest/grass ground PBR extracted from user's seamless_muddy_forest_ground_pbr_texture.glb
	_ground_mat = StandardMaterial3D.new()
	_ground_mat.albedo_texture = load("res://assets/textures/ground_albedo.jpg") as Texture2D
	_ground_mat.roughness_texture = load("res://assets/textures/ground_roughness.png") as Texture2D
	_ground_mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	_ground_mat.roughness = 0.95
	_ground_mat.normal_enabled = true
	_ground_mat.normal_texture = load("res://assets/textures/ground_normal.png") as Texture2D
	_ground_mat.normal_scale = 0.55

	# Turquoise animated river water shader
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = load("res://shaders/water_river.gdshader") as Shader
	_water_mat.set_shader_parameter("normal_tex", load("res://assets/textures/water_normal.png") as Texture2D)

	# Concrete utility pole + black wires
	_pole_mat = StandardMaterial3D.new()
	_pole_mat.albedo_color = Color(0.42, 0.41, 0.39)
	_pole_mat.roughness = 0.92
	_wire_mat = StandardMaterial3D.new()
	_wire_mat.albedo_color = Color(0.08, 0.08, 0.09)
	_wire_mat.roughness = 0.65

	# Wet dark river rock
	_rock_mat = StandardMaterial3D.new()
	_rock_mat.albedo_color = Color(0.24, 0.25, 0.27)
	_rock_mat.roughness = 0.46
	_rock_mat.metallic = 0.05

	# Procedural green mountain tree & red azalea flower materials
	_trunk_mat = StandardMaterial3D.new()
	_trunk_mat.albedo_color = Color(0.29, 0.22, 0.16)
	_trunk_mat.roughness = 0.95

	_green_leaf_mat = StandardMaterial3D.new()
	_green_leaf_mat.albedo_color = Color(0.20, 0.36, 0.15)
	_green_leaf_mat.roughness = 0.88

	_flower_mat = StandardMaterial3D.new()
	_flower_mat.albedo_color = Color(0.86, 0.14, 0.16)
	_flower_mat.roughness = 0.72

	_grass_tex1 = load("res://assets/textures/grass_tuft.png") as Texture2D
	_grass_tex2 = load("res://assets/textures/grass_clump2.png") as Texture2D

func _build_curve() -> void:
	curve = Curve3D.new()
	curve.bake_interval = 1.0
	# Closed smooth counter-clockwise touge loop; spawn is at P0/P1 heading -Z
	var pts: Array[Vector3] = [
		Vector3(   0.0,  0.0,   20.0),
		Vector3(   0.0,  0.0,  -45.0),
		Vector3(   0.0,  0.0, -118.0),
		Vector3(  -8.0,  0.4, -182.0),
		Vector3( -62.0,  2.2, -242.0),
		Vector3(-142.0,  6.0, -252.0),
		Vector3(-224.0, 10.2, -214.0),
		Vector3(-262.0, 12.2, -132.0),
		Vector3(-238.0, 10.0,  -42.0),
		Vector3(-164.0,  5.8,   28.0),
		Vector3(-124.0,  2.8,  100.0),
		Vector3( -64.0,  0.8,  128.0),
		Vector3(  -6.0,  0.1,   86.0),
	]
	for i in range(pts.size()):
		var prev: Vector3 = pts[(i - 1 + pts.size()) % pts.size()]
		var curr: Vector3 = pts[i]
		var nxt: Vector3 = pts[(i + 1) % pts.size()]
		var tangent: Vector3 = (nxt - prev).normalized() * (minf(curr.distance_to(prev), curr.distance_to(nxt)) * 0.34)
		# Keep starting straight razor straight for screenshot composition!
		if i == 0 or i == 1:
			tangent = Vector3(0.0, 0.0, -18.0)
		elif i == 2:
			tangent = Vector3(-1.5, 0.0, -20.0)
		curve.add_point(curr, -tangent, tangent)
	# Close loop smoothly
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
		samples.append({
			"pos": p,
			"fwd": fwd,
			"right": right,
			"up": up,
			"dist": d,
			"progress": d / total_length,
		})

func get_spawn_transform() -> Transform3D:
	# Start at z = 0 on the straight stretch looking straight down -Z toward Mt. Fuji!
	var pos := Vector3(0.0, 0.04, 0.0)
	return Transform3D(Basis.IDENTITY, pos)

func get_sample_at_dist(d: float) -> Dictionary:
	var wd := fposmod(d, total_length)
	var idx := clampi(int(round(wd / SAMPLE_STEP)) % samples.size(), 0, samples.size() - 1)
	return samples[idx]

func query_road_state(world_pos: Vector3) -> Dictionary:
	# Fast closest sample search on baked loop (accurate to <0.5m, super fast on mobile CPU!)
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

	# Linear refine against neighboring segment
	var s0: Dictionary = samples[best_idx]
	var s_prev: Dictionary = samples[(best_idx - 1 + samples.size()) % samples.size()]
	var s_next: Dictionary = samples[(best_idx + 1) % samples.size()]
	var seg_vec: Vector3 = (s_next["pos"] - s_prev["pos"])
	var seg_len := maxf(0.001, seg_vec.length())
	var seg_dir := seg_vec / seg_len
	var rel: Vector3 = world_pos - s0["pos"]
	var t_proj := clampf(rel.dot(seg_dir), -SAMPLE_STEP, SAMPLE_STEP)
	var road_pt: Vector3 = s0["pos"] + seg_dir * t_proj
	var fwd: Vector3 = seg_dir
	var right: Vector3 = fwd.cross(Vector3.UP).normalized()
	var normal: Vector3 = right.cross(fwd).normalized()
	if normal.y < 0.0:
		normal = -normal
	var lateral := (world_pos - road_pt).dot(right)
	return {
		"point": road_pt,
		"forward": fwd,
		"right": right,
		"normal": normal,
		"lateral": lateral,
		"progress": float(s0["progress"]),
	}

func _build_road_and_curbs() -> void:
	var st_road := SurfaceTool.new()
	st_road.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_curb := SurfaceTool.new()
	st_curb.begin(Mesh.PRIMITIVE_TRIANGLES)

	var n := samples.size()
	var tile_len := 10.5 # UV repeats cleanly every 10.5m along road

	for i in range(n):
		var s0 := samples[i]
		var s1 := samples[(i + 1) % n]
		var p0: Vector3 = s0["pos"]
		var r0: Vector3 = s0["right"]
		var p1: Vector3 = s1["pos"]
		var r1: Vector3 = s1["right"]
		var v0 := float(s0["dist"]) / tile_len
		var v1 := (float(s1["dist"]) if i + 1 < n else total_length) / tile_len

		# Road quad
		var l0 := p0 - r0 * ROAD_HALF_WIDTH
		var rr0 := p0 + r0 * ROAD_HALF_WIDTH
		var l1 := p1 - r1 * ROAD_HALF_WIDTH
		var rr1 := p1 + r1 * ROAD_HALF_WIDTH
		_add_quad_uv(st_road, l0, rr0, rr1, l1, Vector2(0, v0), Vector2(1, v0), Vector2(1, v1), Vector2(0, v1))

		# Left & Right concrete curbs
		for side: float in [-1.0, 1.0]:
			var in_off: float = ROAD_HALF_WIDTH * side
			var out_off: float = (ROAD_HALF_WIDTH + CURB_WIDTH) * side
			var i0_b: Vector3 = p0 + r0 * in_off
			var i1_b: Vector3 = p1 + r1 * in_off
			var i0_t: Vector3 = i0_b + Vector3.UP * CURB_HEIGHT
			var i1_t: Vector3 = i1_b + Vector3.UP * CURB_HEIGHT
			var o0_t: Vector3 = p0 + r0 * out_off + Vector3.UP * CURB_HEIGHT
			var o1_t: Vector3 = p1 + r1 * out_off + Vector3.UP * CURB_HEIGHT
			var o0_b: Vector3 = p0 + r0 * out_off - Vector3.UP * 0.6
			var o1_b: Vector3 = p1 + r1 * out_off - Vector3.UP * 0.6

			if side > 0:
				_add_quad_uv(st_curb, i0_b, i0_t, i1_t, i1_b, Vector2(0, v0), Vector2(0.2, v0), Vector2(0.2, v1), Vector2(0, v1))
				_add_quad_uv(st_curb, i0_t, o0_t, o1_t, i1_t, Vector2(0.2, v0), Vector2(0.7, v0), Vector2(0.7, v1), Vector2(0.2, v1))
				_add_quad_uv(st_curb, o0_t, o0_b, o1_b, o1_t, Vector2(0.7, v0), Vector2(1, v0), Vector2(1, v1), Vector2(0.7, v1))
			else:
				_add_quad_uv(st_curb, i1_b, i1_t, i0_t, i0_b, Vector2(0, v1), Vector2(0.2, v1), Vector2(0.2, v0), Vector2(0, v0))
				_add_quad_uv(st_curb, i1_t, o1_t, o0_t, i0_t, Vector2(0.2, v1), Vector2(0.7, v1), Vector2(0.7, v0), Vector2(0.2, v0))
				_add_quad_uv(st_curb, o1_t, o1_b, o0_b, o0_t, Vector2(0.7, v1), Vector2(1, v1), Vector2(1, v0), Vector2(0.7, v0))

	st_road.generate_normals()
	st_road.generate_tangents()
	var road_mi := MeshInstance3D.new()
	road_mi.name = "AsphaltRoad"
	road_mi.mesh = st_road.commit()
	road_mi.material_override = _road_mat
	road_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(road_mi)

	st_curb.generate_normals()
	var curb_mi := MeshInstance3D.new()
	curb_mi.name = "ConcreteCurbs"
	curb_mi.mesh = st_curb.commit()
	curb_mi.material_override = _curb_mat
	curb_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(curb_mi)

func _build_guardrails() -> void:
	# Batched 3-bar horizontal silver steel railings on BOTH sides (matches reference screenshot!)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var rail_heights: Array[float] = [0.40, 0.68, 0.96]
	var rail_thick: float = 0.042
	var n := samples.size()

	for i in range(n):
		var s0 := samples[i]
		var s1 := samples[(i + 1) % n]
		var p0: Vector3 = s0["pos"]
		var r0: Vector3 = s0["right"]
		var p1: Vector3 = s1["pos"]
		var r1: Vector3 = s1["right"]

		for side: float in [-1.0, 1.0]:
			var base0: Vector3 = p0 + r0 * (RAIL_X * side)
			var base1: Vector3 = p1 + r1 * (RAIL_X * side)

			# Leave tiny scenic opening at Gas Station turnout (s ~ 370..405m, left side)
			var dist_m: float = s0["dist"]
			if side < 0.0 and dist_m > 368.0 and dist_m < 402.0:
				continue

			for rh: float in rail_heights:
				var a: Vector3 = base0 + Vector3.UP * rh
				var b: Vector3 = base1 + Vector3.UP * rh
				_add_beam(st, a, b, rail_thick, r0 * side)

			# Vertical post every 2nd sample (~4.8m -> clean spacing + low poly count!)
			if i % 2 == 0:
				var pb: Vector3 = base0 + Vector3.UP * (CURB_HEIGHT - 0.05)
				var pt: Vector3 = base0 + Vector3.UP * 1.02
				_add_post(st, pb, pt, 0.055)

	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "MetalGuardrails"
	mi.mesh = st.commit()
	mi.material_override = _rail_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(mi)

func _build_terrain_skirt() -> void:
	# Continuous terrain bands along BOTH sides of the road (smoothly sculpted river channel + mountain slopes!)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var offsets_right := [6.2, 8.2, 11.2, 16.5, 22.5, 27.5, 36.0, 56.0, 92.0, 145.0]
	var offsets_left := [-6.2, -9.0, -16.0, -28.0, -45.0, -72.0, -110.0, -160.0]

	var n := samples.size()
	for side_cfg in [
		{"offs": offsets_right, "is_right": true},
		{"offs": offsets_left, "is_right": false},
	]:
		var offs: Array = side_cfg["offs"]
		var is_right: bool = side_cfg["is_right"]
		for i in range(n):
			var s0 := samples[i]
			var s1 := samples[(i + 1) % n]
			var p0: Vector3 = s0["pos"]
			var r0: Vector3 = s0["right"]
			var p1: Vector3 = s1["pos"]
			var r1: Vector3 = s1["right"]
			var v0 := float(s0["dist"]) * 0.08
			var v1 := (float(s1["dist"]) if i + 1 < n else total_length) * 0.08

			for k in range(offs.size() - 1):
				var o_a: float = offs[k]
				var o_b: float = offs[k + 1]
				var a0 := _terrain_point(p0, r0, o_a)
				var b0 := _terrain_point(p0, r0, o_b)
				var a1 := _terrain_point(p1, r1, o_a)
				var b1 := _terrain_point(p1, r1, o_b)
				var ua := absf(o_a) * 0.08
				var ub := absf(o_b) * 0.08
				if is_right:
					_add_quad_uv(st, a0, b0, b1, a1, Vector2(ua, v0), Vector2(ub, v0), Vector2(ub, v1), Vector2(ua, v1))
				else:
					_add_quad_uv(st, b0, a0, a1, b1, Vector2(ub, v0), Vector2(ua, v0), Vector2(ua, v1), Vector2(ub, v1))

	st.generate_normals()
	st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.name = "CountrysideTerrain"
	mi.mesh = st.commit()
	mi.material_override = _ground_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

	# Large valley floor plane far underneath to prevent any sky peek between loop curves
	var floor_mi := MeshInstance3D.new()
	floor_mi.name = "ValleyFloorBase"
	var pm := PlaneMesh.new()
	pm.size = Vector2(1800, 1800)
	floor_mi.mesh = pm
	floor_mi.position = Vector3(-120, -2.5, -80)
	var fmat := _ground_mat.duplicate() as StandardMaterial3D
	fmat.uv1_scale = Vector3(48, 48, 1)
	floor_mi.material_override = fmat
	floor_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor_mi)

func _terrain_point(road_pt: Vector3, right_vec: Vector3, lat: float) -> Vector3:
	var wp := road_pt + right_vec * lat
	var y := road_pt.y + 0.05
	var abs_lat := absf(lat)

	# Right side of starting straight: carve realistic rocky river channel matching screenshot!
	var in_river_z := wp.z < 55.0 and wp.z > -195.0 and lat > 0.0
	if in_river_z:
		var z_fade := clampf(minf((55.0 - wp.z) / 28.0, (wp.z - (-195.0)) / 32.0), 0.0, 1.0)
		if lat >= 7.0 and lat <= 28.0:
			var t := (lat - 7.0) / 21.0
			var channel := sin(t * PI)
			y -= channel * 1.95 * z_fade
		elif lat > 28.0:
			# Lush forested mountain rising beyond river on right side (matches screenshot!)
			var mt := (lat - 28.0)
			var hill := pow(mt * 0.045, 1.48) * 14.0
			var ridge := (sin(wp.z * 0.025 + wp.x * 0.012) * 0.5 + 0.5) * minf(mt * 0.14, 10.0)
			y += (hill + ridge) * (0.45 + 0.55 * z_fade)
	else:
		# Flat village shelf up to ~26m from road, then gentle green Fuji hills
		if abs_lat > 24.0:
			var ht := abs_lat - 24.0
			var wave := (sin(wp.x * 0.019) * cos(wp.z * 0.021) * 0.5 + 0.5) * 9.0
			y += pow(ht * 0.032, 1.35) * 10.0 + wave * clampf(ht / 45.0, 0.0, 1.0)
		elif abs_lat > 7.0:
			y -= 0.08 + sin(wp.z * 0.05 + wp.x * 0.04) * 0.14

	wp.y = y
	return wp

func _build_river_channel() -> void:
	# Shimmering turquoise river running parallel to the RIGHT side of starting straight!
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z_start := 52.0
	var z_end := -190.0
	var segs := 44
	var x_left := 7.8
	var x_right := 27.6
	var wy := -0.78

	for i in range(segs):
		var t0 := float(i) / float(segs)
		var t1 := float(i + 1) / float(segs)
		var z0 := lerpf(z_start, z_end, t0)
		var z1 := lerpf(z_start, z_end, t1)
		_add_quad_uv(
			st,
			Vector3(x_left, wy, z0),
			Vector3(x_right, wy, z0),
			Vector3(x_right, wy, z1),
			Vector3(x_left, wy, z1),
			Vector2(0.0, t0 * 8.0),
			Vector2(1.0, t0 * 8.0),
			Vector2(1.0, t1 * 8.0),
			Vector2(0.0, t1 * 8.0)
		)
	st.generate_normals()
	var river := MeshInstance3D.new()
	river.name = "FujiRiver"
	river.mesh = st.commit()
	river.material_override = _water_mat
	river.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(river)

func _build_utility_poles_and_wires() -> void:
	var st_poles := SurfaceTool.new()
	st_poles.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_wires := SurfaceTool.new()
	st_wires.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Place Japanese concrete utility poles along the starting straight & village curve (matches screenshot!)
	var pole_positions_r: Array[Vector3] = []
	var pole_positions_l: Array[Vector3] = []

	for d in range(24, 340, 32):
		var s := get_sample_at_dist(float(d))
		var pr: Vector3 = s["pos"] + s["right"] * 7.4
		pole_positions_r.append(pr)
		_add_utility_pole(st_poles, pr, s["right"], 8.6)
		if d < 180:
			var pl: Vector3 = s["pos"] - s["right"] * 7.8
			pole_positions_l.append(pl)
			_add_utility_pole(st_poles, pl, -s["right"], 8.4)

	# Connect overhead sagging wires between consecutive poles
	_connect_wires(st_wires, pole_positions_r, 8.1)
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
	# Cross-arm near top
	var arm_c := base + Vector3.UP * (h - 0.5)
	_add_beam(st, arm_c - right_v * 1.15, arm_c + right_v * 1.15, 0.06, right_v)
	var arm_c2 := base + Vector3.UP * (h - 1.35)
	_add_beam(st, arm_c2 - right_v * 0.85, arm_c2 + right_v * 0.85, 0.05, right_v)

func _connect_wires(st: SurfaceTool, pts: Array[Vector3], h: float) -> void:
	for i in range(pts.size() - 1):
		var a := pts[i] + Vector3.UP * h
		var b := pts[i + 1] + Vector3.UP * h
		for off in [-0.45, 0.45]:
			var off_v := Vector3(off, 0.0, 0.0)
			var segs := 4
			for k in range(segs):
				var t0 := float(k) / float(segs)
				var t1 := float(k + 1) / float(segs)
				var sag0 := -sin(t0 * PI) * 0.65
				var sag1 := -sin(t1 * PI) * 0.65
				var p0 := a.lerp(b, t0) + off_v + Vector3(0, sag0, 0)
				var p1 := a.lerp(b, t1) + off_v + Vector3(0, sag1, 0)
				_add_beam(st, p0, p1, 0.022, Vector3.RIGHT)

func _build_user_downloaded_assets() -> void:
	# 1. Traditional Japanese House #1 (`dae_final_assignment_milestone_house.glb`)
	# Placed on LEFT side of starting road matching reference screenshot!
	var house_a_scene := load("res://assets/models/houses/dae_final_assignment_milestone_house.glb") as PackedScene
	if house_a_scene:
		_place_grounded(house_a_scene, "JapaneseHouse_LeftStart1", Vector3(-18.5, 0.0, -34.0), 92.0, 1.0)
		_place_grounded(house_a_scene, "JapaneseHouse_LeftStart2", Vector3(-20.0, 0.0, -108.0), 86.0, 1.0)
		_place_along_track(house_a_scene, "JapaneseHouse_Village1", 295.0, -18.0, 90.0, 1.0)
		_place_along_track(house_a_scene, "JapaneseHouse_Village2", 810.0, -19.0, 90.0, 1.0)

	# 2. Traditional Japanese House #2 (`japanese_house/scene.gltf` unzipped from user's zip!)
	var house_b_scene := load("res://assets/models/houses/japanese_house/scene.gltf") as PackedScene
	if house_b_scene:
		_place_grounded(house_b_scene, "JapaneseHouseB_LeftStart", Vector3(-17.8, 0.0, -72.0), 90.0, 1.15)
		_place_grounded(house_b_scene, "JapaneseHouseB_FarBank", Vector3(36.0, 1.6, -86.0), -90.0, 1.1)
		_place_along_track(house_b_scene, "JapaneseHouseB_Village", 250.0, -17.5, 90.0, 1.1)
		_place_along_track(house_b_scene, "JapaneseHouseB_LoopEnd", 860.0, 18.0, -90.0, 1.1)

	# 3. Japanese Gas Station (`cubicle_japanese_gas_station.glb`)
	var gas_scene := load("res://assets/models/gas_station/cubicle_japanese_gas_station.glb") as PackedScene
	if gas_scene:
		_place_along_track(gas_scene, "JapaneseGasStation", 385.0, -18.5, 90.0, 0.92)

	# 4. Iconic Japanese Torii Gate (`japanese_tori_gate.glb`) spanning scenic mountain crest!
	var torii_scene := load("res://assets/models/torii/japanese_tori_gate.glb") as PackedScene
	if torii_scene:
		var s := get_sample_at_dist(615.0)
		var gate := _place_grounded(torii_scene, "JapaneseToriiGate", s["pos"], 0.0, 1.08)
		if gate:
			# Align gate perpendicular across the road so car drives right underneath it!
			var yaw := atan2(-s["fwd"].x, -s["fwd"].z)
			gate.rotation.y = yaw

	# 5. Japanese Cherry Blossom (Sakura) Trees (`japanese_cherry_tree_low-poly.glb`)
	var sakura_scene := load("res://assets/models/trees/japanese_cherry_tree_low-poly.glb") as PackedScene
	if sakura_scene:
		var sakura_spots := [
			# Starting straight left & far right (matches Fuji Drift screenshot!)
			{"p": Vector3(-11.8, 0.0, -18.0), "s": 1.05, "r": 12.0},
			{"p": Vector3(-13.2, 0.0, -52.0), "s": 1.22, "r": 74.0},
			{"p": Vector3(-12.5, 0.0, -88.0), "s": 1.15, "r": 140.0},
			{"p": Vector3(-13.8, 0.0, -134.0), "s": 1.28, "r": 210.0},
			{"p": Vector3(31.5, 0.8, -56.0), "s": 1.18, "r": 35.0},
			{"p": Vector3(33.0, 1.2, -124.0), "s": 1.25, "r": 110.0},
			{"p": Vector3(30.0, 0.5, -162.0), "s": 1.10, "r": 195.0},
		]
		for i in range(sakura_spots.size()):
			var sp: Dictionary = sakura_spots[i]
			var t := _place_grounded(sakura_scene, "SakuraHero_" + str(i), sp["p"], sp["r"], sp["s"])
			if t:
				_fix_foliage_alpha(t)
		# Distribute more sakura blossoms around the scenic mountain drift loop
		for d in [205.0, 268.0, 325.0, 440.0, 495.0, 560.0, 665.0, 725.0, 790.0, 885.0, 945.0]:
			var side := -1.0 if int(d) % 2 == 0 else 1.0
			var st := _place_along_track(sakura_scene, "SakuraLoop_" + str(int(d)), d, side * 12.5, fmod(d * 3.7, 360.0), randf_range(0.95, 1.25))
			if st:
				_fix_foliage_alpha(st)

	# 6. Lily of the Valley Street Lights (`lily_of_the_valley_street_lights.glb`)
	var lamp_scene := load("res://assets/models/lights/lily_of_the_valley_street_lights.glb") as PackedScene
	if lamp_scene:
		for d in [16.0, 58.0, 102.0, 152.0, 215.0, 280.0, 342.0, 430.0, 515.0, 595.0, 690.0, 765.0, 845.0, 925.0]:
			var side := -1.0 if int(d) % 4 == 0 else 1.0
			var lamp := _place_along_track(lamp_scene, "StreetLight_" + str(int(d)), d, side * 6.95, 90.0 if side < 0 else -90.0, 1.0)
			if lamp:
				_disable_shadows_recursive(lamp)

	# 7. User's Grass Chunks (`simple_grass_chunks.glb`) along starting roadside verges
	# Fix extracted grass alpha textures so they render lush green (not white!)
	var grass_glb := load("res://assets/models/grass/simple_grass_chunks.glb") as PackedScene
	if grass_glb:
		for gx in [
			Vector3(-7.4, 0.0, -8.0),
			Vector3(-7.6, 0.0, -24.0),
			Vector3(-7.5, 0.0, -44.0),
			Vector3(7.4, -0.1, -14.0),
			Vector3(7.6, -0.1, -38.0),
			Vector3(7.5, -0.1, -66.0),
		]:
			var gnode := _place_grounded(grass_glb, "UserGrassChunk", gx, randf() * 360.0, 0.92)
			if gnode:
				_apply_grass_chunk_fix(gnode)
				# Reparent into grass_container so LOW quality hides it automatically for Android FPS!
				var parent := gnode.get_parent()
				if parent:
					parent.remove_child(gnode)
				grass_container.add_child(gnode)

	# 8. Large Stylized Japanese Terrain Mesh (`large_stylized_japanese_terrain_mesh.glb`)
	# Positioned as lush distant outer valley backdrop below road level so it never blocks driving!
	var terrain_scene := load("res://assets/models/terrain/large_stylized_japanese_terrain_mesh.glb") as PackedScene
	if terrain_scene:
		var t_node := terrain_scene.instantiate() as Node3D
		t_node.name = "JapaneseBackdropTerrain"
		t_node.scale = Vector3(1.15, 0.9, 1.15)
		t_node.position = Vector3(-130.0, -14.5, -240.0)
		_disable_shadows_recursive(t_node)
		add_child(t_node)

	# 9. Iconic Mount Fuji (`mount_fuji_volcano_wide_area_model_-_japan.glb`) towering on the horizon!
	var fuji_scene := load("res://assets/models/terrain/mount_fuji_volcano_wide_area_model_-_japan.glb") as PackedScene
	if fuji_scene:
		var fuji := fuji_scene.instantiate() as Node3D
		fuji.name = "MountFujiBackdrop"
		fuji.scale = Vector3(0.024, 0.036, 0.024)
		fuji.position = Vector3(-115.0, -24.0, -760.0)
		fuji.rotation_degrees = Vector3(0.0, 24.0, 0.0)
		_disable_shadows_recursive(fuji)
		add_child(fuji)

func _build_multimesh_foliage_and_rocks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026

	# A. Wet dark river boulders along the starting right-side river channel (MultiMesh = 1 draw call!)
	var rock_mesh := SphereMesh.new()
	rock_mesh.radial_segments = 8
	rock_mesh.rings = 6
	rock_mesh.radius = 0.65
	rock_mesh.height = 0.85
	var rock_mm := MultiMesh.new()
	rock_mm.transform_format = MultiMesh.TRANSFORM_3D
	rock_mm.mesh = rock_mesh
	var rock_count := 88
	rock_mm.instance_count = rock_count
	for i in range(rock_count):
		var rx := rng.randf_range(8.2, 26.8)
		var rz := rng.randf_range(-178.0, 42.0)
		var sx := rng.randf_range(0.65, 2.35)
		var sy := rng.randf_range(0.32, 0.92)
		var sz := rng.randf_range(0.65, 2.15)
		var ry := -0.78 + sy * 0.14 - rng.randf_range(0.0, 0.18)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sx, sy, sz))
		rock_mm.set_instance_transform(i, Transform3D(b, Vector3(rx, ry, rz)))
	var rock_mmi := MultiMeshInstance3D.new()
	rock_mmi.name = "RiverBoulders"
	rock_mmi.multimesh = rock_mm
	rock_mmi.material_override = _rock_mat
	rock_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rock_mmi)

	# B. Vibrant red azalea flower bushes along riverbank right beside guardrail (matches screenshot!)
	var flw_mesh := SphereMesh.new()
	flw_mesh.radial_segments = 7
	flw_mesh.rings = 5
	flw_mesh.radius = 0.55
	flw_mesh.height = 0.72
	var flw_mm := MultiMesh.new()
	flw_mm.transform_format = MultiMesh.TRANSFORM_3D
	flw_mm.mesh = flw_mesh
	var flw_count := 54
	flw_mm.instance_count = flw_count
	for i in range(flw_count):
		var fx: float
		var fz: float
		var fy := 0.15
		if i < 28:
			# Iconic red flower hedge along starting right riverbank!
			fx = rng.randf_range(7.2, 9.6)
			fz = rng.randf_range(-115.0, -24.0)
			fy = -0.15 + rng.randf_range(0.0, 0.35)
		else:
			var s := get_sample_at_dist(rng.randf_range(160.0, total_length - 40.0))
			var side := 1.0 if rng.randf() > 0.5 else -1.0
			var p: Vector3 = s["pos"] + s["right"] * (side * rng.randf_range(7.2, 9.2))
			fx = p.x; fy = p.y + 0.1; fz = p.z
		var sc := rng.randf_range(0.55, 1.35)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc * 1.25, sc * 0.8, sc))
		flw_mm.set_instance_transform(i, Transform3D(b, Vector3(fx, fy, fz)))
	var flw_mmi := MultiMeshInstance3D.new()
	flw_mmi.name = "RedAzaleaFlowers"
	flw_mmi.multimesh = flw_mm
	flw_mmi.material_override = _flower_mat
	flw_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flw_mmi)

	# C. Green forest trees covering rising mountain slopes (2 MultiMeshes: trunks + layered canopies = 2 draw calls!)
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.22
	trunk_mesh.bottom_radius = 0.36
	trunk_mesh.height = 4.6
	trunk_mesh.radial_segments = 6

	var canopy_mesh := SphereMesh.new()
	canopy_mesh.radius = 2.85
	canopy_mesh.height = 4.4
	canopy_mesh.radial_segments = 8
	canopy_mesh.rings = 6

	var tree_transforms_t: Array[Transform3D] = []
	var tree_transforms_c: Array[Transform3D] = []

	for i in range(180):
		var d := rng.randf_range(0.0, total_length)
		var s := get_sample_at_dist(d)
		var side := 1.0 if rng.randf() > 0.42 else -1.0
		var lat := rng.randf_range(30.0, 96.0) if (d < 190.0 and side > 0.0) else rng.randf_range(16.0, 88.0)
		var wp := _terrain_point(s["pos"], s["right"], lat * side)
		# Keep houses and gas station clear
		if d < 140.0 and side < 0.0 and lat < 26.0:
			continue
		if d > 350.0 and d < 420.0 and side < 0.0 and lat < 30.0:
			continue
		var sc := rng.randf_range(0.85, 2.05)
		var rot := Basis(Vector3.UP, rng.randf() * TAU)
		tree_transforms_t.append(Transform3D(rot.scaled(Vector3(sc, sc, sc)), wp + Vector3.UP * (2.2 * sc)))
		tree_transforms_c.append(Transform3D(rot.scaled(Vector3(sc * rng.randf_range(0.9, 1.3), sc * rng.randf_range(0.8, 1.2), sc)), wp + Vector3.UP * (5.1 * sc)))

	var tr_mm := MultiMesh.new()
	tr_mm.transform_format = MultiMesh.TRANSFORM_3D
	tr_mm.mesh = trunk_mesh
	tr_mm.instance_count = tree_transforms_t.size()
	for i in range(tree_transforms_t.size()):
		tr_mm.set_instance_transform(i, tree_transforms_t[i])
	var tr_mmi := MultiMeshInstance3D.new()
	tr_mmi.name = "ForestTrunks"
	tr_mmi.multimesh = tr_mm
	tr_mmi.material_override = _trunk_mat
	tr_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_trees_container.add_child(tr_mmi)

	var cn_mm := MultiMesh.new()
	cn_mm.transform_format = MultiMesh.TRANSFORM_3D
	cn_mm.mesh = canopy_mesh
	cn_mm.instance_count = tree_transforms_c.size()
	for i in range(tree_transforms_c.size()):
		cn_mm.set_instance_transform(i, tree_transforms_c[i])
	var cn_mmi := MultiMeshInstance3D.new()
	cn_mmi.name = "ForestCanopies"
	cn_mmi.multimesh = cn_mm
	cn_mmi.material_override = _green_leaf_mat
	cn_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_trees_container.add_child(cn_mmi)

	# D. Roadside alpha-scissor grass tufts powered by extracted simple_grass_chunks.glb textures! (1 draw call!)
	var tuft_mesh := _make_crossed_grass_mesh()
	var grass_mat := StandardMaterial3D.new()
	grass_mat.albedo_texture = _grass_tex1
	grass_mat.albedo_color = Color(0.82, 0.94, 0.72)
	grass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	grass_mat.alpha_scissor_threshold = 0.42
	grass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	grass_mat.roughness = 0.9

	var g_mm := MultiMesh.new()
	g_mm.transform_format = MultiMesh.TRANSFORM_3D
	g_mm.mesh = tuft_mesh
	var g_count := 320
	g_mm.instance_count = g_count
	for i in range(g_count):
		var d := rng.randf_range(0.0, total_length)
		var s := get_sample_at_dist(d)
		var side := -1.0 if i % 2 == 0 else 1.0
		var lat := rng.randf_range(6.8, 12.2)
		var wp := _terrain_point(s["pos"], s["right"], lat * side)
		var sc := rng.randf_range(0.65, 1.45)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc, sc))
		g_mm.set_instance_transform(i, Transform3D(b, wp + Vector3.UP * 0.35 * sc))
	var g_mmi := MultiMeshInstance3D.new()
	g_mmi.name = "GrassTuftsMultiMesh"
	g_mmi.multimesh = g_mm
	g_mmi.material_override = grass_mat
	g_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	grass_container.add_child(g_mmi)

func _build_falling_sakura_petals() -> void:
	petals_particles = CPUParticles3D.new()
	petals_particles.name = "SakuraPetals"
	petals_particles.position = Vector3(0.0, 7.0, -35.0)
	petals_particles.amount = 42
	petals_particles.lifetime = 5.5
	petals_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	petals_particles.emission_box_extents = Vector3(26.0, 3.0, 48.0)
	petals_particles.direction = Vector3(0.6, -1.0, 0.25)
	petals_particles.spread = 35.0
	petals_particles.gravity = Vector3(0.2, -0.8, 0.1)
	petals_particles.initial_velocity_min = 0.8
	petals_particles.initial_velocity_max = 2.0
	petals_particles.scale_amount_min = 0.16
	petals_particles.scale_amount_max = 0.30
	petals_particles.angular_velocity_min = -90.0
	petals_particles.angular_velocity_max = 90.0
	petals_particles.color = Color(1.0, 0.86, 0.90, 0.92)
	var q := QuadMesh.new()
	q.size = Vector2(0.55, 0.55)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/textures/sakura_petal.png") as Texture2D
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	q.material = mat
	petals_particles.mesh = q
	add_child(petals_particles)

func _place_along_track(scene: PackedScene, node_name: String, dist_m: float, lat: float, yaw_add_deg: float, sc: float) -> Node3D:
	var s := get_sample_at_dist(dist_m)
	var wp: Vector3 = _terrain_point(s["pos"], s["right"], lat)
	var fwd: Vector3 = s["fwd"]
	var yaw := rad_to_deg(atan2(-fwd.x, -fwd.z)) + yaw_add_deg
	return _place_grounded(scene, node_name, wp, yaw, sc)

func _place_grounded(scene: PackedScene, node_name: String, pos: Vector3, yaw_deg: float, sc: float) -> Node3D:
	var wrapper := Node3D.new()
	wrapper.name = node_name
	add_child(wrapper)

	var inst := scene.instantiate() as Node3D
	inst.scale = Vector3(sc, sc, sc)
	wrapper.add_child(inst)

	# Compute exact visual AABB so models with offset origins (like Torii gate or houses) sit firmly on ground!
	var aabb := _compute_combined_aabb(inst)
	if aabb.size.length_squared() > 0.001:
		inst.position.y -= aabb.position.y * sc

	wrapper.position = pos
	wrapper.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	return wrapper

func _compute_combined_aabb(root: Node3D) -> AABB:
	var combined := AABB()
	var found := false
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var nd: Node = item[0]
		var xf: Transform3D = item[1]
		if nd is Node3D:
			var n3 := nd as Node3D
			var cur_xf := xf * n3.transform if n3 != root else Transform3D.IDENTITY
			if n3 is MeshInstance3D:
				var mi := n3 as MeshInstance3D
				if mi.mesh:
					var b := cur_xf * mi.mesh.get_aabb()
					if not found:
						combined = b
						found = true
					else:
						combined = combined.merge(b)
			for c in n3.get_children():
				stack.append([c, cur_xf])
	return combined

func _fix_foliage_alpha(root: Node) -> void:
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		if mi.mesh:
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(s)
				if mat is BaseMaterial3D:
					var bm := mat as BaseMaterial3D
					if bm.resource_name.to_lower().contains("blossom"):
						var nm := bm.duplicate() as BaseMaterial3D
						nm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
						nm.alpha_scissor_threshold = 0.38
						nm.cull_mode = BaseMaterial3D.CULL_DISABLED
						mi.set_surface_override_material(s, nm)
	for c in root.get_children():
		_fix_foliage_alpha(c)

func _apply_grass_chunk_fix(root: Node) -> void:
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh:
			for s in range(mi.mesh.get_surface_count()):
				var nm := StandardMaterial3D.new()
				var nl := mi.name.to_lower()
				if nl.contains("r12"):
					nm.albedo_texture = _grass_tex2
				else:
					nm.albedo_texture = _grass_tex1
				nm.albedo_color = Color(0.84, 0.94, 0.72)
				nm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				nm.alpha_scissor_threshold = 0.42
				nm.cull_mode = BaseMaterial3D.CULL_DISABLED
				nm.roughness = 0.9
				mi.set_surface_override_material(s, nm)
	for c in root.get_children():
		_apply_grass_chunk_fix(c)

func _disable_shadows_recursive(root: Node) -> void:
	if root is MeshInstance3D:
		(root as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in root.get_children():
		_disable_shadows_recursive(c)

func _make_crossed_grass_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ang_deg in [0.0, 60.0, 120.0]:
		var a := deg_to_rad(ang_deg)
		var dx := cos(a) * 0.48
		var dz := sin(a) * 0.48
		_add_quad_uv(
			st,
			Vector3(-dx, -0.36, -dz),
			Vector3(dx, -0.36, dz),
			Vector3(dx, 0.56, dz),
			Vector3(-dx, 0.56, -dz),
			Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)
		)
	st.generate_normals()
	return st.commit()

func _add_quad_uv(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2) -> void:
	st.set_uv(ua); st.add_vertex(a)
	st.set_uv(ub); st.add_vertex(b)
	st.set_uv(uc); st.add_vertex(c)
	st.set_uv(ua); st.add_vertex(a)
	st.set_uv(uc); st.add_vertex(c)
	st.set_uv(ud); st.add_vertex(d)

func _add_beam(st: SurfaceTool, a: Vector3, b: Vector3, r: float, side_ref: Vector3) -> void:
	var dir := (b - a).normalized()
	var up := Vector3.UP
	var s := dir.cross(up).normalized()
	if s.length_squared() < 0.01:
		s = side_ref.normalized()
	var u := s.cross(dir).normalized()
	var offs := [s * r, u * r, -s * r, -u * r]
	for k in range(4):
		var o0: Vector3 = offs[k]
		var o1: Vector3 = offs[(k + 1) % 4]
		_add_quad_uv(st, a + o0, a + o1, b + o1, b + o0, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))

func _add_post(st: SurfaceTool, a: Vector3, b: Vector3, r: float) -> void:
	var offs := [Vector3(r, 0, r), Vector3(-r, 0, r), Vector3(-r, 0, -r), Vector3(r, 0, -r)]
	for k in range(4):
		var o0: Vector3 = offs[k]
		var o1: Vector3 = offs[(k + 1) % 4]
		_add_quad_uv(st, a + o0, a + o1, b + o1, b + o0, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))
