extends SubViewport
class_name BattleTerrainRenderer3D
## Read-only battle presentation. Owns an isolated 3D world and its resources;
## map rules, collision, random streams and action resolution stay in the controller.

const KIT := "res://assets/art/environment_3d/hex_kit_v1/"
const PITCH := PI / 3.0
const GROUND_Y_SCALE := 0.8660254037844386 # sin(PITCH)
const OBJECT_MODELS := {
	# 正式战场美术前复用现有物件轮廓，物件名称与完整效果仍由战场详情读取。
	BattleObjectDefinition.Kind.SACRED_PILLAR: "bastion_broken_pillar",
	BattleObjectDefinition.Kind.SLEEPING_REMAINS: "bastion_ruined_wall",
	BattleObjectDefinition.Kind.DORMANT_RELIC: "bastion_rubble",
	BattleObjectDefinition.Kind.BATTLE_STANDARD: "wind_totem",
	BattleObjectDefinition.Kind.EXPLOSIVE_BARREL: "explosive_barrel",
	BattleObjectDefinition.Kind.WATER_CISTERN: "reef_water_cistern",
	BattleObjectDefinition.Kind.WIND_TOTEM: "wind_totem",
	BattleObjectDefinition.Kind.UNSTABLE_PILLAR: "bastion_broken_pillar",
	BattleObjectDefinition.Kind.RUBBLE: "bastion_rubble",
	BattleObjectDefinition.Kind.ELEMENTAL_TRAP: "elemental_trap",
	BattleObjectDefinition.Kind.TRIPWIRE_TRAP: "elemental_trap",
	BattleObjectDefinition.Kind.SHOCK_TRAP: "elemental_trap",
	BattleObjectDefinition.Kind.KRAKEN_ARM: "kraken_arm",
}

var camera: Camera3D
var static_root: Node3D
var object_root: Node3D
var object_visuals: Dictionary = {}
var static_revision := 0
var _map: BattleMapData
var _static_signature: Array = []
var _meshes: Dictionary = {}
var _stone: ShaderMaterial
var _paving: ShaderMaterial
var _water: ShaderMaterial
var _display_extent := Vector2(1280, 720)
var _view_signature: Array = []

static func ground_transform(offset: Vector2, zoom: float) -> Transform2D:
	return Transform2D(Vector2(zoom, 0), Vector2(0, zoom * GROUND_Y_SCALE), offset)

static func projected_map_bounds(map: BattleMapData) -> Rect2:
	# Include the highest cover and the exposed underside when fitting the HUD.
	var headroom := map.hex_size * 1.8 * cos(PITCH)
	return Rect2(Vector2(0, -headroom), Vector2(map.map_size.x,
		map.map_size.y * GROUND_Y_SCALE + headroom + map.hex_size * 0.3))

func _ready() -> void:
	own_world_3d = true
	transparent_bg = true
	gui_disable_input = true
	msaa_3d = Viewport.MSAA_2X
	render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_stone = ShaderMaterial.new()
	_stone.shader = load(KIT + "materials/painted_stone.gdshader") as Shader
	_paving = _stone.duplicate() as ShaderMaterial
	_paving.set_shader_parameter("paving", true)
	_water = ShaderMaterial.new()
	_water.shader = load(KIT + "materials/shallow_water.gdshader") as Shader
	static_root = Node3D.new()
	add_child(static_root)
	object_root = Node3D.new()
	add_child(object_root)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("20292b")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("b1c1c8")
	environment.ambient_light_energy = 0.38
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	# No SSAO or screen-reading water is required for the small tactical board.
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -30, 0)
	sun.light_color = Color("f1ebdc")
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-25, 145, 0)
	fill.light_color = Color("a8c4d0")
	fill.light_energy = 0.22
	add_child(fill)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.near = 0.1
	camera.far = 160.0
	add_child(camera)
	camera.make_current()

func sync_state(map: BattleMapData, surface: BattleSurfaceState, objects: Array) -> void:
	if map == null or camera == null:
		return
	var signature: Array = [map.get_instance_id(), map.theme_id, map.grid_columns,
		map.grid_rows, map.hex_size, map.grid_origin, map.map_size]
	for cell in map.get_layout_cells():
		signature.append([cell, map.get_cell_kind(cell), surface.get_terrain(cell) if surface != null else 0])
	_map = map
	if signature != _static_signature:
		_static_signature = signature
		_rebuild_terrain(surface)
		_view_signature.clear()
	_sync_objects(objects)

func set_view(extent: Vector2, offset: Vector2, zoom: float) -> void:
	if _map == null or camera == null or extent.x < 2 or extent.y < 2:
		return
	var signature: Array = [extent, offset, zoom, _map.hex_size]
	if signature == _view_signature:
		return
	_view_signature = signature
	_display_extent = extent
	size = Vector2i(extent.round())
	var center := ground_transform(offset, zoom).affine_inverse() * (extent * 0.5)
	var focus := Vector3(center.x, 0, center.y) / _map.hex_size
	camera.size = extent.y / (maxf(zoom, 0.01) * _map.hex_size)
	camera.position = focus + Vector3(0, sin(PITCH), cos(PITCH)) * 70.0
	camera.look_at(focus, Vector3.UP)

func project_world(point: Vector3) -> Vector2:
	return camera.unproject_position(point) * _display_extent / Vector2(size)

func map_to_world(point: Vector2) -> Vector3:
	return Vector3(point.x, 0, point.y) / _map.hex_size

func object_screen_bounds(object: BattleObjectState) -> Rect2:
	var visual := object_visuals.get(object.get_instance_id()) as MeshInstance3D
	if visual == null:
		return Rect2()
	var bounds := visual.mesh.get_aabb()
	var result := Rect2()
	for index in range(8):
		var point := project_world(visual.transform * bounds.get_endpoint(index))
		result = Rect2(point, Vector2.ZERO) if index == 0 else result.expand(point)
	return result

func _mesh(model: String) -> Mesh:
	if not _meshes.has(model):
		var packed := load(KIT + "models/" + model + ".glb") as PackedScene
		if packed == null:
			push_error("Missing battle terrain model: " + model)
			return null
		var instance := packed.instantiate()
		var mesh_node := instance as MeshInstance3D
		if mesh_node == null:
			mesh_node = instance.find_child("*", true, false) as MeshInstance3D
		assert(mesh_node != null, "Terrain GLB must contain one MeshInstance3D: " + model)
		_meshes[model] = mesh_node.mesh
		instance.free()
	return _meshes[model] as Mesh

func _rebuild_terrain(surface: BattleSurfaceState) -> void:
	for child in static_root.get_children():
		static_root.remove_child(child)
		child.queue_free()
	static_revision += 1
	var batches := {}
	var reef := _map.theme_id in [&"reef", &"abyss_ship"]
	for cell in _map.get_layout_cells():
		if _is_void(cell, surface):
			continue
		var terrain := surface.get_terrain(cell) if surface != null else 0
		var shallow := terrain == BattleSurfaceState.Terrain.SHALLOW_WATER
		var floor_name := "hex_bastion_ground" if not reef else "hex_reef_ground"
		if shallow:
			floor_name = "hex_shallow_water"
		elif terrain == BattleSurfaceState.Terrain.MAGMA_FISSURE:
			floor_name = "hex_magma_fissure"
		var at := map_to_world(_map.cell_to_map(cell))
		var variant := posmod(cell.x * 7 + cell.y * 11, 6)
		# Keep laid paving in one direction; rotate natural scatter only.
		_add(batches, floor_name, at, variant * PI / 3.0 if reef else 0.0)
		var neighbors := BattleHexGrid.neighbors(cell)
		for direction in range(6):
			var next := neighbors[direction]
			if _is_void(next, surface):
				_add(batches, "ground_exposed_edge", at + Vector3(0, -0.06 if shallow else 0.0, 0), direction * PI / 3.0)
			elif not shallow and surface != null and surface.get_terrain(next) == BattleSurfaceState.Terrain.SHALLOW_WATER:
				_add(batches, "reef_shore_edge", at, direction * PI / 3.0)
		if _map.get_cell_kind(cell) != BattleMapData.CellKind.SOLID:
			continue
		var solid_directions: Array[int] = []
		for direction in range(6):
			if _map.get_cell_kind(neighbors[direction]) == BattleMapData.CellKind.SOLID:
				solid_directions.append(direction)
		var turn := variant * PI / 3.0
		if not reef and not solid_directions.is_empty():
			turn = solid_directions[0] * PI / 3.0
		_add(batches, "reef_rock_cluster" if reef else "bastion_ruined_wall", at, turn)
		# One connector per shared edge; no six-sided facade or duplicate inner face.
		for direction in solid_directions:
			var next := neighbors[direction]
			if cell.y < next.y or (cell.y == next.y and cell.x < next.x):
				_add(batches, "reef_rock_link" if reef else "bastion_ruin_link", at, direction * PI / 3.0)
	for model: String in batches:
		var transforms: Array = batches[model]
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = _mesh(model)
		multimesh.instance_count = transforms.size()
		for index in range(transforms.size()):
			multimesh.set_instance_transform(index, transforms[index])
		var instance := MultiMeshInstance3D.new()
		instance.name = model
		instance.multimesh = multimesh
		match model:
			"hex_shallow_water":
				instance.material_override = _water
			"hex_bastion_ground":
				instance.material_override = _paving
			_:
				instance.material_override = _stone
		static_root.add_child(instance)

func _is_void(cell: Vector2i, surface: BattleSurfaceState) -> bool:
	return _map.get_cell_kind(cell) in [BattleMapData.CellKind.OUTSIDE, BattleMapData.CellKind.GAP] \
		or (surface != null and surface.get_terrain(cell) == BattleSurfaceState.Terrain.ABYSS)

func _add(batches: Dictionary, model: String, at: Vector3, turn: float) -> void:
	if not batches.has(model):
		batches[model] = []
	(batches[model] as Array).append(Transform3D(Basis(Vector3.UP, turn), at))

func _sync_objects(objects: Array) -> void:
	var alive := {}
	for object: BattleObjectState in objects:
		if object == null or not object.is_active():
			continue
		var key := object.get_instance_id()
		alive[key] = true
		var model: String = OBJECT_MODELS.get(object.definition.kind, "")
		if model.is_empty():
			push_error("No 3D presentation for battle object kind %d" % object.definition.kind)
			continue
		var visual := object_visuals.get(key) as MeshInstance3D
		if visual == null:
			visual = MeshInstance3D.new()
			visual.material_override = _stone
			object_root.add_child(visual)
			object_visuals[key] = visual
		visual.mesh = _mesh(model)
		visual.position = map_to_world(_map.cell_to_map(object.cell))
		visual.rotation.y = posmod(object.cell.x * 5 + object.cell.y * 3, 6) * PI / 3.0
	for key in object_visuals.keys():
		if not alive.has(key):
			var visual := object_visuals[key] as MeshInstance3D
			object_root.remove_child(visual)
			visual.queue_free()
			object_visuals.erase(key)
