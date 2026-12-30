extends Resource
class_name BattleMapData

const BattleHexGrid = preload("res://scripts/battle/battle_hex_grid.gd")
const BattleElementCell = preload("res://scripts/battle/battle_element_cell.gd")
const BattleTerrainCell = preload("res://scripts/battle/battle_terrain_cell.gd")
const BattleObjectPlacement = preload("res://scripts/battle/battle_object_placement.gd")

enum CellKind { FLOOR, GAP, SOLID, OUTSIDE }

@export var layout_rows: PackedStringArray = []
@export var player_deployment_cells: Array[Vector2i] = []
@export var enemy_spawn_cells: Array[Vector2i] = []
@export var hold_positions: Array[Dictionary] = []
@export var theme_id: StringName = &""

@export var map_size: Vector2 = Vector2(900, 600)
@export var background_texture: Texture2D
@export_group("Hex Grid")
@export_range(1, 64, 1) var grid_columns: int = 12
@export_range(1, 64, 1) var grid_rows: int = 9
@export_range(8.0, 128.0, 1.0) var hex_size: float = 40.0
@export var grid_origin: Vector2 = Vector2(50, 45)
@export_range(1, 16, 1) var player_deployment_columns: int = 3
@export_range(1, 16, 1) var enemy_spawn_columns: int = 3
@export_group("Elements")
@export var element_cells: Array[BattleElementCell] = []
@export_group("Battlefield Features")
## 高度和通行性、地表独立。固定障碍默认高墙，矮墙由地图明确标注。
@export var high_ground: Array[Vector2i] = []
@export var low_walls: Array[Vector2i] = []
@export var terrain_cells: Array[BattleTerrainCell] = []
@export var object_placements: Array[BattleObjectPlacement] = []

func is_high_ground(cell: Vector2i) -> bool:
	return high_ground.has(cell)


func is_valid_cell(cell: Vector2i) -> bool:
	return get_cell_kind(cell) == CellKind.FLOOR


func is_player_deployment_cell(cell: Vector2i) -> bool:
	return is_valid_cell(cell) and (player_deployment_cells.has(cell) if not layout_rows.is_empty() else cell.x < mini(player_deployment_columns, grid_columns))


func is_enemy_spawn_cell(cell: Vector2i) -> bool:
	return is_valid_cell(cell) and (enemy_spawn_cells.has(cell) if not layout_rows.is_empty() else cell.x >= maxi(0, grid_columns - enemy_spawn_columns))


func map_to_cell(position: Vector2) -> Vector2i:
	return BattleHexGrid.map_to_cell(position, hex_size, grid_origin)


func cell_to_map(cell: Vector2i) -> Vector2:
	return BattleHexGrid.cell_to_map(cell, hex_size, grid_origin)


func get_cell_polygon(cell: Vector2i) -> PackedVector2Array:
	return BattleHexGrid.polygon(cell, hex_size, grid_origin)


func get_distance(a: Vector2i, b: Vector2i) -> int:
	return BattleHexGrid.distance(a, b)


func get_line(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	return BattleHexGrid.line(a, b)


func get_all_cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for row in range(grid_rows):
		for column in range(grid_columns):
			if is_valid_cell(Vector2i(column, row)):
				result.append(Vector2i(column, row))
	return result


func get_cells_in_range(origin_cell: Vector2i, cell_range: int) -> Array[Vector2i]:
	# 限定每一行与六边形相交的区间。逐行从左向右，保留范围伤害和预览的旧格序。
	var result: Array[Vector2i] = []
	var radius := maxi(0, cell_range)
	var origin := BattleHexGrid.offset_to_axial(origin_cell)
	for row in range(maxi(0, origin.y - radius), mini(grid_rows, origin.y + radius + 1)):
		var dr := row - origin.y
		# 轴坐标满足 |dq|、|dr|、|dq + dr| 均不超过半径。
		var column := origin.x + (row >> 1)
		var first := maxi(0, column - radius - mini(0, dr))
		var last := mini(grid_columns - 1, column + radius - maxi(0, dr))
		for x in range(first, last + 1):
			var cell := Vector2i(x, row)
			if is_valid_cell(cell):
				result.append(cell)
	return result


func random_enemy_spawn_cell(rng: RandomNumberGenerator) -> Vector2i:
	if not layout_rows.is_empty():
		return enemy_spawn_cells[rng.randi_range(0, enemy_spawn_cells.size() - 1)] if not enemy_spawn_cells.is_empty() else BattleHexGrid.INVALID_CELL
	return Vector2i(
		rng.randi_range(maxi(0, grid_columns - enemy_spawn_columns), grid_columns - 1),
		rng.randi_range(0, grid_rows - 1)
	)


func get_cell_kind(cell: Vector2i) -> int:
	if layout_rows.is_empty():
		return CellKind.FLOOR if cell.x >= 0 and cell.x < grid_columns and cell.y >= 0 and cell.y < grid_rows else CellKind.OUTSIDE
	if cell.y < 0 or cell.y >= layout_rows.size() or cell.x < 0 or cell.x >= layout_rows[cell.y].length():
		return CellKind.OUTSIDE
	match layout_rows[cell.y][cell.x]:
		".": return CellKind.FLOOR
		"~": return CellKind.GAP
		"#": return CellKind.SOLID
	return CellKind.OUTSIDE


func get_layout_cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for row in range(grid_rows):
		for column in range(grid_columns):
			var cell := Vector2i(column, row)
			if get_cell_kind(cell) != CellKind.OUTSIDE:
				result.append(cell)
	return result


func blocks_static_sight(cell: Vector2i) -> bool:
	return get_cell_kind(cell) in [CellKind.SOLID, CellKind.OUTSIDE]


func rebuild_layout_geometry() -> void:
	if layout_rows.is_empty():
		return
	grid_rows = layout_rows.size()
	grid_columns = layout_rows[0].length()
	grid_origin = Vector2.ZERO
	var bounds := Rect2()
	var initialized := false
	for cell in get_layout_cells():
		for point in get_cell_polygon(cell):
			if not initialized:
				bounds = Rect2(point, Vector2.ZERO)
				initialized = true
			else:
				bounds = bounds.expand(point)
	grid_origin = Vector2(16, 16) - bounds.position
	map_size = bounds.size + Vector2(32, 32)
