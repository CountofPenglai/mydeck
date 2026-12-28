extends CardEffect
class_name PhalanxAttackEffect

## 机体故障替换循环中的对应顺位，额外施咒和收槌不占用顺位。
const CYCLE := [&"phalanx_press", &"phalanx_hammer", &"phalanx_overturn", &"phalanx_echo"]
const BROKEN := [&"phalanx_brake", &"phalanx_derail", &"phalanx_shatter", &"phalanx_crack"]
const PARTS := ["制动装置", "槌轨", "机架", "钟体"]
const PRESS := [CardIds.ENEMY_PHALANX_PRESS, CardIds.ENEMY_PHALANX_BRAKE]
const HAMMER := [CardIds.ENEMY_PHALANX_HAMMER, CardIds.ENEMY_PHALANX_DERAIL]
const BELL := [CardIds.ENEMY_PHALANX_ECHO, CardIds.ENEMY_PHALANX_CRACK]
const PRESS_STEPS := 3
const PRESS_RADIUS := 3
const BRAKE_CENTER := 11
const BRAKE_SIDE := 8
const HAMMER_REACH := 6
const HAMMER_CENTER_DAMAGE := 16
const HAMMER_ARM_DAMAGE := 9
const BELL_RADIUS := 5
const SHATTER_RADIUS := 5
const SHATTER_PIECES := 8
const SHATTER_INNER_DAMAGE := 11
const SHATTER_PIECE_DAMAGE := 5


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
	if slot in [0, 1]:
		targets = _aim_targets(c, u, card, choices)
	elif card.card_id == CardIds.ENEMY_PHALANX_OVERTURN:
		var zone := overturn(c, u)
		if zone.hits > 0:
			targets = [zone]
	else:
		# 散架只检查潜在覆盖范围。正式声明前不抽落点，也不为命中玩家重抽。
		var radius := SHATTER_RADIUS if card.card_id == CardIds.ENEMY_PHALANX_SHATTER else BELL_RADIUS
		if not BattleHexLines.opponents(c, u, rings(c.map_data, u.cell, radius)).is_empty():
			targets = [u]
	return EnemyDecisionNode.leaf(id, 1.0, {"move": move, "targets": targets}) if not targets.is_empty() else null


## 先排除确实打不到的点名对象，剩余候选仍按通常仇恨规则选。锁人后不再换人。
static func _aim_targets(c: BattleController, u: BattleUnitState, card: CardData, choices: Array) -> Array:
	var targets := []
	var id := card.card_id
	var thrown := id == CardIds.ENEMY_PHALANX_DERAIL
	for t in choices:
		if not thrown and u.cell_distance_to(t) > card.card_range:
			continue
		if not c._targets_are_valid(u, card, [t], false):
			continue
		var area: Array[Vector2i] = forecast(c, u, t, id).area
		if t.get_occupied_cells().any(func(cell): return area.has(cell)):
			targets.append(t)
	if not targets.is_empty():
		return targets
	if id in PRESS:
		var reference := EnemyTargetSelectionService.select(c, u, choices) as BattleUnitState
		return [reference.cell] if reference != null else []
	# 无法点名时才锁定地格。允许用槌头外圈命中最远距离以外的目标。
	var best := 0
	var centers := c.map_data.get_all_cells() if thrown else rings(c.map_data, u.cell, HAMMER_REACH)
	for cell in centers:
		if thrown and not AttackComponentRules.can_aim(c, u, u.cell, cell, card.card_range, card.attack_mode):
			continue
		var zone := aimed(c.map_data, u.cell, cell, id)
		if not thrown and not zone.inner.has(cell):
			continue
		var hits := BattleHexLines.opponents(c, u, zone.area).size()
		if hits > best:
			best = hits
			targets = [cell]
	return targets


static func publish(c: BattleController, u: BattleUnitState, d: EnemyIntentDeclaration, targets: Array) -> void:
	if targets.is_empty() and (d.card_id in PRESS or d.card_id in HAMMER):
		# 潜行解除时才公开，使用此刻的站位复算可命中的点名对象。
		var choices := c.get_opposing_units(u).filter(func(t): return t.is_deployed and t.is_alive())
		targets = _aim_targets(c, u, CardRegistry.get_card(d.card_id), choices)
	if d.card_id in BELL:
		d.warning_origin = u.cell
		d.warning_cells = rings(c.map_data, u.cell, BELL_RADIUS)
	elif d.card_id == CardIds.ENEMY_PHALANX_SHATTER:
		d.warning_origin = u.cell
		d.warning_cells = _shatter_cells(c.map_data, u.cell, c.rng)
	elif d.card_id == CardIds.ENEMY_PHALANX_OVERTURN:
		var zone: Dictionary = targets[0] if not targets.is_empty() and targets[0] is Dictionary else overturn(c, u)
		d.warning_origin = u.cell
		d.warning_axis = zone.axis
		d.warning_cells = zone.area
	elif not targets.is_empty() and targets[0] is Vector2i:
		# 无射程内点名者时只锁方向或投掷落点，允许中心为空。
		d.target_kind = EnemyIntentDeclaration.TargetKind.AREA
		d.warning_origin = targets[0]
		var zone := forecast_at(c, u, targets[0], d.card_id)
		d.warning_cells = zone.area
		if d.card_id == CardIds.ENEMY_PHALANX_PRESS:
			# 没有点名时，红区和扇形顶点一起锁定。执行时只重验到达顶点的路径。
			d.warning_origin = zone.path.back()
		elif d.card_id == CardIds.ENEMY_PHALANX_BRAKE:
			d.warning_path = zone.inner
	else:
		var t := EnemyTargetSelectionService.select(c, u, targets) as BattleUnitState
		if t != null:
			d.target_ids = PackedInt64Array([t.unit_id])


static func rings(map: BattleMapData, center: Vector2i, radius: int) -> Array[Vector2i]:
	var result := map.get_cells_in_range(center, radius)
	result.erase(center)
	return result


## 内圈必定覆盖，外圈按有效地格无放回抽样。预警与结算共用这一份格子。
static func _shatter_cells(map: BattleMapData, center: Vector2i, rng: RandomNumberGenerator) -> Array[Vector2i]:
	var cells := rings(map, center, 1)
	var outer := rings(map, center, SHATTER_RADIUS).filter(func(cell): return not cells.has(cell))
	for i in mini(SHATTER_PIECES, outer.size()):
		cells.append(outer.pop_at(rng.randi_range(0, outer.size() - 1)))
	return cells


static func press_path(c: BattleController, u: BattleUnitState, goal: Vector2i) -> Array[Vector2i]:
	var best: Array[Vector2i] = [u.cell]
	var distance := c.map_data.get_distance(u.cell, goal)
	var can_hit := distance <= PRESS_RADIUS and BattleHexLines.clear_ray(c.map_data, u.cell, goal)
	for cell in c.map_data.get_cells_in_range(u.cell, PRESS_STEPS):
		var next := c.map_data.get_distance(cell, goal)
		if next == 0 or cell == u.cell:
			continue
		# 先选挥击能触及目标的落点，再比较距离和移动步数，避免贴墙挥空。
		var visible := next <= PRESS_RADIUS and BattleHexLines.clear_ray(c.map_data, cell, goal)
		if (can_hit and not visible) or (visible == can_hit and next > distance):
			continue
		var path := BattleCardPathMovement.query_path(c, u, u.cell, cell, PRESS_STEPS)
		if not path.is_empty() and (visible != can_hit or next < distance or path.size() < best.size()):
			distance = next
			can_hit = visible
			best = path
	return best


static func aimed(map: BattleMapData, origin: Vector2i, goal: Vector2i, id: StringName) -> Dictionary:
	if id == CardIds.ENEMY_PHALANX_DERAIL:
		return {"area": map.get_cells_in_range(goal, 2), "inner": map.get_cells_in_range(goal, 1)}
	var arm := BattleHexLines.toward(map, origin, goal, HAMMER_REACH)
	var center: Array[Vector2i] = []
	if not arm.is_empty():
		var impact: Vector2i = arm.back()
		center.append(impact)
		for cell in map.get_cells_in_range(impact, 1):
			if cell != origin and not arm.has(cell):
				arm.append(cell)
	return {"area": arm, "inner": center}


## 红区承诺了槌臂路径和落点。点名则按出手时的双方位置实时瞄准。
static func hammer_zone(c: BattleController, u: BattleUnitState, d: EnemyIntentDeclaration, goal: Vector2i) -> Dictionary:
	if d.target_kind == EnemyIntentDeclaration.TargetKind.AREA:
		var radius := 1 if d.card_id == CardIds.ENEMY_PHALANX_DERAIL else 0
		return {"area": d.warning_cells, "inner": c.map_data.get_cells_in_range(d.warning_origin, radius)}
	return aimed(c.map_data, u.cell, goal, d.card_id)


static func forecast_at(c: BattleController, u: BattleUnitState, goal: Vector2i, id: StringName) -> Dictionary:
	if id == CardIds.ENEMY_PHALANX_PRESS:
		var path := press_path(c, u, goal)
		return {"path": path, "area": BattleHexLines.sector_toward(c.map_data, path.back(), goal, PRESS_RADIUS)}
	if id == CardIds.ENEMY_PHALANX_BRAKE:
		var line := brake(c, u, goal)
		return {"area": line.cells, "inner": BattleHexCharge.center_hits(line)}
	return aimed(c.map_data, u.cell, goal, id)


static func forecast(c: BattleController, u: BattleUnitState, t: BattleUnitState, id: StringName) -> Dictionary:
	return forecast_at(c, u, t.cell, id)


static func brake(c: BattleController, u: BattleUnitState, goal: Vector2i) -> Dictionary:
	return BattleHexCharge.aim(c, u, goal, 6, u.cell, {"base": BRAKE_SIDE, "center_base": BRAKE_CENTER, "width": 3, "push": 1, "piercing": true, "ignore_terrain": true})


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


static func overturn(c: BattleController, u: BattleUnitState) -> Dictionary:
	var map := c.map_data
	var best := {"hits": -1}
	for t in c.get_opposing_units(u):
		if not t.is_deployed:
			continue
		var axis := (map.cell_to_map(t.cell) - map.cell_to_map(u.cell)).normalized()
		var cells := disk(map, u.cell, axis)
		var hits := BattleHexLines.opponents(c, u, cells).size()
		if hits > best.hits:
			best = {"hits": hits, "axis": axis, "area": cells}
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
			var motion: Dictionary
			if d.target_kind == EnemyIntentDeclaration.TargetKind.AREA:
				motion = BattleCardPathMovement.move_to_committed_cell(c, u, d.warning_origin, PRESS_STEPS, card.card_name)
			else:
				# 蓝区跟踪到起手为止。逐格突进时不能从中间格重新预演一次完整突进。
				var zone := forecast_at(c, u, goal, card.card_id)
				d.warning_origin = zone.path.back()
				d.warning_cells = zone.area
				motion = BattleCardPathMovement.execute(c, u, zone.path, card.card_name)
			c.enqueue_effect(func():
				if motion.reached and u.is_alive() and u.cell == d.warning_origin:
					strike_area(context, d.warning_cells, 9, 2), [], 0, "压舷挥击", context)
		CardIds.ENEMY_PHALANX_HAMMER, CardIds.ENEMY_PHALANX_DERAIL:
			var zone := hammer_zone(c, u, d, goal)
			if card.card_id == CardIds.ENEMY_PHALANX_DERAIL:
				u.enemy_state.runtime_state.hammer_cell = goal
				strike_area(context, zone.area, 8, 0, zone.inner, 13, 2)
			else:
				strike_area(context, zone.area, HAMMER_ARM_DAMAGE, 0, zone.inner, HAMMER_CENTER_DAMAGE, 4)
		CardIds.ENEMY_PHALANX_OVERTURN, CardIds.ENEMY_PHALANX_SHATTER:
			var broken := card.card_id == CardIds.ENEMY_PHALANX_SHATTER
			if broken:
				var inner := rings(c.map_data, d.warning_origin, 1)
				strike_area(context, d.warning_cells, SHATTER_PIECE_DAMAGE, 0, inner, SHATTER_INNER_DAMAGE, 2)
			else:
				strike_area(context, d.warning_cells, 14, 2)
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
