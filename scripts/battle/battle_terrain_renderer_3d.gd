extends SubViewport
class_name BattleTerrainRenderer3D
## Read-only battle presentation. Owns an isolated 3D world and its resources;
## map rules, collision, random streams and action resolution stay in the controller.

const CathedralProps := preload("res://scripts/battle/ui/cathedral_props.gd")
const KIT := "res://assets/art/environment_3d/hex_kit_v1/"
const PITCH := BattleRelief.PITCH
const GROUND_Y_SCALE := sin(PITCH)
const BRUSH := preload("res://assets/art/environment_3d/brush.webp")
const SURFACES := {
	"hex_reef_ground": 1, "hex_bastion_ground": 2, "hex_magma_fissure": 4, "hex_ship_deck": 5,
	"reef_rock_cluster": 3, "reef_rock_link": 3, "bastion_ruined_wall": 3, "bastion_ruin_link": 3,
	"quay_edge": 3, "keep_edge": 3, "ground_exposed_edge": 3, "quay_scree": 3,
}
const OBJECT_MODELS := {
	BattleObjectDefinition.Kind.CHAPEL_PEW: "chapel_pew",
	BattleObjectDefinition.Kind.LITTLE_CHALICE: "little_chalice",
	BattleObjectDefinition.Kind.SACRED_PILLAR: "sun_pillar",
	BattleObjectDefinition.Kind.SLEEPING_REMAINS: "reliquary",
	BattleObjectDefinition.Kind.DORMANT_RELIC: "dormant_relic",
	BattleObjectDefinition.Kind.EXPLOSIVE_BARREL: "explosive_barrel",
	BattleObjectDefinition.Kind.WATER_CISTERN: "reef_water_cistern",
	BattleObjectDefinition.Kind.ROCK_WALL: "reef_rock_cluster",
	BattleObjectDefinition.Kind.UNSTABLE_PILLAR: "bastion_broken_pillar",
	BattleObjectDefinition.Kind.RUBBLE: "bastion_rubble",
	BattleObjectDefinition.Kind.ELEMENTAL_TRAP: "elemental_trap",
	BattleObjectDefinition.Kind.SNARE_TRAP: "wire_snare",
	BattleObjectDefinition.Kind.SHOCK_TRAP: "coil_trap",
}

var camera: Camera3D
var static_root: Node3D
var object_root: Node3D
var object_visuals: Dictionary = {}
var static_revision := 0
var _map: BattleMapData
var _static_signature: Array = []
var _meshes: Dictionary = {}
var _surfaces: Array[ShaderMaterial] = []
var _sun: DirectionalLight3D
var _water: ShaderMaterial
var _has_water := false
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
	msaa_3d = Viewport.MSAA_4X
	for kind in 6:
		var material := ShaderMaterial.new()
		material.shader = load(KIT + "materials/painted_stone.gdshader") as Shader
		material.set_shader_parameter("brush", BRUSH)
		material.set_shader_parameter("surface_kind", kind)
		_surfaces.append(material)
	_water = ShaderMaterial.new()
	_water.shader = load(KIT + "materials/shallow_water.gdshader") as Shader
	_water.set_shader_parameter("brush", BRUSH)
	FolioMotion.preferences_changed.connect(_sync_water)
	_sync_water()
	static_root = Node3D.new()
	add_child(static_root)
	object_root = Node3D.new()
	add_child(object_root)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("20292b")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("a8b8d6")
	environment.ambient_light_energy = 0.52
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	# No SSAO or screen-reading water is required for the small tactical board.
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	_sun = DirectionalLight3D.new()
	_sun.light_color = Color("ffdfab")
	_sun.light_energy = 1.14
	_sun.shadow_enabled = true
	_sun.shadow_bias = 0.024
	_sun.shadow_normal_bias = 0.42
	_sun.directional_shadow_max_distance = 115.0
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(_sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-24, 0, 0)
	fill.light_color = Color("a8c4d0")
	fill.light_energy = 0.34
	add_child(fill)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.near = 0.1
	camera.far = 160.0
	add_child(camera)
	camera.make_current()

func _sync_water() -> void:
	_water.set_shader_parameter("flow", 0.0 if FolioMotion.speed == 2 else 1.0)
	_request_render()


## 静态场景复用已绘制的图像。角色、指向线和特效独立绘制，不要求地形逐帧重画。
func _request_render() -> void:
	render_target_update_mode = UPDATE_WHEN_VISIBLE if _has_water and FolioMotion.speed != 2 else UPDATE_ONCE


func sync_state(map: BattleMapData, surface: BattleSurfaceState, objects: Array) -> void:
	if map == null or camera == null:
		return
	var signature: Array = [map.get_instance_id(), map.theme_id, map.grid_columns,
		map.grid_rows, map.hex_size, map.grid_origin, map.map_size]
	for cell in map.get_layout_cells():
		signature.append([cell, map.get_cell_kind(cell), map.is_high_ground(cell), map.low_walls.has(cell), surface.get_terrain(cell) if surface != null else 0])
	_map = map
	if signature != _static_signature:
		_static_signature = signature
		_rebuild_terrain(surface)
		_view_signature.clear()
	_sync_objects(objects)

func set_view(extent: Vector2, offset: Vector2, zoom: float) -> void:
	if _map == null or camera == null or extent.x < 2 or extent.y < 2:
		return
	var pixels := get_parent().get_viewport().get_stretch_transform().get_scale()
	var signature: Array = [extent, offset, zoom, _map.hex_size, pixels]
	if signature == _view_signature:
		return
	_view_signature = signature
	_display_extent = extent
	# 仍按逻辑像素投影，纹理按实际视口分辨率绘制。
	size = Vector2i((extent * pixels).round())
	var center := ground_transform(offset, zoom).affine_inverse() * (extent * 0.5)
	var focus := Vector3(center.x, 0, center.y) / _map.hex_size
	camera.size = extent.y / (maxf(zoom, 0.01) * _map.hex_size)
	camera.position = focus + Vector3(0, sin(PITCH), cos(PITCH)) * 70.0
	camera.look_at(focus, Vector3.UP)
	_request_render()

func project_world(point: Vector3) -> Vector2:
	return camera.unproject_position(point) * _display_extent / Vector2(size)

func map_to_world(point: Vector2) -> Vector3:
	var at := Vector3(point.x, 0, point.y) / _map.hex_size
	if _map.is_high_ground(_map.map_to_cell(point)):
		at.y = BattleRelief.HEIGHT
	return at

func cell_to_world(cell: Vector2i) -> Vector3:
	return map_to_world(_map.cell_to_map(cell))

func object_screen_bounds(object: BattleObjectState) -> Rect2:
	if object == null or not object.is_active():
		return Rect2()
	var sprite := BattleSummonArt.for_object(object)
	if sprite != null:
		return sprite.bounds(project_world(cell_to_world(object.cell)), _display_extent.y * BattleHexGrid.SQRT_THREE / camera.size)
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
	if model in ["chapel_pew", "broken_pew", "little_chalice"] and not _meshes.has(model):
		_meshes[model] = CathedralProps.build(model)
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
	var ship := _map.theme_id == &"abyss_ship"
	var cathedral := _map.theme_id == &"gray_cathedral"
	var reef := _map.theme_id != &"bastion" and not cathedral
	_sun.rotation_degrees = Vector3(-41, 137 if reef else -139, 0)
	for material in _surfaces:
		material.set_shader_parameter("stage_size", _map.map_size / _map.hex_size)
		material.set_shader_parameter("sunlight", 1.0 if reef else -1.0)
	_water.set_shader_parameter("deep", ship)
	var contacts := {}
	var floors := {}
	for cell in _map.get_layout_cells():
		if _is_void(cell, surface) and not ship:
			continue
		if ship and _map.get_cell_kind(cell) == BattleMapData.CellKind.GAP:
			continue
		var terrain := surface.get_terrain(cell) if surface != null else 0
		var shallow := terrain == BattleSurfaceState.Terrain.SHALLOW_WATER
		var floor_name := "hex_bastion_ground" if not reef else "hex_reef_ground"
		if ship and _map.is_valid_cell(cell):
			shallow = not AbyssScaleRules.is_deck_tile(_map, cell, terrain)
			floor_name = "hex_shallow_water" if shallow else "hex_ship_deck"
		elif shallow:
			floor_name = "hex_shallow_water"
		elif terrain == BattleSurfaceState.Terrain.MAGMA_FISSURE:
			floor_name = "hex_magma_fissure"
		floors[cell] = floor_name
	for cell: Vector2i in floors:
		var floor_name: String = floors[cell]
		var shallow := floor_name == "hex_shallow_water"
		var at := cell_to_world(cell)
		var variant := posmod(cell.x * 7 + cell.y * 11, 6)
		var turn_floor := (reef and not ship) or floor_name == "hex_magma_fissure"
		_add(batches, floor_name, at, variant * PI / 3.0 if turn_floor else 0.0)
		var neighbors := BattleHexGrid.neighbors(cell)
		var vicinity := Vector2.ZERO
		var shoreline := 0
		for direction in range(6):
			var next := neighbors[direction]
			var neighbor: String = floors.get(next, "")
			if shallow and not neighbor.is_empty() and neighbor != "hex_shallow_water":
				shoreline |= 1 << direction
			if floor_name == "hex_ship_deck":
				if neighbor != floor_name:
					var bearing := direction * PI / 3.0
					_add(batches, "ship_gunwale", at, bearing)
					if direction in [0, 3] or posmod(cell.x * 3 + cell.y * 7 + direction, 8) == 0:
						_add(batches, "ship_bitt", at, bearing)
				continue
			if ship and shallow:
				continue
			if _map.get_cell_kind(next) == BattleMapData.CellKind.SOLID:
				vicinity += Vector2.RIGHT.rotated(-direction * PI / 3.0)
			var base := at
			if _map.is_high_ground(cell) and (neighbor.is_empty() or not _map.is_high_ground(next)):
				# 台面共用原有地砖。只向低处加一段台壁，临空处再从台脚接外沿断面。
				_add(batches, "reef_platform" if reef else "keep_platform", at, direction * PI / 3.0)
				base.y -= BattleRelief.HEIGHT
			if neighbor.is_empty() or (ship and neighbor == "hex_shallow_water"):
				var edge := "ground_exposed_edge"
				var rotation := direction * PI / 3.0
				if _map.get_cell_kind(next) == BattleMapData.CellKind.OUTSIDE and not shallow:
					edge = "quay_edge" if reef else "keep_edge"
					_add_trim(batches, at, cell, direction, reef)
				_add(batches, edge, base - Vector3.UP * (0.06 if shallow else 0.0), rotation)
			elif not shallow and neighbor == "hex_shallow_water":
				_add(batches, "reef_shore_edge", at, direction * PI / 3.0)
		contacts[at] = Vector2(shoreline, 0) if shallow else vicinity.limit_length()
		if cathedral and cell in [Vector2i(7, 8), Vector2i(3, 5), Vector2i(6, 5), Vector2i(1, 7), Vector2i(8, 7)]:
			_add(batches, "broken_pew", at, -0.26 if cell.x < 5 else 0.22)
		if _map.get_cell_kind(cell) != BattleMapData.CellKind.SOLID:
			continue
		if cathedral:
			_add(batches, "bastion_broken_pillar", at, variant * PI / 3.0, 1.4)
			continue
		var solid_directions: Array[int] = []
		for direction in range(6):
			if _map.get_cell_kind(neighbors[direction]) == BattleMapData.CellKind.SOLID:
				solid_directions.append(direction)
		var turn := variant * PI / 3.0
		if not reef and not solid_directions.is_empty():
			turn = solid_directions[0] * PI / 3.0
		var wall_scale := 0.4 if _map.low_walls.has(cell) else 1.0
		_add(batches, "reef_rock_cluster" if reef else "bastion_ruined_wall", at, turn, wall_scale)
		# One connector per shared edge; no six-sided facade or duplicate inner face.
		for direction in solid_directions:
			var next := neighbors[direction]
			if cell.y < next.y or (cell.y == next.y and cell.x < next.x):
				var link_scale := 0.4 if _map.low_walls.has(next) else wall_scale
				_add(batches, "reef_rock_link" if reef else "bastion_ruin_link", at, direction * PI / 3.0, link_scale)
	_has_water = batches.has("hex_shallow_water")
	_request_render()
	for model: String in batches:
		var transforms: Array = batches[model]
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_custom_data = model in ["hex_bastion_ground", "hex_reef_ground", "hex_shallow_water"]
		multimesh.mesh = _mesh(model)
		multimesh.instance_count = transforms.size()
		for index in range(transforms.size()):
			var transform: Transform3D = transforms[index]
			multimesh.set_instance_transform(index, transform)
			if multimesh.use_custom_data:
				var contact: Vector2 = contacts[transform.origin]
				var lamp := Vector2.ZERO if model == "hex_shallow_water" else _closest_light(batches, transform.origin, reef)
				multimesh.set_instance_custom_data(index, Color(contact.x, contact.y, lamp.x, lamp.y))
		var instance := MultiMeshInstance3D.new()
		instance.name = model
		instance.multimesh = multimesh
		instance.material_override = _water if model == "hex_shallow_water" else _surfaces[SURFACES.get(model, 0)]
		static_root.add_child(instance)

## 批次构建时记录最近的火盆，着色时只需一次距离计算。
func _closest_light(batches: Dictionary, at: Vector3, reef: bool) -> Vector2:
	var nearest := Vector2(8, 8)
	var key := "tide_beacon" if reef else "keep_brazier"
	for transform: Transform3D in batches.get(key, []):
		var offset := transform * Vector3(1.1, 0, 0) - at
		var delta := Vector2(offset.x, offset.z)
		if delta.length_squared() < nearest.length_squared():
			nearest = delta
	return nearest


## 外沿的石垛与系缆桩只在场外生成。避开前沿的高物件，绝不把内部深渊围成墙。
func _add_trim(batches: Dictionary, at: Vector3, cell: Vector2i, direction: int, reef: bool) -> void:
	if _map.theme_id == &"abyss_ship":
		return
	var turn := direction * PI / 3.0
	var cadence := posmod(5 * cell.x + 7 * cell.y + 3 * direction + cell.y * cell.x, 17)
	if direction in [4, 5]:
		if reef and cadence < 10:
			_add(batches, "quay_scree", at, turn)
		elif not reef and cadence < 6:
			_add(batches, "keep_banner", at, turn)
		return
	# 延伸的栈桥和阶梯只放在横向边界。避开不规则地图内弯处。
	if direction in [0, 3] and cell.y == floori(_map.grid_rows * .5):
		var step := BattleHexGrid.neighbors(cell)[direction] - cell
		if _map.get_cell_kind(cell + step * 2) == BattleMapData.CellKind.OUTSIDE:
			_add(batches, "quay_landing" if reef else "keep_stairs", at, turn)
			return
	if (direction in [1, 2] and cell.y > 0) or cadence > 6:
		return
	var lamp := cadence <= 1
	var model := "tide_beacon" if reef else "keep_brazier"
	if not lamp:
		model = "quay_post" if reef else "keep_spur"
	_add(batches, model, at, turn)

func _is_void(cell: Vector2i, surface: BattleSurfaceState) -> bool:
	return _map.get_cell_kind(cell) in [BattleMapData.CellKind.OUTSIDE, BattleMapData.CellKind.GAP] \
		or (surface != null and surface.get_terrain(cell) == BattleSurfaceState.Terrain.ABYSS)

func _add(batches: Dictionary, model: String, at: Vector3, turn: float, height: float = 1.0) -> void:
	if not batches.has(model):
		batches[model] = []
	(batches[model] as Array).append(Transform3D(Basis(Vector3.UP, turn).scaled(Vector3(1, height, 1)), at))

func _sync_objects(objects: Array) -> void:
	var alive := {}
	for object: BattleObjectState in objects:
		if object == null or not object.is_active() or BattleSummonArt.for_object(object) != null:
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
			visual.material_override = _surfaces[0]
			object_root.add_child(visual)
			object_visuals[key] = visual
		var model_mesh := _mesh(model)
		var at := cell_to_world(object.cell)
		if visual.mesh == model_mesh and visual.position == at:
			continue
		visual.mesh = model_mesh
		visual.position = at
		_request_render()
		var turn := posmod(object.cell.x * 5 + object.cell.y * 3, 6) * PI / 3.0
		visual.rotation.y = 0.0 if model == "chapel_pew" else -0.22 if model in ["sun_pillar", "reliquary", "wire_snare"] else turn
	for key in object_visuals.keys():
		if not alive.has(key):
			var visual := object_visuals[key] as MeshInstance3D
			object_root.remove_child(visual)
			visual.queue_free()
			object_visuals.erase(key)
			_request_render()
