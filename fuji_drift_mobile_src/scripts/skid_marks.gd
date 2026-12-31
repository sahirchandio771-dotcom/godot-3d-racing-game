extends Node3D
class_name SkidMarks

# Pooled dark rubber skid ribbon segments rendered as a single dynamic ArrayMesh (1 draw call on Android!)
@export var max_segments: int = 420
@export var strip_width: float = 0.36

var _mesh_instance: MeshInstance3D
var _mesh: ArrayMesh
var _mat: StandardMaterial3D

# Ring buffer of quads (each quad = 4 verts, 2 tris = 6 indices)
var _verts: PackedVector3Array = PackedVector3Array()
var _colors: PackedColorArray = PackedColorArray()
var _indices: PackedInt32Array = PackedInt32Array()
var _write_idx: int = 0
var _count: int = 0
var _dirty: bool = false

var _last_left: Vector3 = Vector3.ZERO
var _last_right: Vector3 = Vector3.ZERO
var _has_prev: bool = false

func _ready() -> void:
	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.name = "SkidMesh"
	_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh = ArrayMesh.new()
	_mesh_instance.mesh = _mesh

	_mat = StandardMaterial3D.new()
	_mat.vertex_color_use_as_albedo = true
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.roughness = 0.92
	_mat.metallic = 0.0
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_mesh_instance.material_override = _mat
	add_child(_mesh_instance)

	_verts.resize(max_segments * 4)
	_colors.resize(max_segments * 4)
	_indices.resize(max_segments * 6)
	for i in range(max_segments):
		var v := i * 4
		var ix := i * 6
		_indices[ix + 0] = v + 0
		_indices[ix + 1] = v + 1
		_indices[ix + 2] = v + 2
		_indices[ix + 3] = v + 0
		_indices[ix + 4] = v + 2
		_indices[ix + 5] = v + 3
		_colors[v + 0] = Color(0.06, 0.06, 0.06, 0.0)
		_colors[v + 1] = Color(0.06, 0.06, 0.06, 0.0)
		_colors[v + 2] = Color(0.06, 0.06, 0.06, 0.0)
		_colors[v + 3] = Color(0.06, 0.06, 0.06, 0.0)

func reset_trails() -> void:
	_has_prev = false
	_count = 0
	_write_idx = 0
	_mesh.clear_surfaces()
	_dirty = false

func add_pair(left_pos: Vector3, right_pos: Vector3, right_vec: Vector3, intensity: float) -> void:
	if intensity < 0.12:
		_has_prev = false
		return

	var up_offset := Vector3(0.0, 0.032, 0.0)
	var lp := left_pos + up_offset
	var rp := right_pos + up_offset

	if not _has_prev:
		_last_left = lp
		_last_right = rp
		_has_prev = true
		return

	var dl := lp.distance_to(_last_left)
	if dl < 0.22:
		return
	if dl > 4.0:
		_last_left = lp
		_last_right = rp
		return

	var alpha := clampf(intensity * 0.70, 0.12, 0.72)
	var col := Color(0.03, 0.03, 0.035, alpha)
	var side := right_vec.normalized() * (strip_width * 0.5)

	_push_quad(_last_left - side, _last_left + side, lp + side, lp - side, col)
	_push_quad(_last_right - side, _last_right + side, rp + side, rp - side, col)

	_last_left = lp
	_last_right = rp
	_dirty = true

func _push_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	var base := _write_idx * 4
	_verts[base + 0] = a
	_verts[base + 1] = b
	_verts[base + 2] = c
	_verts[base + 3] = d
	_colors[base + 0] = col
	_colors[base + 1] = col
	_colors[base + 2] = col
	_colors[base + 3] = col
	_write_idx = (_write_idx + 1) % max_segments
	_count = mini(_count + 1, max_segments)

func _process(_delta: float) -> void:
	if not _dirty or _count == 0:
		return
	_dirty = false
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _indices
	_mesh.clear_surfaces()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
