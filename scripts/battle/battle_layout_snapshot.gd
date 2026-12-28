extends RefCounted
class_name BattleLayoutSnapshot

const VERSION := 1

static func encode(map: BattleMapData, template_id: StringName, template_version: int, enemy_cells: Array[Vector2i]) -> Dictionary:
	var data := {"version": VERSION, "template_id": String(template_id), "template_version": template_version,
		"layout_rows": Array(map.layout_rows), "hex_size": map.hex_size,
		"grid_origin": [map.grid_origin.x, map.grid_origin.y], "map_size": [map.map_size.x, map.map_size.y],
		"high_ground": _encode_cells(map.high_ground), "low_walls": _encode_cells(map.low_walls),
		"theme_id": String(map.theme_id), "player_cells": _encode_cells(map.player_deployment_cells),
		"enemy_zone_cells": _encode_cells(map.enemy_spawn_cells), "enemy_cells": _encode_cells(enemy_cells),
		"terrain_cells": [], "element_cells": [], "object_placements": [], "hold_positions": []}
	for entry in map.terrain_cells:
		data.terrain_cells.append({"cell": [entry.cell.x, entry.cell.y], "terrain": entry.terrain})
	for entry in map.element_cells:
		data.element_cells.append({"cell": [entry.cell.x, entry.cell.y], "element": entry.element, "renewable": entry.renewable})
	for entry in map.object_placements:
		data.object_placements.append({"cell": [entry.cell.x, entry.cell.y], "kind": entry.object_kind, "fall_direction": [entry.fall_direction.x, entry.fall_direction.y]})
	for entry in map.hold_positions:
		data.hold_positions.append({"id": String(entry.id), "cell": [entry.cell.x, entry.cell.y], "watched_cells": _encode_cells(entry.watched_cells)})
	return data

static func validate(data: Dictionary) -> PackedStringArray:
	if not _integer(data.get("version")) or int(data.version) != VERSION:
		return PackedStringArray(["不支持的布局快照版本"])
	if not data.get("template_id") is String or String(data.template_id).is_empty() \
			or not _integer(data.get("template_version")) or data.template_version < 1 or not data.get("theme_id") is String:
		return PackedStringArray(["布局身份无效"])
	if not data.get("layout_rows") is Array or data.layout_rows.is_empty() or data.layout_rows.size() > 64:
		return PackedStringArray(["布局行数无效"])
	for row in data.layout_rows:
		if not row is String or row.length() < 1 or row.length() > 64:
			return PackedStringArray(["布局行无效"])
	if not _number(data.get("hex_size")) or data.hex_size < 8 or data.hex_size > 128 \
			or not _pair(data.get("grid_origin"), false) or not _pair(data.get("map_size"), false):
		return PackedStringArray(["布局显示尺寸无效"])
	for key in ["player_cells", "enemy_zone_cells", "enemy_cells", "high_ground", "low_walls"]:
		if not _cell_list(data.get(key, [] if key in ["high_ground", "low_walls"] else null)):
			return PackedStringArray(["布局坐标无效：" + key])
	for key in ["terrain_cells", "element_cells", "object_placements", "hold_positions"]:
		if not data.get(key) is Array or data[key].size() > 4096:
			return PackedStringArray(["布局内容无效：" + key])
		for entry in data[key]:
			if not entry is Dictionary or not _pair(entry.get("cell"), true):
				return PackedStringArray(["布局内容坐标无效"])
			if key == "terrain_cells" and (not _integer(entry.get("terrain")) or entry.terrain < 1 or entry.terrain > 3):
				return PackedStringArray(["未知地形"])
			if key == "element_cells" and (not entry.get("renewable", true) is bool or not _integer(entry.get("element")) or entry.element < 1 or entry.element > 4):
				return PackedStringArray(["未知元素"])
			if key == "object_placements":
				if not _integer(entry.get("kind")) or not BattleObjectDefinition.is_map_obstacle(int(entry.kind)) or not _pair(entry.get("fall_direction"), true):
					return PackedStringArray(["未知障碍或倒塌方向"])
				var direction := Vector2i(int(entry.fall_direction[0]), int(entry.fall_direction[1]))
				if direction != Vector2i.ZERO and not BattleHexGrid.AXIAL_DIRECTIONS.has(direction):
					return PackedStringArray(["倒塌方向无效"])
				if entry.kind == BattleObjectDefinition.Kind.UNSTABLE_PILLAR and direction == Vector2i.ZERO:
					return PackedStringArray(["墙柱缺少倒塌方向"])
			if key == "hold_positions" and (not entry.get("id") is String or entry.id.is_empty() or not _cell_list(entry.get("watched_cells"))):
				return PackedStringArray(["防守位无效"])
	var map := _decode_unchecked(data)
	var expected := map.duplicate(true) as BattleMapData
	expected.rebuild_layout_geometry()
	if not map.grid_origin.is_equal_approx(expected.grid_origin) or not map.map_size.is_equal_approx(expected.map_size):
		return PackedStringArray(["布局几何与尺寸不一致"])
	var errors := BattleMapTemplateService.validate(null, map)
	var occupied := {}
	for object in map.object_placements:
		occupied[object.cell] = true
	for cell in _decode_cells(data.enemy_cells):
		if not map.is_enemy_spawn_cell(cell) or occupied.has(cell):
			errors.append("敌人落点无效或重复")
		occupied[cell] = true
	return errors

static func decode(data: Dictionary) -> BattleMapData:
	return _decode_unchecked(data) if validate(data).is_empty() else null

static func decode_enemy_cells(data: Dictionary) -> Array[Vector2i]:
	return _decode_cells(data.enemy_cells) if validate(data).is_empty() else []

static func _decode_unchecked(data: Dictionary) -> BattleMapData:
	var map := BattleMapData.new()
	map.layout_rows = PackedStringArray(data.layout_rows)
	map.grid_columns = map.layout_rows[0].length()
	map.grid_rows = map.layout_rows.size()
	map.hex_size = float(data.hex_size)
	map.grid_origin = Vector2(float(data.grid_origin[0]), float(data.grid_origin[1]))
	map.map_size = Vector2(float(data.map_size[0]), float(data.map_size[1]))
	map.theme_id = StringName(data.theme_id)
	map.high_ground = _decode_cells(data.get("high_ground", []))
	map.low_walls = _decode_cells(data.get("low_walls", []))
	map.player_deployment_cells = _decode_cells(data.player_cells)
	map.enemy_spawn_cells = _decode_cells(data.enemy_zone_cells)
	for value in data.terrain_cells:
		var entry := BattleTerrainCell.new()
		entry.cell = Vector2i(int(value.cell[0]), int(value.cell[1]))
		entry.terrain = int(value.terrain)
		map.terrain_cells.append(entry)
	for value in data.element_cells:
		var entry := BattleElementCell.new()
		entry.cell = Vector2i(int(value.cell[0]), int(value.cell[1]))
		entry.element = int(value.element)
		entry.renewable = value.get("renewable", true)
		map.element_cells.append(entry)
	for value in data.object_placements:
		var entry := BattleObjectPlacement.new()
		entry.cell = Vector2i(int(value.cell[0]), int(value.cell[1]))
		entry.object_kind = int(value.kind)
		entry.fall_direction = Vector2i(int(value.fall_direction[0]), int(value.fall_direction[1]))
		map.object_placements.append(entry)
	for value in data.hold_positions:
		map.hold_positions.append({"id": StringName(value.id), "cell": Vector2i(int(value.cell[0]), int(value.cell[1])), "watched_cells": _decode_cells(value.watched_cells)})
	return map

static func _encode_cells(cells: Array) -> Array:
	var result: Array = []
	for cell: Vector2i in cells:
		result.append([cell.x, cell.y])
	return result

static func _decode_cells(cells: Array) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for cell in cells:
		result.append(Vector2i(int(cell[0]), int(cell[1])))
	return result

static func _cell_list(value: Variant) -> bool:
	if not value is Array or value.size() > 4096:
		return false
	for cell in value:
		if not _pair(cell, true):
			return false
	return true

static func _pair(value: Variant, integral: bool) -> bool:
	if not value is Array or value.size() != 2:
		return false
	return (_integer(value[0]) and _integer(value[1])) if integral else (_number(value[0]) and _number(value[1]))

static func _integer(value: Variant) -> bool:
	return _number(value) and value == int(value) and absf(float(value)) < 1000000

static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))
