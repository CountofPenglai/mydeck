extends RefCounted
class_name EnemyTargetSelectionService

# 在调用方提供的合法候选中，按仇恨、距离和条件倾向选敌对目标；支持角色及敌方陷阱。
# 不负责射程／卡牌合法性过滤，也不以目标评分重写已声明的招式。

static func is_hostile(unit: BattleUnitState, target: Variant) -> bool:
	if target is BattleUnitState:
		return target.is_alive() and target.faction != unit.faction
	if target is BattleObjectState:
		return BattleMinionRules.is_hostile_object(target, unit.faction)
	return false


static func score(controller: BattleController, unit: BattleUnitState, target: Variant, origin: Vector2i = BattleHexGrid.INVALID_CELL) -> float:
	var source := unit.cell if origin == BattleHexGrid.INVALID_CELL else origin
	return 20.0 * target.get_threat_level() - 2.0 * controller.map_data.get_distance(source, target.cell) \
		+ EnemyTendencyRules.target_modifier(unit, target)


static func precedes(controller: BattleController, unit: BattleUnitState, a: Variant, b: Variant, a_origin: Vector2i = BattleHexGrid.INVALID_CELL, b_origin: Vector2i = BattleHexGrid.INVALID_CELL) -> bool:
	var a_source := unit.cell if a_origin == BattleHexGrid.INVALID_CELL else a_origin
	var b_source := unit.cell if b_origin == BattleHexGrid.INVALID_CELL else b_origin
	var a_score := score(controller, unit, a, a_source)
	var b_score := score(controller, unit, b, b_source)
	if not is_equal_approx(a_score, b_score):
		return a_score > b_score
	if a.get_threat_level() != b.get_threat_level():
		return a.get_threat_level() > b.get_threat_level()
	var ad := controller.map_data.get_distance(a_source, a.cell)
	var bd := controller.map_data.get_distance(b_source, b.cell)
	if ad != bd:
		return ad < bd
	# Stable namespaces prevent unit/object IDs colliding.
	if (a is BattleUnitState) != (b is BattleUnitState):
		return a is BattleUnitState
	return a.unit_id < b.unit_id if a is BattleUnitState else a.object_id < b.object_id


static func select(controller: BattleController, unit: BattleUnitState, legal_targets: Array) -> Variant:
	# 合法目标即使总分为负也可入选；这里不同于意图候选的“零权重不可选”规则。
	var best: Variant = null
	for target in legal_targets:
		if is_hostile(unit, target) and (best == null or precedes(controller, unit, target, best)):
			best = target
	return best


## 显示通用仇恨，不读取当前招式或其锁定对象。只估算能否触及，不为单位预先选择走位路径。
static func first_threat(c: BattleController, u: BattleUnitState) -> Variant:
	if c == null or u == null or not u.is_alive() or u.enemy_state == null:
		return null
	var current := c.current_unit == u
	var ap := u.current_ap if current else u.get_max_ap(c.config)
	var steps := 0
	if u.can_start_voluntary_movement():
		steps = maxi(0, ap - 2) * u.get_move_distance_per_ap(c.config, 0, not current) + int(not current or u.first_step_available)
		var limit := u.enemy_state.enemy_data.voluntary_step_limit
		if limit >= 0:
			steps = mini(steps, maxi(0, limit - (u.voluntary_steps if current else 0)))
	var reach := u.get_attack_range()
	var ranged := EnemyTendencyRules.distance_style(u) == &"ranged"
	var candidates: Array = []
	var close: Array = []
	for target in c.get_hostile_target_candidates(u):
		if target is BattleUnitState and (not target.is_deployed or c.is_unit_concealed(target)):
			continue
		candidates.append(target)
		var distance := c.map_data.get_distance(u.cell, target.cell)
		if distance > steps + reach:
			continue
		if ranged and steps == 0 and not c.targeting.has_line_of_sight(u.cell, target.cell):
			continue
		close.append(target)
	return select(c, u, candidates if close.is_empty() else close)


static func select_action(controller: BattleController, unit: BattleUnitState, actions: Array[EnemyIntentAction]) -> EnemyIntentAction:
	# 先为每张实体牌选敌对目标，再比较卡牌收益；友方／自身行动保留原有收益评分。
	var per_card: Dictionary = {}
	var candidates: Array[EnemyIntentAction] = []
	for action in actions:
		if action.targets.size() != 1 or not is_hostile(unit, action.targets[0]):
			candidates.append(action)
			continue
		var key := action.card.get_instance_id() if action.card != null else -1
		var old := per_card.get(key) as EnemyIntentAction
		# 移动预演必须从行动的假想起点计算牵引终点及距离；执行候选才使用真实位置。
		var origin := action.evaluation_origin if action.evaluation_origin != BattleHexGrid.INVALID_CELL else unit.cell
		var old_origin := old.evaluation_origin if old != null and old.evaluation_origin != BattleHexGrid.INVALID_CELL else unit.cell
		var coordination := SunkenHuntCoordination.action_score(controller, unit, action, origin)
		var old_coordination := SunkenHuntCoordination.action_score(controller, unit, old, old_origin) if old != null else -INF
		if old == null or coordination > old_coordination or (coordination == old_coordination and (precedes(controller, unit, action.targets[0], old.targets[0], origin, old_origin) or (action.targets[0] == old.targets[0] and action.score > old.score))):
			per_card[key] = action
	for action in per_card.values():
		candidates.append(action)
	var best: EnemyIntentAction
	for action in candidates:
		if best == null or action.score > best.score or (is_equal_approx(action.score, best.score) and action.ap_cost < best.ap_cost):
			best = action
	return best
