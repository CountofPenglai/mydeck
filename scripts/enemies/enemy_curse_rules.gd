extends RefCounted
class_name EnemyCurseRules

## 首领的专属诅咒由各自阶段触发。随机受咒者中只有法拉克斯以鸣钟追加主动施咒。
static func is_passive(state: EnemyState) -> bool:
	return state.enemy_data.archetype_id != &"phalanx" and state.enemy_data.enemy_rank != EnemyEnums.EnemyRank.BOSS


static func label(state: EnemyState) -> String:
	if state.battle_curse_id.is_empty():
		return "受咒"
	var curse := CurseCatalog.find(state.battle_curse_id)
	return ("受咒·" if is_passive(state) else "施咒·") + curse.display_name


## 受咒固定数值已由冒险快照计入。状态只公开来源，不复制玩家的业、报或重复加成。
static func show_passive(unit: BattleUnitState) -> void:
	var state := unit.enemy_state
	if state.battle_curse_id.is_empty() or not is_passive(state):
		return
	var status := StatusEffect.new()
	status.status_id = "enemy_curse_" + state.battle_curse_id
	status.display_name = label(state)
	unit.add_status(status)


static func install(state: EnemyState) -> void:
	var data := state.enemy_data
	if data.archetype_id != &"phalanx" or state.battle_curse_id.is_empty() or state.curse_move != null:
		return
	var id := "curse_" + state.battle_curse_id
	var authored := load("res://resources/enemy_moves/%s.tres" % id) as EnemyMoveDefinition
	if authored == null or not authored.validate().is_empty():
		push_error("无效的施咒招式 " + id)
		return
	var move := authored.duplicate(true) as EnemyMoveDefinition
	move.label = "送葬钟声"
	move.description = authored.label + "。 " + authored.description
	move.allow_opening = false
	state.curse_move = move
	data.moves.append(move)
	data.action_limits[StringName(move.action_ids[0])] = 1


## 范围诅咒在声明时围绕第一仇恨目标选点，红区与施法共用范围查询。
static func publish(c: BattleController, u: BattleUnitState, d: EnemyIntentDeclaration, move: EnemyMoveDefinition) -> void:
	var card := CardRegistry.get_card(d.card_id)
	var effect := card.effect as OrdinaryCurseEffect
	var centers := EnemyMovePlanner.reachable(c, u, move, EnemyMovementCosts.new(c, u, false))
	var best := -1
	var primary: Variant = EnemyTargetSelectionService.select(c, u, c.get_opposing_units(u).filter(func(t): return t.is_deployed))
	for center in centers:
		var cells := effect.affected_cells(c, u.cell, center, u)
		var value := BattleHexLines.opponents(c, u, cells).size()
		if primary != null:
			value += 100 * int(cells.has(primary.cell)) + 10 * int(primary.cell == center)
		if value > best:
			best = value
			d.target_cells = [center]
			d.warning_origin = u.cell if effect.curse_id == "ascension" else center
			d.warning_cells = cells
