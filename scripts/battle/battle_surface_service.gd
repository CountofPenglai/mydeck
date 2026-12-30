extends RefCounted
class_name BattleSurfaceService

## 按波次推进地表变化。同一次行动的独立投弹共用起爆格、受害者和最终伤害档位。
const E := BattleSurfaceState.Element
const BLOCK_IGNITION_BY_SOLIDS := true
const LARGE_CHAIN := 7
const MASSIVE_CHAIN := 19

class Batch:
	var ignitions := {}
	var blazes := {}
	var victims := {}
	var objects := {}
	# 有序集合。多片扇区重合时按首次触及顺序预览，每次登记均无需线性查找。
	var changed: Dictionary[Vector2i, bool] = {}
	var reactions: Array[int] = []
	var pending_fire: Array[BattleUnitState] = []
	var choose_direction := false

	func ignition_damage() -> int:
		return 8 if ignitions.size() >= MASSIVE_CHAIN else 6 if ignitions.size() >= LARGE_CHAIN else 4


## 只在一次同步传播中复用占格。按 get_unit_at_cell 的顺序保留先占格者及装备扩展格。
## 桶爆、物件破坏或即时施加效果后，下一次查询重新读取实际站位。
class WaveOccupants:
	var _units: Dictionary[Vector2i, BattleUnitState] = {}
	var valid := false

	func at(c: BattleController, cell: Vector2i) -> BattleUnitState:
		if not valid:
			_units.clear()
			for unit in c.units:
				if unit.is_deployed and unit.is_alive():
					for point in unit.get_occupied_cells():
						if not _units.has(point):
							_units[point] = unit
			valid = true
		return _units.get(cell)


static func apply(c: BattleController, cell: Vector2i, elements: Array, context: Dictionary) -> int:
	if c.map_data == null or not c.map_data.is_valid_cell(cell) or elements.is_empty():
		return E.NONE
	for value in elements:
		if not BattleSurfaceState.BASE_ELEMENTS.has(value):
			push_error("无效基础元素 %s，位置 %s" % [value, cell])
			return E.NONE
	# 桶爆是独立来源，先结清它自己的爆燃，再让撞桶者继续剩余位移。
	var root := c.resolution_runner.get_action_root()
	if context.has("barrel_id") and context.has("surface_batch"):
		root = null
	var key := "surface:%s" % context.get("barrel_id", "action")
	var batch := context.get("surface_batch") as Batch
	if batch == null:
		batch = Batch.new()
	if root != null:
		if not root.surface_batches.has(key):
			root.surface_batches[key] = batch
		batch = root.surface_batches[key]
	var result := _propagate(c, c.surface_state, batch, cell, elements, context, true)
	if not batch.ignitions.is_empty() or not batch.pending_fire.is_empty():
		if root == null and not context.has("surface_batch"):
			_settle_ignition(c, batch)
		elif root != null:
			root.collect_completion(key, _settle_ignition.bind(c, batch))
	c.state_changed.emit()
	return result


## 同一批铺火包含多格。普通生成与爆燃互斥，以整批受害者判定。
static func apply_fire_area(c: BattleController, cells: Array[Vector2i], context: Dictionary) -> void:
	var batch := Batch.new()
	var payload := context.merged({"volley": true, "surface_batch": batch}, true)
	for cell in cells:
		apply(c, cell, [E.FIRE], payload)
	if context.has("barrel_id") or c.resolution_runner.get_action_root() == null:
		_settle_ignition(c, batch)


## 只读副本沿用相同传播顺序，容纳同一行动依次投放的多个中心。
static func preview(c: BattleController, applications: Array[Dictionary]) -> Batch:
	var batch := Batch.new()
	var surfaces := c.surface_state.preview_copy()
	for request in applications:
		_propagate(c, surfaces, batch, request.cell, request.elements, request, false)
	return batch


## 出牌前在临时地表逐次投放，与正式结算共用传播、方向与爆燃计数。
## 按相同格序模拟一轮铺设。组合效果可用副本读取下一段伤害发生时的地表。
static func preview_wave(c: BattleController, surfaces: BattleSurfaceState, batch: Batch,
		cells: Array[Vector2i], element: int, request: Dictionary) -> void:
	for point in cells:
		_propagate(c, surfaces, batch, point, [element], request, false)


static func preview_card(c: BattleController, user: BattleUnitState, card: CardData, targets: Array, context: Dictionary) -> Batch:
	var batch := Batch.new()
	if user == null or card == null:
		return batch
	var state := user.get_card_runtime_state(card, false)
	var infused: bool = state.has("adventure_element_infusion") and not state.get("adventure_element_infusion_used", false)
	var invocation := card.effect is DruidElementInvocationCardEffect and context.has("selected_element")
	var bottle := card.effect is RangerExoticBottleCardEffect and not targets.is_empty() and targets[0] is Vector2i
	var breath := card.effect is FlameBreathEffect and not targets.is_empty() and targets[0] is Vector2i
	var zone := (card.effect is CallWindEffect or card.effect is WeaponZoneEffect) and not targets.is_empty() and targets[0] is Vector2i
	var rain := card.effect is DruidRainEffect and not targets.is_empty() and targets[0] is Vector2i
	if not (invocation or bottle or breath or infused or zone or rain):
		return batch
	var surfaces := c.surface_state.preview_copy()
	var request := {"source": user, "source_cell": user.cell, "surface_direction": context.get("surface_direction", -1)}
	if rain:
		var data := context.merged({"controller": c, "user": user, "card": card})
		var effect := card.effect as DruidRainEffect
		var cells := effect.preview_affected_cells(data, targets[0])
		for element in effect.elements(data):
			preview_wave(c, surfaces, batch, cells, element, request)
	elif zone:
		var data := context.merged({"controller": c, "user": user, "card": card})
		var element := E.AIR if card.effect is CallWindEffect else (card.effect as WeaponZoneEffect).surface_element(data)
		if element != E.NONE:
			preview_wave(c, surfaces, batch, card.effect.preview_affected_cells(data, targets[0]), element, request)
	elif invocation:
		var data := context.merged({"controller": c, "user": user, "card": card})
		var effect := card.effect as DruidElementInvocationCardEffect
		if effect._wants(data, 0):
			var cells := effect._cells(data, targets)
			if data.get("preplay_cell_pending", false) and not targets.is_empty() and not cells.has(targets[0]):
				cells = cells + [targets[0]]
			for point in cells:
				if point is Vector2i:
					_propagate(c, surfaces, batch, point, [data.selected_element], request, false)
	elif bottle and not context.get("bottle_payload", []).is_empty():
		var center: Vector2i = targets[0]
		for value in context.bottle_payload:
			_propagate(c, surfaces, batch, center, [value], request, false)
		var final := surfaces.get_element(center)
		for point in BattleHexGrid.neighbors(center):
			if not c.map_data.is_valid_cell(point):
				continue
			if BattleSurfaceState.BASE_ELEMENTS.has(final):
				_propagate(c, surfaces, batch, point, [final], {"source_cell": center}, false)
			elif BattleSurfaceState.ADVANCED_ELEMENTS.has(final):
				surfaces.create_advanced_surface(point, final, c.battle_round)
				batch.changed[point] = true
	elif breath:
		var data := context.merged({"controller": c, "user": user, "card": card})
		request.direction = BattleHexGrid.direction_index(user.cell, targets[0])
		for point in card.effect.preview_affected_cells(data, targets[0]):
			_propagate(c, surfaces, batch, point, [E.FIRE], request, false)
	if infused:
		var cell := c._resolve_card_primary_cell(user, targets)
		_propagate(c, surfaces, batch, cell, [state.adventure_element_infusion], request, false)
	return batch


static func _propagate(c: BattleController, surfaces: BattleSurfaceState, batch: Batch,
		cell: Vector2i, elements: Array, context: Dictionary, execute: bool) -> int:
	var source := context.get("source", c.current_unit) as BattleUnitState
	var origin: Vector2i = context.get("source_cell", source.cell if source != null else cell)
	var direction := int(context.get("direction", context.get("surface_direction", -1) if origin == cell else -1))
	var wave := [{ "cell": cell, "elements": elements, "origin": origin, "direction": direction }]
	var pending_start := batch.pending_fire.size()
	var result := int(elements[0])
	var first := true
	var occupants := WaveOccupants.new()
	while not wave.is_empty():
		var next_wave := {}
		for request: Dictionary in wave:
			var point: Vector2i = request.cell
			if not c.map_data.is_valid_cell(point):
				continue
			var before: Array[int] = []
			if execute:
				before = surfaces.get_reaction_elements(point)
				if (request.elements as Array).has(E.FIRE) and _touch_fire(c, point, source, request.origin):
					occupants.valid = false
			var reactions: Array = surfaces.apply_base_elements(point, request.elements, c.battle_round).reactions
			if first and not reactions.is_empty():
				result = int(reactions.front())
			first = false
			batch.changed[point] = true
			for reaction: int in reactions:
				batch.reactions.append(reaction)
				match reaction:
					E.IGNITION:
						if batch.ignitions.has(point):
							continue
						batch.ignitions[point] = true
						if execute:
							c.surface_reaction_presented.emit(point, reaction)
						for hit in c.map_data.get_cells_in_range(point, 1):
							# 半径一只返回相邻地板，路径中间没有格子，也不需要再次投射。
							var obj := c.get_battle_object_at_cell(hit)
							if BLOCK_IGNITION_BY_SOLIDS and hit != point and _blocks_fire(obj):
								continue
							var victim := occupants.at(c, hit)
							if victim != null:
								batch.victims[victim] = true
							if obj != null and obj.can_be_damaged():
								batch.objects[obj] = true
							if hit != point:
								_queue_fire(next_wave, hit, point)
					E.BLAZE:
						if batch.blazes.has(point):
							continue
						batch.blazes[point] = true
						if execute:
							c.surface_reaction_presented.emit(point, reaction)
						var heading := int(request.direction)
						if heading < 0:
							heading = BattleHexGrid.direction_index(request.origin, point)
						if heading < 0 and not execute:
							batch.choose_direction = true
							continue
						for hit in blaze_cells(c, point, maxi(0, heading)):
							_queue_fire(next_wave, hit, point)
					E.STEAM, E.SANDSTORM:
						for hit in c.map_data.get_cells_in_range(point, 1):
							if hit != point:
								surfaces.create_advanced_surface(hit, reaction, c.battle_round)
							batch.changed[hit] = true
							if execute and reaction == E.SANDSTORM:
								_creation(c, hit, reaction, context, null, occupants)
					_:
						if execute:
							_creation(c, point, reaction, context, null, occupants)
			if execute:
				for element in surfaces.get_reaction_elements(point):
					if not before.has(element):
						_creation(c, point, element, context, batch, occupants)
		wave = next_wave.values()
	# 整个扇区传播后再排除被爆燃波及的单位。多发投弹留待最后一枚结束。
	if execute and not context.get("volley", false):
		_settle_fire(c, batch, pending_start, context)
	return result


static func _queue_fire(wave: Dictionary, point: Vector2i, origin: Vector2i) -> void:
	if not wave.has(point):
		wave[point] = {"cell": point, "elements": [E.FIRE], "origin": origin, "direction": -1}


static func _blocks_fire(obj: BattleObjectState) -> bool:
	return obj != null and obj.blocks_movement() and not obj.can_be_damaged()


static func _blocked(c: BattleController, center: Vector2i, target: Vector2i) -> bool:
	for point in BattleHexGrid.line(center, target):
		if point == center:
			continue
		if c.map_data.blocks_static_sight(point) or _blocks_fire(c.get_battle_object_at_cell(point)):
			return true
	return false


## 六边形的 120° 扇区包含两条边界。逐格投射以免某一侧障碍拦住整片区域。
static func blaze_cells(c: BattleController, origin: Vector2i, direction: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if direction < 0 or direction >= 6:
		return result
	var axis := BattleHexGrid.AXIAL_DIRECTIONS[direction]
	var center := BattleHexGrid.offset_to_axial(origin)
	for cell in c.map_data.get_cells_in_range(origin, 2):
		var delta := BattleHexGrid.offset_to_axial(cell) - center
		var dot2 := 2 * (delta.x * axis.x + delta.y * axis.y) + delta.x * axis.y + delta.y * axis.x
		if cell != origin and dot2 >= BattleHexGrid.distance(origin, cell) and not _blocked(c, origin, cell):
			result.append(cell)
	return result


static func _settle_fire(c: BattleController, batch: Batch, offset: int, context: Dictionary) -> void:
	for index in range(offset, batch.pending_fire.size()):
		var target := batch.pending_fire[index]
		if not batch.victims.has(target):
			c.druid_element_rules.apply_creation(target, E.FIRE, context)
	batch.pending_fire.resize(offset)


static func _settle_ignition(c: BattleController, batch: Batch) -> void:
	_settle_fire(c, batch, 0, {})
	var damage := batch.ignition_damage()
	for unit: BattleUnitState in batch.victims:
		if unit.can_receive_pending_effects() and not c.druid_element_rules.is_surface_protected(unit):
			c.apply_environment_damage(unit, damage, "爆燃", {"explosion": true, "damage_kind": CardEnums.DamageKind.FIRE, "surface_origin": true})
	for obj: BattleObjectState in batch.objects:
		if obj.can_be_damaged():
			c.apply_object_damage(null, obj, damage, "爆燃", {"environmental": true, "explosion": true, "damage_kind": CardEnums.DamageKind.FIRE})


static func _touch_fire(c: BattleController, point: Vector2i, source: BattleUnitState, origin: Vector2i) -> bool:
	var obj := c.get_battle_object_at_cell(point)
	if obj != null and obj.definition.kind == BattleObjectDefinition.Kind.EXPLOSIVE_BARREL:
		c.apply_object_damage(source, obj, obj.current_health, "点燃", {"environmental": true, "source_cell": origin})
		return true
	return false


static func _creation(c: BattleController, point: Vector2i, element: int, context: Dictionary,
		batch: Batch = null, occupants: WaveOccupants = null) -> void:
	var unit := occupants.at(c, point) if occupants != null else c.get_unit_at_cell(point)
	if element == E.FIRE and unit != null and batch != null:
		batch.pending_fire.append(unit)
	elif unit != null:
		c.druid_element_rules.apply_creation(unit, element, context)
		if occupants != null:
			occupants.valid = false
	var obj := c.get_battle_object_at_cell(point)
	if obj != null and obj.can_be_damaged() and element in [E.FIRE, E.LAVA]:
		c.apply_object_damage(null, obj, 2 if element == E.FIRE else 3, "地表生成", {"environmental": true})
		if occupants != null:
			occupants.valid = false


static func entry(c: BattleController, unit: BattleUnitState, cell: Vector2i) -> void:
	if unit == null or not unit.is_alive():
		return
	var s := c.surface_state
	if s.get_air_effect(cell) == E.SANDSTORM:
		c.druid_element_rules.apply_creation(unit, E.SANDSTORM, {})
	if s.has_base(cell, E.FIRE):
		c.druid_element_rules.apply_creation(unit, E.FIRE, {})
	if s.get_ground_effect(cell) == E.POISON_BOG:
		c.druid_element_rules.apply_creation(unit, E.POISON_BOG, {})
	_lava(c, unit, cell)


static func _lava(c: BattleController, unit: BattleUnitState, cell: Vector2i) -> void:
	if not unit.is_flying() and c.surface_state.is_terrain_effective(cell, BattleSurfaceState.Terrain.MAGMA_FISSURE):
		c.apply_environment_damage(unit, 3, "岩浆裂隙", {"damage_kind": CardEnums.DamageKind.FIRE})
	if c.surface_state.get_ground_effect(cell) == E.LAVA:
		c.druid_element_rules.apply_creation(unit, E.LAVA, {})


static func start_turn(c: BattleController, unit: BattleUnitState) -> void:
	if unit != null and unit.can_receive_pending_effects():
		_lava(c, unit, unit.cell)
		if c.surface_state.has_base(unit.cell, E.EARTH):
			c.druid_element_rules.apply_creation(unit, E.EARTH, {})


static func end_turn(c: BattleController, unit: BattleUnitState) -> void:
	if unit.is_deployed and c.surface_state.has_base(unit.cell, E.FIRE):
		c.druid_element_rules.apply_creation(unit, E.FIRE, {})


static func end_round(c: BattleController) -> void:
	for obj: BattleObjectState in c.battle_objects.duplicate():
		if obj != null and obj.can_be_damaged() and c.surface_state.has_base(obj.cell, E.FIRE):
			c.apply_object_damage(null, obj, 2, "轮末火焰", {"environmental": true})


static func start_round(c: BattleController) -> void:
	c.surface_state.advance_round(c.battle_round)
