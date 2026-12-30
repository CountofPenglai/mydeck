extends Node

const E := BattleSurfaceState.Element
const T := BattleSurfaceState.Terrain
var failures := 0
var draws := 0
var layer := BattleSurfaceLayer.new()


func _ready() -> void:
	add_child(layer)
	layer.draw.connect(func(): draws += 1)
	var c := _battle()
	var state := c.surface_state
	var pool := Vector2i(2, 1)
	var bank := Vector2i(3, 1)
	state.set_terrain(pool, T.SHALLOW_WATER)
	state.set_base_element(bank, E.EARTH)
	layer.bind(c, 1)
	await _flush()
	_expect(layer._slots.size() == 2 and layer._mesh.visible_instance_count == 2, "预置水和焦土")
	_expect(layer.clouds._field == null and layer.clouds.render_target_update_mode == SubViewport.UPDATE_DISABLED, "无云时不启动空中画层")
	_expect(int(_paint(bank).r) & BattleSurfaceLayer.SCORCHED != 0, "焦土标志")
	var previous := draws
	var rng := c.rng.state
	BattleSurfaceService.preview(c, [{"cell": bank, "elements": [E.FIRE]}])
	var projection := BattleTerrainRenderer3D.ground_transform(Vector2(30, 80), 1.4)
	layer.set_view(projection, false)
	await _flush()
	_expect(draws == previous and c.rng.state == rng and layer.transform == projection, "预览和移动镜头不修改地表或掷骰")
	_check_prediction(c, pool)

	c.apply_base_surface_element(pool, E.AIR)
	c.apply_advanced_surface(pool, E.STEAM)
	state.add_residue(pool, E.EARTH, 1)
	_expect(layer._dirty.size() == 1, "同帧多次写入只更新一格")
	await _flush()
	var paint := _paint(pool)
	_expect(draws == previous + 1 and int(paint.g) == E.ICE and int(paint.b) == E.STEAM, "冰面和蒸汽同格")
	_expect(layer.clouds._visible and layer.clouds._mask.get_pixelv(pool) == Color.GREEN, "蒸汽单独悬在冰面上方")
	_expect(int(paint.r) & 4 != 0 and int(paint.r) & BattleSurfaceLayer.DRY_BED != 0, "覆盖水面并保留独立的土")
	state.commit_collection(pool, "druid", state.get_collectible_entries(pool, "druid"), [E.EARTH])
	await _flush()
	_expect(int(_paint(pool).r) == BattleSurfaceLayer.DRY_BED, "汲取只移除独立元素")
	state.advance_round(4)
	await _flush()
	paint = _paint(pool)
	_expect(paint.g == 0 and int(paint.b) == 0 and int(paint.r) == BattleSurfaceLayer.DRY_BED, "到期后水域不恢复")
	_expect(not layer.clouds._visible and layer.clouds.render_target_update_mode == SubViewport.UPDATE_DISABLED, "最后一团雾到期后停止渲染")
	state.set_terrain(pool, T.NONE)
	await _flush()
	_expect(layer._slots.size() == 1 and layer._slots.get(bank) == 0 and layer._tiles[0].cell == bank, "删除后尾格补位")
	state.clear()
	await _flush()
	_expect(layer._slots.is_empty() and layer._mesh.visible_instance_count == 0, "清空无残影")

	await _check_clouds(c, pool, bank)
	await _chain(c)
	var other := _battle()
	state.create_advanced_surface(bank, E.STEAM, 1)
	await _flush()
	layer.bind(other, 2)
	await _flush()
	_expect(not layer.clouds._visible, "切换战场不带入云雾")
	state.clear_elements(bank)
	_expect(layer._dirty.is_empty() and layer._tiles.is_empty(), "下一场战斗不接收旧地图信号")
	await _check_ocean(other, pool)
	print("BATTLE_SURFACE_LAYER: ", failures, " failures")
	get_tree().quit(int(failures > 0))


func _check_clouds(c: BattleController, a: Vector2i, b: Vector2i) -> void:
	var state := c.surface_state
	var clouds := layer.clouds
	var previous := draws
	state.set_base_element(a, E.AIR)
	state.create_advanced_surface(b, E.STEAM, 1)
	state.create_advanced_surface(b, E.SANDSTORM, 1)
	await _flush()
	_expect(draws == previous + 1 and clouds._mask.get_used_rect() == Rect2i(a, Vector2i(2, 1)), "同帧只提交两格最终云雾")
	_expect(clouds._mask.get_pixelv(a) == Color.RED and clouds._mask.get_pixelv(b) == Color.BLUE, "风和沙暴相邻")
	var map := c.map_data
	var center := clouds.bounds.position + Vector2.ONE * clouds.MARGIN * map.hex_size
	_expect(is_equal_approx(center.x, map.grid_origin.x) and center.y < map.grid_origin.y, "云心抬高且不水平偏移")
	var field := clouds._field
	layer.set_view(BattleTerrainRenderer3D.ground_transform(Vector2(-45, 20), 1.75), false)
	state.clear_elements(a)
	await _flush()
	_expect(clouds._field == field and clouds._mask.get_used_rect() == Rect2i(b, Vector2i.ONE), "平移、缩放和散雾复用同一遮罩")
	_expect(clouds._sheet.size.x < clouds.size.x, "一格云雾只计算局部画面")
	_expect(clouds._mask.get_pixelv(a) == Color(0, 0, 0, 0), "局部散雾后风、蒸汽和沙暴通道全部为零")
	var speed := FolioMotion.speed
	FolioMotion.speed = 2
	FolioMotion.preferences_changed.emit()
	_expect(clouds.render_target_update_mode == SubViewport.UPDATE_ONCE, "关闭动画时仅生成一帧静态雾")
	FolioMotion.speed = speed
	FolioMotion.preferences_changed.emit()
	state.clear()
	await _flush()
	_expect(not clouds._visible, "清空地表同时移除云层")


func _check_prediction(c: BattleController, cell: Vector2i) -> void:
	var view := BattleMapView.new()
	view.controller = c
	view.surface_layer = layer
	var card := CardRegistry.get_card(CardIds.DRUID_RAIN)
	var ctx := {"choice_indices": [0]}
	var user := c.current_unit
	var first := view._surface_prediction(user, card, [cell], ctx)
	_expect(view._surface_prediction(user, card, [cell], ctx) == first, "同格反复重绘复用预测")
	ctx.choice_indices[0] = 1
	var changed := view._surface_prediction(user, card, [cell], ctx)
	_expect(changed != first, "同格更换元素重新预测")
	c.surface_state.set_base_element(cell, E.WATER)
	_expect(view._surface_prediction(user, card, [cell], ctx) != changed, "地表变化重新预测")
	view.free()


func _chain(c: BattleController) -> void:
	var center := Vector2i(3, 1)
	for cell in c.map_data.get_cells_in_range(center, 1):
		c.surface_state.set_base_element(cell, E.EARTH)
	await _flush()
	var requests: Array[Dictionary] = [{"cell": center, "elements": [E.FIRE]}]
	var preview := BattleSurfaceService.preview(c, requests)
	var previous := draws
	c.apply_base_surface_element(center, E.FIRE)
	_expect(preview.ignitions.size() == 7 and layer._dirty.size() == preview.changed.size(), "连锁传播和预览范围一致")
	for cell in preview.ignitions:
		_expect(layer._dirty.get(cell) == E.IGNITION, "爆燃脉冲未被后续铺火覆盖")
	await _flush()
	_expect(draws == previous + 1 and layer._dirty.is_empty(), "整批只绘制一次")
	for cell in preview.changed:
		_expect(int(_paint(cell).r) == 1, "每个受影响格只留最终火焰")


func _check_ocean(c: BattleController, cell: Vector2i) -> void:
	c.map_data.theme_id = &"abyss_ship"
	c.surface_state.set_terrain(cell, T.ABYSS)
	layer.bind(c, 3)
	await _flush()
	_expect(_paint(cell).r == 0.0 and layer._tiles[0].ocean, "深水保留连续海面")
	var speed := FolioMotion.speed
	FolioMotion.speed = 2
	FolioMotion.preferences_changed.emit()
	c.apply_base_surface_element(cell, E.AIR)
	await _flush()
	_expect(int(_paint(cell).g) == E.ICE and not layer._tiles[0].ocean, "海面结冰正常显示")
	_expect(_paint(cell).a == 0 and not layer.is_processing(), "关闭动画时直接画最终状态")
	FolioMotion.speed = speed
	FolioMotion.preferences_changed.emit()


func _battle() -> BattleController:
	var rows := PackedStringArray([".......", ".......", "......."])
	var c := BattleTemplateFixtures.make_controller(rows, Vector2i.ZERO, [Vector2i(6, 2)])
	c.battle_round = 1
	c.battle_objects.clear()
	return c


func _paint(cell: Vector2i) -> Color:
	if not layer._slots.has(cell):
		_expect(false, "缺少地表 " + str(cell))
		return Color()
	return layer._tiles[layer._slots[cell]].paint


func _flush() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


func _expect(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("BATTLE_SURFACE_LAYER: ", label)
