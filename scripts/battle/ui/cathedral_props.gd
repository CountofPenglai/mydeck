extends RefCounted

## 与既有地形共用顶点色石材着色器。残板只加入静态绘制批次，不占格。
static func build(model: String) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	if model == "little_chalice":
		_cup(tool)
	else:
		_pew(tool, model == "broken_pew")
	return tool.commit()


static func _pew(tool: SurfaceTool, broken: bool) -> void:
	var wood := Color("97512d")
	var brass := Color("e0a452")
	if broken:
		_plank(tool, Vector3(-0.19, 0.07, 0.07), Vector3(0.69, 0.09, 0.26), wood.darkened(0.4))
		_plank(tool, Vector3(0.22, 0.06, -0.18), Vector3(0.62, 0.08, 0.16), wood.darkened(0.3))
		return
	_plank(tool, Vector3(0, 0.34, 0), Vector3(1.28, 0.12, 0.5), wood)
	_plank(tool, Vector3(0, 0.57, 0.21), Vector3(1.31, 0.33, 0.10), wood.darkened(0.25))
	_plank(tool, Vector3(0, 0.76, 0.21), Vector3(1.33, 0.06, 0.12), brass)
	for side in [-0.59, 0.59]:
		_plank(tool, Vector3(side, 0.32, 0), Vector3(0.12, 0.64, 0.54), wood.darkened(0.42))
		_plank(tool, Vector3(side, 0.66, 0), Vector3(0.15, 0.07, 0.58), brass)


static func _plank(tool: SurfaceTool, center: Vector3, size: Vector3, shade: Color) -> void:
	var box := BoxMesh.new()
	box.size = size
	_append(tool, box, center, shade)


static func _cup(tool: SurfaceTool) -> void:
	var gold := Color("e8aa45")
	for part in [
		[0.21, 0.29, 0.13, 0.07, gold],
		[0.09, 0.13, 0.31, 0.28, gold.darkened(0.26)],
		[0.42, 0.12, 0.42, 0.63, gold],
		[0.44, 0.44, 0.07, 0.87, Color("ffe59f")],
		[0.36, 0.36, 0.02, 0.91, Color("a62536")],
	]:
		var cylinder := CylinderMesh.new()
		cylinder.radial_segments = 12
		cylinder.top_radius = part[0]
		cylinder.bottom_radius = part[1]
		cylinder.height = part[2]
		_append(tool, cylinder, Vector3.UP * part[3], part[4])


static func _append(tool: SurfaceTool, mesh: PrimitiveMesh, center: Vector3, tint: Color) -> void:
	var arrays := mesh.get_mesh_arrays()
	for index in arrays[Mesh.ARRAY_INDEX]:
		tool.set_color(tint.srgb_to_linear())
		tool.set_normal(arrays[Mesh.ARRAY_NORMAL][index])
		tool.add_vertex(center + arrays[Mesh.ARRAY_VERTEX][index])
