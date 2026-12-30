extends Node2D
class_name BattleSurfaceLayer

## 与地形同投影的独立画层。结算期间只登记格子，绘制前一次读出每格的最终状态。
## 同一批六边形共用一个材质。镜头移动和材质动画都不需要重新查询地表。
const E := BattleSurfaceState.Element
const T := BattleSurfaceState.Terrain
const PAINT := preload("res://scripts/battle/ui/battle_surface.gdshader")
const AirLayer := preload("res://scripts/battle/ui/battle_air_layer.gd")
const BRUSH := preload("res://assets/art/environment_3d/brush.webp")
const WATER := 1 << (E.WATER - 1)
const SCORCHED := 16
const DRY_BED := 32
const SHALLOWS := 64
const BURST_SECONDS := 0.36

class Tile:
	var cell: Vector2i
	var center: Vector2
	var components: Array[int]
	var ocean: bool
	var paint: Color

var revision := 0
var clouds := AirLayer.new()
var _controller: BattleController
var _state: BattleSurfaceState
var _map: BattleMapData
var _revision := -1
var _dirty: Dictionary[Vector2i, int] = {}
var _slots: Dictionary[Vector2i, int] = {}
var _tiles: Array[Tile] = []
var _mesh := MultiMesh.new()
var _paint := ShaderMaterial.new()
var _observe := false
var _initial := true
var _clock := 1.0
var _last_burst := 0.0


func _init() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	_mesh.transform_format = MultiMesh.TRANSFORM_2D
	_mesh.use_custom_data = true
	_mesh.mesh = quad
	_paint.shader = PAINT
	_paint.set_shader_parameter("brush", BRUSH)
	_paint.set_shader_parameter("rise", BattleRelief.LIFT)
	var sheets := MultiMeshInstance2D.new()
	sheets.multimesh = _mesh
	sheets.material = _paint
	sheets.show_behind_parent = true
	add_child(sheets)
	add_child(clouds)


func _ready() -> void:
	self_modulate.a = 1.0 if _observe else 0.86
	FolioMotion.preferences_changed.connect(_sync_motion)
	_sync_motion()
	set_process(false)


func bind(controller: BattleController, terrain_revision: int) -> void:
	if controller == _controller and controller.surface_state == _state and controller.map_data == _map and terrain_revision == _revision:
		return
	if _controller != null:
		_controller.surface_reaction_presented.disconnect(_on_reaction)
	if _state != null:
		_state.state_changed.disconnect(_on_changed)
		_state.cleared.disconnect(_reset)
	_controller = controller
	_map = controller.map_data
	_state = controller.surface_state
	_revision = terrain_revision
	_controller.surface_reaction_presented.connect(_on_reaction)
	if _state != null:
		_state.state_changed.connect(_on_changed)
		_state.cleared.connect(_reset)
	_reset()


func _reset() -> void:
	revision += 1
	set_process(false)
	_clock = 1.0
	_last_burst = 0.0
	_paint.set_shader_parameter("clock", _clock)
	_dirty.clear()
	_slots.clear()
	_tiles.clear()
	clouds.reset(_map)
	_initial = true
	_mesh.visible_instance_count = 0
	if _map != null and _state != null:
		var capacity := _map.grid_columns * _map.grid_rows
		if _mesh.instance_count != capacity:
			_mesh.instance_count = capacity
			_mesh.visible_instance_count = 0
		for cell in _state.get_all_active_cells():
			_dirty[cell] = E.NONE
	queue_redraw()


func set_view(projection: Transform2D, observing: bool) -> void:
	transform = projection
	if _observe != observing:
		_observe = observing
		self_modulate.a = 1.0 if observing else 0.86
		queue_redraw()


func _on_changed(cell: Vector2i) -> void:
	revision += 1
	if not _dirty.has(cell):
		_dirty[cell] = E.NONE
		queue_redraw()


func _on_reaction(cell: Vector2i, element: int) -> void:
	# 同帧叠加只留一次脉冲，爆燃比烈焰更明显。
	if _dirty.get(cell, E.NONE) != E.IGNITION:
		_dirty[cell] = element
		queue_redraw()


func _draw() -> void:
	if _map == null or _state == null:
		return
	if not _dirty.is_empty():
		for cell in _dirty:
			_update_tile(cell, _dirty[cell])
		_dirty.clear()
		_mesh.visible_instance_count = _tiles.size()
		clouds.flush()
	_initial = false
	# 这些绘制命令由 CanvasItem 保留，单位动作、移动鼠标、缩放都不会逐帧重画符号。
	for tile in _tiles:
		if tile.ocean and not _observe:
			continue
		var count := tile.components.size()
		var step := 0.38 if count == 4 else 0.42
		var y := -0.38 if _map.is_high_ground(tile.cell) else 0.36
		for i in count:
			var x := -0.45 if count == 1 else (i - (count - 1) * 0.5) * step
			var p := tile.center + Vector2(x, y) * _map.hex_size
			BattleMapMarks.element(self, p, tile.components[i], _map.hex_size * step * 0.48)


func _update_tile(cell: Vector2i, reaction: int) -> void:
	var ground := _state.get_ground_effect(cell)
	var air := _state.get_air_effect(cell)
	var terrain := _state.get_terrain(cell)
	var mask := 0
	for element in _state.get_reaction_elements(cell):
		mask |= 1 << (element - 1)
	if _state.is_scorched_earth(cell):
		mask |= SCORCHED
	# 水被消耗后用干涸河床遮住静态水景，不让地形模型冒充仍可使用的水格。
	if terrain in [T.SHALLOW_WATER, T.ABYSS] and not _state.is_water(cell):
		mask |= DRY_BED
	elif terrain == T.SHALLOW_WATER:
		mask |= SHALLOWS
	if mask == 0 and ground == E.NONE and air == E.NONE:
		_remove_tile(cell)
		return
	var index: int = _slots.get(cell, -1)
	var tile: Tile
	var fresh := index < 0
	if fresh:
		index = _tiles.size()
		tile = Tile.new()
		tile.cell = cell
		tile.center = BattleRelief.center(_map, cell)
		_tiles.append(tile)
		_slots[cell] = index
		_place(index, tile)
	else:
		tile = _tiles[index]

	# 深水本身由船外的连续海面表现。仅有水时按观察键再显示标记。
	tile.ocean = _map.theme_id == &"abyss_ship" and terrain == T.ABYSS and mask == WATER and ground == E.NONE and air == E.NONE
	var paint_mask := 0 if tile.ocean else mask
	if not tile.ocean:
		paint_mask |= BattleRelief.occlusion(_map, cell) << 7
	if not fresh and tile.paint.r == paint_mask and int(tile.paint.g) == ground and int(tile.paint.b) == air and reaction == E.NONE:
		return
	tile.components = _state.get_readable_elements(cell)
	clouds.set_cell(cell, air, mask)
	var start := 0.0
	if not _initial and FolioMotion.speed != 2:
		_last_burst = _clock
		start = -_clock if reaction == E.IGNITION else _clock
		set_process(true)
	# 颜色通道是实例数据。小数位提供固定的笔触相位，交换槽位也不会跳变。
	var phase := posmod(cell.x * 7 + cell.y * 11, 16) / 16.0
	tile.paint = Color(paint_mask, ground, air + phase, start)
	_mesh.set_instance_custom_data(index, tile.paint)


func _place(index: int, tile: Tile) -> void:
	var radius := _map.hex_size
	_mesh.set_instance_transform_2d(index, Transform2D(Vector2.RIGHT * radius, Vector2.DOWN * radius, tile.center))


func _remove_tile(cell: Vector2i) -> void:
	if not _slots.has(cell):
		return
	clouds.set_cell(cell, E.NONE, 0)
	# 尾项补洞，批次始终紧凑。移除一个格子最多搬动一个实例。
	var index := _slots[cell]
	_slots.erase(cell)
	var last: Tile = _tiles.pop_back()
	if index < _tiles.size():
		_tiles[index] = last
		_slots[last.cell] = index
		_place(index, last)
		_mesh.set_instance_custom_data(index, last.paint)


func _sync_motion() -> void:
	clouds.sync_motion()
	_paint.set_shader_parameter("motion", 0.0 if FolioMotion.speed == 2 else 1.0)
	if FolioMotion.speed == 2:
		_clock = _last_burst + 1.0
		set_process(false)
	_paint.set_shader_parameter("clock", _clock)


func _process(delta: float) -> void:
	# 全场只推进一个短时钟。常驻波纹和烟气交给材质，不触发 3D 场景或地图重绘。
	var duration := FolioMotion.duration(BURST_SECONDS)
	if duration <= 0.0:
		_sync_motion()
		return
	_clock = minf(_last_burst + 1.0, _clock + delta / duration)
	_paint.set_shader_parameter("clock", _clock)
	if _clock >= _last_burst + 1.0:
		set_process(false)
