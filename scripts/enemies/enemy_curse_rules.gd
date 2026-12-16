extends RefCounted
class_name EnemyCurseRules

## 只在本场敌人副本上安装一份已抽定的施咒方案，不改遭遇模板和别的同种敌人。
const INITIAL := 10
const UNREST_CRITICAL_BONUS := 100


static func install(state: EnemyState) -> void:
	var data := state.enemy_data
	if state.battle_curse_id.is_empty() or data.moves.is_empty() or state.curse_move != null:
		return
	var id := "curse_" + state.battle_curse_id
	var authored := load("res://resources/enemy_moves/%s.tres" % id) as EnemyMoveDefinition
	if authored == null or not authored.validate().is_empty():
		push_error("无效的施咒招式 " + id)
		return
	var move := authored.duplicate(true) as EnemyMoveDefinition
	match data.archetype_id:
		&"spectral_knight":
			move.allow_opening = false
			move.action_ids.append(String(CardIds.ENEMY_SPECTRAL_ORDER))
			move.base_caps.append(1)
			move.inherit_from.append(-1)
			move.description += "。随后支付1 AP命令法典复制本次诅咒。"
			data.trait_summary += "第4回合施放" + authored.label + "，法典可复制一次。"
		&"phalanx":
			move.label = "送葬钟声"
			move.description = authored.label + "。 " + authored.description
			move.allow_opening = false
		&"sunken_anchor":
			move.label = "施咒 → 锚定"
			move.description = authored.label + "。 " + authored.description + "随后支付1 AP获得5点护甲。"
			move.action_ids.append(String(CardIds.ENEMY_ANCHOR_GUARD))
			move.base_caps.append(1)
			move.inherit_from.append(-1)
	state.curse_move = move
	data.moves.append(move)
	data.move_weights[move.move_id] = INITIAL
	data.action_limits[StringName(move.action_ids[0])] = 1


static func weight(u: BattleUnitState) -> int:
	var value := u.enemy_state.curse_weight
	if u.enemy_state.battle_curse_id == "unrest" and u.get_current_health() * 4 < u.get_max_health():
		value += UNREST_CRITICAL_BONUS
	return value


## 重置与积累看声明，次数由 EnemyMoveAuthority 在实际支付时消耗。
static func record(u: BattleUnitState, move: EnemyMoveDefinition) -> void:
	var state := u.enemy_state
	if state.curse_move == null or not EnemyMoveAuthority.available(u, StringName(state.curse_move.action_ids[0])):
		return
	state.curse_weight = INITIAL if state.curse_move == move else state.curse_weight + 10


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
