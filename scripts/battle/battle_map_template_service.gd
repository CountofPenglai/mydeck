extends RefCounted
class_name BattleMapTemplateService

# Explicit resource dependencies survive export. New battle construction owns
# selection, validation and whole-roster placement; saved layouts use the codec.
const TEMPLATES := [preload("res://resources/battle/templates/reef_pass.tres"), preload("res://resources/battle/templates/bastion_gate.tres")]
const CATHEDRAL := preload("res://resources/battle/templates/gray_cathedral.tres")
const ABYSS_SHIP := preload("res://resources/battle/templates/abyss_ship.tres")
const FALLBACK := preload("res://resources/battle/templates/compatibility_field.tres")

## 固定首领场地也转换为完整布局快照；保留格子与出生区域，不另抽地图。
static func freeze_fixed_map(source: BattleMapData) -> BattleMapData:
	if source == null:
		return null
	var map := source.duplicate(true) as BattleMapData
	if map.layout_rows.is_empty():
		for cell in map.get_all_cells():
			if map.is_player_deployment_cell(cell):
				map.player_deployment_cells.append(cell)
			if map.is_enemy_spawn_cell(cell):
				map.enemy_spawn_cells.append(cell)
		for row in range(map.grid_rows):
			map.layout_rows.append(".".repeat(map.grid_columns))
	map.rebuild_layout_geometry()
	return map

static func get_template(id: StringName) -> BattleMapTemplate:
	if id == CATHEDRAL.template_id:
		return CATHEDRAL
	if id == ABYSS_SHIP.template_id:
		return ABYSS_SHIP
	for template: BattleMapTemplate in TEMPLATES:
		if template.template_id == id:
			return template
	return FALLBACK if id == FALLBACK.template_id else null

static func select(chapter: int, tier: int, enemy_archetypes: Array, seed: int, source_rng: RandomNumberGenerator = null) -> BattleMapTemplate:
	if tier == AdventureEnums.EncounterTier.BOSS:
		# 首领专属地图按出场身份选择，不能混入章节随机模板池。
		if chapter == 2 and enemy_archetypes.has(CathedralBattle.PALADIN):
			return CATHEDRAL
		return ABYSS_SHIP if chapter == 1 and enemy_archetypes.has(&"abyss_scale") else null
	var choices: Array[BattleMapTemplate] = []
	for template: BattleMapTemplate in TEMPLATES:
		if template.chapter != chapter or not template.allowed_tiers.has(tier):
			continue
		var excluded := false
		for id in enemy_archetypes:
			excluded = excluded or template.excluded_enemy_archetypes.has(String(id))
		if not excluded:
			choices.append(template)
	if choices.is_empty():
		return FALLBACK
	var rng := source_rng if source_rng != null else RunRandomStreams.create(seed).get_stream(&"battle")
	return choices[rng.randi_range(0, choices.size() - 1)]

static func build(template: BattleMapTemplate, feature_seed: int, force_abyss: bool, source_rng: RandomNumberGenerator = null, tier := AdventureEnums.EncounterTier.WEAK) -> BattleMapData:
	if template == null or template.authored_map == null:
		return null
	var map := template.authored_map.duplicate(true) as BattleMapData
	map.rebuild_layout_geometry()
	if not validate(template, map).is_empty():
		return null
	if template.template_id == CATHEDRAL.template_id:
		CathedralBattle.place_furniture(map)
		return map if validate(template, map).is_empty() else null
	if template.template_id == ABYSS_SHIP.template_id:
		# 甲板就是部署区。冻结其余可站立格的深渊，使部署、开战和读档看到相同的地形。
		for cell in map.get_all_cells():
			if not map.is_player_deployment_cell(cell):
				var abyss := BattleTerrainCell.new()
				abyss.cell = cell
				abyss.terrain = BattleSurfaceState.Terrain.ABYSS
				map.terrain_cells.append(abyss)
		return map if validate(template, map).is_empty() else null
	if force_abyss and template.terrain_candidates.is_empty():
		return null
	if template.chapter == 2 and tier in [AdventureEnums.EncounterTier.WEAK, AdventureEnums.EncounterTier.MIXED, AdventureEnums.EncounterTier.STRONG, AdventureEnums.EncounterTier.AMBUSH]:
		var rng := source_rng if source_rng != null else RunRandomStreams.create(feature_seed).get_stream(&"battle")
		BastionField.populate(template, map, rng, tier == AdventureEnums.EncounterTier.STRONG)
	else:
		BattlefieldFeatureGenerator.populate_template(template, map, feature_seed, force_abyss, source_rng)
	if not validate(template, map).is_empty():
		map = template.authored_map.duplicate(true) as BattleMapData
		map.rebuild_layout_geometry()
		if force_abyss:
			var entry := BattleTerrainCell.new()
			entry.cell = template.terrain_candidates[0]
			entry.terrain = BattleSurfaceState.Terrain.ABYSS
			map.terrain_cells.append(entry)
	return map if validate(template, map).is_empty() else null

static func validate(template: BattleMapTemplate, map: BattleMapData) -> PackedStringArray:
	var errors := PackedStringArray()
	if map == null or map.layout_rows.is_empty() or map.layout_rows.size() > 64:
		return PackedStringArray(["地图布局缺失或过大"])
	var width := map.layout_rows[0].length()
	if width < 1 or width > 64:
		return PackedStringArray(["地图宽度无效"])
	for row in map.layout_rows:
		if row.length() != width:
			errors.append("地图行宽不一致")
		for ch in row:
			if ch not in [".", "~", "#", " "]:
				errors.append("未知空间类别")
	if map.grid_columns != width or map.grid_rows != map.layout_rows.size():
		errors.append("地图尺寸不匹配")
	var heights := {}
	for cell in map.high_ground:
		if (not map.is_valid_cell(cell) and map.get_cell_kind(cell) != BattleMapData.CellKind.SOLID) or heights.has(cell):
			errors.append("高台坐标无效或重复")
		heights[cell] = true
	var walls := {}
	for cell in map.low_walls:
		if map.get_cell_kind(cell) != BattleMapData.CellKind.SOLID or walls.has(cell):
			errors.append("矮墙坐标无效或重复")
		walls[cell] = true
	var zones := {}
	for zone in [map.player_deployment_cells, map.enemy_spawn_cells]:
		if zone.is_empty():
			errors.append("出生区域为空")
		for cell: Vector2i in zone:
			if not map.is_valid_cell(cell) or zones.has(cell):
				errors.append("出生区域无效或重叠")
			zones[cell] = true
	var held := {}
	for hold in map.hold_positions:
		if not hold.get("id") is StringName and not hold.get("id") is String:
			errors.append("防守位身份无效")
			continue
		if held.has(String(hold.id)) or not hold.get("cell") is Vector2i or not hold.get("watched_cells") is Array:
			errors.append("防守位定义无效")
			continue
		held[String(hold.id)] = true
		if not map.is_valid_cell(hold.cell) or hold.watched_cells.is_empty():
			errors.append("防守位不是地面或没有通道")
		for cell in hold.watched_cells:
			if not cell is Vector2i or not map.is_valid_cell(cell):
				errors.append("通道格无效")
				continue
			var line := map.get_line(hold.cell, cell)
			for index in range(1, line.size() - 1):
				if map.blocks_static_sight(line[index]):
					errors.append("防守位无法控制关联通道")
	var blocked := {}
	for entries in [map.terrain_cells, map.element_cells, map.object_placements]:
		var seen := {}
		for entry in entries:
			if entry == null or not map.is_valid_cell(entry.cell) or seen.has(entry.cell):
				errors.append("固定或生成内容位置无效")
				continue
			seen[entry.cell] = true
			if entry is BattleTerrainCell and (entry.terrain < 1 or entry.terrain > BattleSurfaceState.Terrain.ABYSS):
				errors.append("地形类别无效")
			if entry is BattleElementCell and (entry.element < 1 or entry.element > 4):
				errors.append("元素类别无效")
			if entry is BattleObjectPlacement:
				if not BattleObjectDefinition.is_map_obstacle(entry.object_kind) or zones.has(entry.cell):
					errors.append("障碍类别或位置无效")
				blocked[entry.cell] = true
	if not connected(map, blocked):
		errors.append("地面路线被切断")
	if template != null:
		var fixed := {}
		for entries in [template.authored_map.terrain_cells, template.authored_map.element_cells, template.authored_map.object_placements]:
			for entry in entries:
				fixed[entry.cell] = true
		for candidates in [template.terrain_candidates, template.object_candidates]:
			var seen := {}
			for cell: Vector2i in candidates:
				if not map.is_valid_cell(cell) or seen.has(cell) or fixed.has(cell) or zones.has(cell) or template.protected_cells.has(cell):
					errors.append("随机候选侵入保留区域")
				seen[cell] = true
		for cell in template.protected_cells:
			if not map.is_valid_cell(cell):
				errors.append("保留区域不是地面")
	return errors

static func connected(map: BattleMapData, blocked: Dictionary = {}) -> bool:
	var floors: Array[Vector2i] = []
	for cell in map.get_all_cells():
		if not blocked.has(cell):
			floors.append(cell)
	if floors.is_empty():
		return false
	var seen := {floors[0]: true}
	var pending: Array[Vector2i] = [floors[0]]
	var index := 0
	while index < pending.size():
		for cell in BattleHexGrid.neighbors(pending[index]):
			if map.is_valid_cell(cell) and not blocked.has(cell) and not seen.has(cell):
				seen[cell] = true
				pending.append(cell)
		index += 1
	return seen.size() == floors.size()

static func plan_spawns(map: BattleMapData, enemies: Array[EnemyState], seed: int, source_rng: RandomNumberGenerator = null) -> Dictionary:
	var result := {"ok": false, "cells": [], "errors": PackedStringArray()}
	var available: Array[Vector2i] = map.enemy_spawn_cells.duplicate()
	var rng := source_rng if source_rng != null else RunRandomStreams.create(seed).get_stream(&"battle")
	BattlefieldFeatureGenerator._shuffle_cells(available, rng)
	for object in map.object_placements:
		available.erase(object.cell)
	if available.size() < enemies.size():
		result.errors.append("敌方出生容量不足")
		return result
	var cells: Array[Vector2i] = []
	for enemy in enemies:
		if enemy == null or enemy.enemy_data == null:
			result.errors.append("敌人配置缺失")
			return result
		var chosen := available[0]
		var tags := enemy.enemy_data.unit_tags
		if tags.has("military") or tags.has("statue"):
			var found := false
			for i in range(cells.size()):
				var anchor := enemies[i].enemy_data
				if not (anchor.unit_tags.has("military") if tags.has("military") else anchor.archetype_id == &"gray_bastion_paladin"):
					continue
				for candidate in map.get_cells_in_range(cells[i], 1):
					if available.has(candidate):
						chosen = candidate
						found = true
						break
				if found:
					break
		cells.append(chosen)
		available.erase(chosen)
	result.ok = true
	result.cells = cells
	return result
