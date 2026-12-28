extends RefCounted
# Accumulates double-sided triangles/quads into a single ArrayMesh (used for road markings,
# overpass deck, barriers...). Use a material with cull_mode = CULL_DISABLED.

var _st: SurfaceTool
var _verts: int = 0


func _init() -> void:
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)


func add_tri(a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	_st.set_normal(n)
	_st.set_uv(Vector2(a.x, a.z) * 0.25)
	_st.add_vertex(a)
	_st.set_normal(n)
	_st.set_uv(Vector2(b.x, b.z) * 0.25)
	_st.add_vertex(b)
	_st.set_normal(n)
	_st.set_uv(Vector2(c.x, c.z) * 0.25)
	_st.add_vertex(c)
	_verts += 3


func add_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	add_tri(a, b, c, n)
	add_tri(a, c, d, n)


func vertex_count() -> int:
	return _verts


func commit(material: Material, shadows: bool = false) -> MeshInstance3D:
	if _verts == 0:
		return null
	var mesh := _st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func commit_mesh() -> ArrayMesh:
	return _st.commit()
