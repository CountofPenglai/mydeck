extends CardEffect
class_name PhalanxAttackEffect

## 机体故障替换循环中的对应顺位，额外施咒和收槌不占用顺位。
const CYCLE := [&"phalanx_press", &"phalanx_hammer", &"phalanx_overturn", &"phalanx_echo"]
const BROKEN := [&"phalanx_brake", &"phalanx_derail", &"phalanx_shatter", &"phalanx_crack"]
const PARTS := ["制动装置", "槌轨", "机架", "钟体"]
const PRESS := [CardIds.ENEMY_PHALANX_PRESS, CardIds.ENEMY_PHALANX_BRAKE]
const HAMMER := [CardIds.ENEMY_PHALANX_HAMMER, CardIds.ENEMY_PHALANX_DERAIL]
const BELL := [CardIds.ENEMY_PHALANX_ECHO, CardIds.ENEMY_PHALANX_CRACK]
const TOPPLE := [CardIds.ENEMY_PHALANX_OVERTURN, CardIds.ENEMY_PHALANX_SHATTER]


class Exposure extends StatusEffect:
	var axis := Vector2.ZERO
	var full := false

	func _init() -> void:
		status_id = "phalanx_exposure"
		display_name = "破绽"

	func on_turn_start(_unit: BattleUnitState, _context: Dictionary = {}) -> void:
		stacks = 0

	func modify_incoming_damage(unit: BattleUnitState, hit: DamageContext) -> void:
		if hit.source == null or hit.source.faction == unit.faction or not (hit.metadata.get("strike", false) or hit.metadata.get("attack", false)):
			return
		var map := hit.controller.map_data
		var bearing := map.cell_to_map(hit.source.cell) - map.cell_to_map(unit.cell)
		if full or absf(axis.angle_to(bearing)) <= PI / 3.0 + 0.0001:
			hit.amount *= 2


static func install(u: BattleUnitState) -> void:
	var marker := StatusEffect.new()
	marker.status_id = "phalanx_mechanism"
	marker.display_name = "每 2 个自身回合结束时，随机一个部件发生永久故障。每场最多 3 处。"
	u.add_status(marker)


static func malfunction(c: BattleController, u: BattleUnitState) -> void:
	var state := u.enemy_state.runtime_state
	if u.turn_serial not in [2, 4, 6] or state.get("fault_turn", -1) == u.turn_serial:
		return
	state.fault_turn = u.turn_serial
	var options: Array[int] = []
	for i in 4:
		if not u.has_status(String(BROKEN[i])):
			options.append(i)
	if options.size() <= 1:
		return
	var part := options[c.rng.randi_range(0, options.size() - 1)]
	var marker := StatusEffect.new()
	marker.status_id = String(BROKEN[part])
	marker.display_name = PARTS[part] + "故障"
	u.add_status(marker)
	c._emit_log("法拉克斯的%s。" % marker.display_name)


static func record(u: BattleUnitState, id: StringName) -> void:
	var slot := maxi(CYCLE.find(id), BROKEN.find(id))
	if slot >= 0:
		u.enemy_state.runtime_state.phalanx_next = (slot + 1) % 4


static func candidate(c: BattleController, u: BattleUnitState) -> EnemyDecisionNode:
	var slot := int(u.enemy_state.runtime_state.get("phalanx_next", 0))
	var id := StringName(BROKEN[slot] if u.has_status(String(BROKEN[slot])) else CYCLE[slot])
	var move := ChapterOneEnemyRules.move_for(u, id)
	var card := CardRegistry.get_card(StringName(move.action_ids[0]))
	var targets: Array = []
	var choices := c.get_opposing_units(u).filter(func(t): return t.is_deployed and t.is_alive())
	if choices.is_empty():
		return null
	if slot == 0:
		for t in choices:
			if u.cell_distance_to(t) <= 6 and c._targets_are_valid(u, card, [t], false):
				targets.append(t)
		if targets.is_empty():
			targets.append(EnemyTargetSelectionService.select(c, u, choices).cell)
	elif slot == 1:
		var thrown := card.card_id == CardIds.ENEMY_PHALANX_DERAIL
		for t in choices:
			if (thrown or u.cell_distance_to(t) <= 6) and c._targets_are_valid(u, card, [t], false) and not BattleHexLines.opponents(c, u, aimed(c.map_data, u.cell, t.cell, card.card_id).area).is_empty():
				targets.append(t)
		if targets.is_empty():
			var best := 0
			var centers := c.map_data.get_all_cells() if thrown else BattleHexGrid.neighbors(u.cell)
			for cell in centers:
				if thrown and not AttackComponentRules.can_aim(c, u, u.cell, cell, card.card_range, card.attack_mode):
					continue
				var hits := BattleHexLines.opponents(c, u, aimed(c.map_data, u.cell, cell, card.card_id).area).size()
				if hits > best:
					best = hits
					targets = [cell]
	elif slot == 2:
		var zone := overturn(c, u, card.card_id == CardIds.ENEMY_PHALANX_SHATTER)
		if zone.hits > 0:
			targets = [zone]
	elif not BattleHexLines.opponents(c, u, rings(c.map_data, u.cell)).is_empty():
		targets = [u]
	return EnemyDecisionNode.leaf(id, 1.0, {"move": move, "targets": targets}) if not targets.is_empty() else null


static func publish(c: BattleController, u: BattleUnitState, d: EnemyIntentDeclaration, targets: Array) -> void:
	if d.card_id in BELL:
		d.warning_origin = u.cell
		d.warning_cells = rings(c.map_data, u.cell)
	elif d.card_id in TOPPLE:
		var zone: Dictionary = targets[0] if not targets.is_empty() and targets[0] is Dictionary else overturn(c, u, d.card_id == CardIds.ENEMY_PHALANX_SHATTER)
		d.warning_origin = u.cell
		d.warning_axis = zone.axis
		d.warning_cells = zone.area
		d.warning_path = zone.gears
	elif not targets.is_empty() and targets[0] is Vector2i:
		# 无射程内点名者时只锁方向或投掷落点，允许中心为空。
		d.target_kind = EnemyIntentDeclaration.TargetKind.AREA
		d.warning_origin = targets[0]
		d.warning_cells = forecast_at(c, u, targets[0], d.card_id).area
	else:
		var pool := targets if not targets.is_empty() else c.get_opposing_units(u).filter(func(t): return t.is_deployed)
		var t := EnemyTargetSelectionService.select(c, u, pool) as BattleUnitState
		if t != null:
			d.target_ids = PackedInt64Array([t.unit_id])


static func rings(map: BattleMapData, center: Vector2i) -> Array[Vector2i]:
	var result := map.get_cells_in_range(center, 5)
	result.erase(center)
	return result


static func press_path(c: BattleController, u: BattleUnitState, goal: Vector2i) -> Array[Vector2i]:
	var best: Array[Vector2i] = [u.cell]
	var distance := c.map_data.get_distance(u.cell, goal)
	for cell in c.map_data.get_cells_in_range(u.cell, 3):
		var next := c.map_data.get_distance(cell, goal)
		if next == 0 or next > distance:
			continue
		var path := BattleCardPathMovement.query_path(c, u, u.cell, cell, 3)
		if not path.is_empty() and (next < distance or path.size() < best.size()):
			distance = next
			best = path
	return best


static func aimed(map: BattleMapData, origin: Vector2i, goal: Vector2i, id: StringName) -> Dictionary:
	if id == CardIds.ENEMY_PHALANX_DERAIL:
		return {"area": map.get_cells_in_range(goal, 2), "inner": map.get_cells_in_range(goal, 1)}
	var line := BattleHexLines.cells(map, origin, BattleHexGrid.direction_index(origin, goal), 6)
	var area := line.duplicate()
	if not line.is_empty():
		for cell in map.get_cells_in_range(line.back(), 2):
			if not area.has(cell):
				area.append(cell)
	return {"area": area, "inner": line}


static func forecast_at(c: BattleController, u: BattleUnitState, goal: Vector2i, id: StringName) -> Dictionary:
	if id == CardIds.ENEMY_PHALANX_PRESS:
		var end: Vector2i = press_path(c, u, goal).back()
		return {"area": BattleHexLines.sector(c, end, BattleHexGrid.direction_index(end, goal), 3)}
	if id == CardIds.ENEMY_PHALANX_BRAKE:
		return {"area": brake(c, u, goal).cells}
	return aimed(c.map_data, u.cell, goal, id)


static func forecast(c: BattleController, u: BattleUnitState, t: BattleUnitState, id: StringName) -> Dictionary:
	return forecast_at(c, u, t.cell, id)


static func brake(c: BattleController, u: BattleUnitState, goal: Vector2i) -> Dictionary:
	return BattleHexCharge.trace(c, u, BattleHexGrid.direction_index(u.cell, goal), 6, u.cell, {"base": 11, "width": 3, "push": 1})


## 一个格距按相邻格中心距计算。只有圆内或边上存在严格位于圆内的点才算覆盖。
static func disk(map: BattleMapData, origin: Vector2i, axis: Vector2) -> Array[Vector2i]:
	var radius := map.hex_size * BattleHexGrid.SQRT_THREE * 3.0
	var center := map.cell_to_map(origin) + axis * radius
	var cells: Array[Vector2i] = []
	for cell in map.get_cells_in_range(origin, 8):
		var polygon := map.get_cell_polygon(cell)
		if Geometry2D.is_point_in_polygon(center, polygon):
			cells.append(cell)
			continue
		for i in polygon.size():
			var point := Geometry2D.get_closest_point_to_segment(center, polygon[i], polygon[(i + 1) % polygon.size()])
			if point.distance_to(center) < radius - 0.001:
				cells.append(cell)
				break
	return cells


static func overturn(c: BattleController, u: BattleUnitState, broken: bool) -> Dictionary:
	var map := c.map_data
	var best := {"hits": -1}
	for t in c.get_opposing_units(u):
		if not t.is_deployed:
			continue
		var axis := (map.cell_to_map(t.cell) - map.cell_to_map(u.cell)).normalized()
		var cells := disk(map, u.cell, axis)
		var gears: Array[Vector2i] = []
		var hits := BattleHexLines.opponents(c, u, cells).size()
		if broken:
			var facing := posmod(roundi(-axis.angle() / (PI / 3.0)), 6)
			for offset in [0, 2, 4]:
				var line := BattleHexLines.cells(map, u.cell, (facing + offset) % 6, 5)
				hits += BattleHexLines.opponents(c, u, line).size()
				gears.append_array(line)
		if hits > best.hits:
			best = {"hits": hits, "axis": axis, "area": cells, "gears": gears}
	return best


static func return_lane(map: BattleMapData, origin: Vector2i, hammer: Vector2i) -> Array[Vector2i]:
	var start := map.cell_to_map(origin)
	var end := map.cell_to_map(hammer)
	var edge := (end - start).normalized().orthogonal() * map.hex_size * BattleHexGrid.SQRT_THREE * 0.5
	var lane := PackedVector2Array([start - edge, end - edge, end + edge, start + edge])
	var cells: Array[Vector2i] = []
	for cell in map.get_all_cells():
		if cell != origin and (cell == hammer or not Geometry2D.intersect_polygons(lane, map.get_cell_polygon(cell)).is_empty()):
			cells.append(cell)
	return cells


static func retrieve(c: BattleController, u: BattleUnitState) -> void:
	var runtime := u.enemy_state.runtime_state
	if not runtime.has("hammer_cell"):
		return
	var cells := return_lane(c.map_data, u.cell, runtime.hammer_cell)
	runtime.erase("hammer_cell")
	if not u.is_alive():
		return
	var card := CardRegistry.get_card(CardIds.ENEMY_PHALANX_DERAIL)
	c.resolution_runner.begin_attack_scope()
	for t in BattleHexLines.opponents(c, u, cells):
		hit(c, u, t, card, 7, 0, "回收槌头")
	c.resolution_runner.end_attack_scope()


func validates_target_geometry(_context: Dictionary = {}) -> bool:
	return true


func get_target_type_for_mode(context: Dictionary = {}, _play_mode: int = CardEnums.CardPlayMode.NORMAL, default_target_type: int = CardEnums.TargetType.NONE) -> int:
	var u := context.get("user") as BattleUnitState
	if u != null and u.enemy_state != null and u.enemy_state.intent_plan != null and not context.get("planning_move", false):
		var d := context.get("declaration", u.enemy_state.intent_plan.pending_declaration) as EnemyIntentDeclaration
		if d != null and d.target_kind == EnemyIntentDeclaration.TargetKind.AREA:
			return CardEnums.TargetType.SELF
	return default_target_type


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log: bool = true) -> bool:
	if targets.size() != 1 or not targets[0] is BattleUnitState:
		return false
	var u := context.user as BattleUnitState
	var t := targets[0] as BattleUnitState
	var id := StringName(context.card.card_id)
	if t != u and (not t.is_alive() or not t.is_deployed or t.faction == u.faction):
		return false
	if id == CardIds.ENEMY_PHALANX_DERAIL:
		var goal := t.cell
		if t == u:
			var d := context.get("declaration", u.enemy_state.intent_plan.pending_declaration) as EnemyIntentDeclaration
			if d == null:
				return false
			goal = d.warning_origin
		return AttackComponentRules.can_aim(context.controller, u, u.cell, goal, context.card.card_range, context.card.attack_mode)
	return true


func resolves_hostility_per_target() -> bool:
	return true


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var card := context.card as CardData
	var d := u.enemy_state.intent_plan.pending_declaration
	var goal: Vector2i = d.warning_origin if targets[0] == u else targets[0].cell
	match card.card_id:
		CardIds.ENEMY_PHALANX_BRAKE:
			BattleHexCharge.resolve(context, brake(c, u, goal))
		CardIds.ENEMY_PHALANX_PRESS:
			var motion := BattleCardPathMovement.execute(c, u, press_path(c, u, goal), card.card_name)
			c.enqueue_effect(func():
				if motion.reached and u.is_alive():
					var cells := BattleHexLines.sector(c, u.cell, BattleHexGrid.direction_index(u.cell, goal), 3)
					strike_area(context, cells, 9, 2), [], 0, "压舷挥击", context)
		CardIds.ENEMY_PHALANX_HAMMER, CardIds.ENEMY_PHALANX_DERAIL:
			var zone := aimed(c.map_data, u.cell, goal, card.card_id)
			var thrown := card.card_id == CardIds.ENEMY_PHALANX_DERAIL
			if thrown:
				u.enemy_state.runtime_state.hammer_cell = goal
			strike_area(context, zone.area, 8 if thrown else 9, 0, zone.inner, 13 if thrown else 16, 2 if thrown else 4)
		CardIds.ENEMY_PHALANX_OVERTURN, CardIds.ENEMY_PHALANX_SHATTER:
			var broken := card.card_id == CardIds.ENEMY_PHALANX_SHATTER
			strike_area(context, d.warning_cells, 11 if broken else 14, 2)
			if broken:
				strike_area(context, d.warning_path, 5, 0)
			var weak := Exposure.new()
			weak.full = broken
			weak.axis = d.warning_axis
			u.add_status(weak)
		CardIds.ENEMY_PHALANX_ECHO, CardIds.ENEMY_PHALANX_CRACK:
			var broken := card.card_id == CardIds.ENEMY_PHALANX_CRACK
			var inner := c.map_data.get_cells_in_range(d.warning_origin, 2 if broken else 1)
			strike_area(context, d.warning_cells, 4 if broken else 13, 0, inner, 15 if broken else 6, 0 if broken else 2)
			if broken:
				for t in BattleHexLines.opponents(c, u, d.warning_cells):
					c.enqueue_effect(c.force_move_away, [t, d.warning_origin, 2, u], 0, "钟体破裂击退", context)


static func strike_area(context: Dictionary, cells: Array[Vector2i], base: int, stun: int, inner: Array[Vector2i] = [], direct := 0, direct_stun := 0) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var card := context.card as CardData
	c.resolution_runner.begin_attack_scope()
	for t in c.units:
		if t == u or (t.faction == u.faction and card.card_id != CardIds.ENEMY_PHALANX_HAMMER) or not t.is_alive() or not t.is_deployed:
			continue
		var occupied := t.get_occupied_cells()
		if not occupied.any(func(cell): return cells.has(cell)):
			continue
		var on_line := occupied.any(func(cell): return inner.has(cell))
		hit(c, u, t, card, direct if on_line else base, direct_stun if on_line else stun, card.card_name, card.card_id == CardIds.ENEMY_PHALANX_DERAIL)
	c.resolution_runner.end_attack_scope()


static func hit(c: BattleController, u: BattleUnitState, t: BattleUnitState, card: CardData, base: int, stun: int, label: String, thrown := false) -> void:
	var bonus := u.get_damage_bonus({"controller": c, "card": card, "target": t, "resolved_damage_type": CardEnums.DamageType.STRENGTH})
	var metadata := {"source_card": card, "attack": true}
	c.apply_damage(u, t, base + bonus, label, AttackComponentRules.thrown_attack_metadata(metadata) if thrown else metadata)
	if stun > 0 and t.is_alive() and not c.is_hostile_action_cancelled(u, t):
		var counter := StunStatus.new()
		counter.stacks = stun
		t.add_status(counter)
