extends RefCounted
class_name EnemyCurseRules

## 升档增益与玩家的业、报分离。共用角色状态钩子，不占用意图或 AP。
const EFFECTS := {
	"blood": "每回合首次使敌人损失生命时，自身恢复 3 生命。",
	"cripple": "每回合首次武器打击使目标致残，持续至其下个回合结束。",
	"possession": "每回合首次武器打击时，若目标与另一名冒险者相邻，借其影子使本击伤害 +3。",
	"unrest": "开战获得 1 层坚韧。",
	"drowning": "开战时在脚下施加水元素。位于水格时，伤害减免 +2。",
	"isolation": "目标 2 格内没有其他友军时，伤害 +2。",
	"scale": "自身回合开始获得 4 护甲。",
	"martyrdom": "开战获得 1 层抵挡，自身或相邻友军均可消耗。",
	"alms": "自身回合开始，为生命比例最低的其他友军恢复 4 生命。",
	"ascension": "移动距离 +1，移动时可跨越裂缝和缺口，不能停在上面。",
	"judgment": "每回合首次武器打击伤害 +3。",
}


class Passive extends StatusEffect:
	var curse_id: String
	var triggered_turn := -1

	func _init(id: String) -> void:
		curse_id = id
		status_id = "enemy_curse_" + id
		display_name = "受咒·" + CurseCatalog.find(id).display_name

	func on_turn_start(unit: BattleUnitState, context: Dictionary = {}) -> void:
		var c := unit.battle_controller
		if c == null or not unit.is_alive():
			return
		if curse_id == "scale":
			unit.gain_armor(4, context)
		elif curse_id == "alms":
			var lowest: BattleUnitState
			for ally in c.units:
				if ally == unit or ally.faction != unit.faction or not ally.is_deployed or not ally.is_alive() or not ally.can_receive_healing():
					continue
				if lowest == null or ally.get_current_health() * lowest.get_max_health() < lowest.get_current_health() * ally.get_max_health():
					lowest = ally
			if lowest != null and lowest.get_current_health() < lowest.get_max_health():
				c.heal_unit(unit, lowest, 4, display_name)

	func on_after_damage_dealt(unit: BattleUnitState, context: Dictionary = {}) -> void:
		if curse_id != "blood" or triggered_turn == unit.turn_serial or not unit.is_alive():
			return
		var target := context.get("target") as BattleUnitState
		if target != null and target.faction != unit.faction and int(context.get("amount", 0)) > 0:
			triggered_turn = unit.turn_serial
			unit.battle_controller.heal_unit(unit, unit, 3, display_name)

	func on_after_strike(unit: BattleUnitState, context: Dictionary = {}) -> void:
		if curse_id != "cripple" or triggered_turn == unit.turn_serial:
			return
		var target := context.get("target") as BattleUnitState
		if target == null or target.faction == unit.faction:
			return
		triggered_turn = unit.turn_serial
		if not target.is_alive():
			return
		# 致残在目标回合开始衰减，给足两次衰减，并只刷新较短的持续时间。
		var status := CrippleStatus.new()
		var prior := target.get_status("cripple")
		status.stacks = maxi(0, 2 - prior.stacks) if prior != null else 2
		target.add_status(status)

	func get_damage_reduction(unit: BattleUnitState, _context: Dictionary = {}) -> int:
		return 2 if curse_id == "drowning" and unit.battle_controller != null and BattleCombatConditions.on_water(unit.battle_controller, unit.cell) else 0

	func modify_move_distance(_unit: BattleUnitState, current: int, _context: Dictionary = {}) -> int:
		return current + int(curse_id == "ascension")


## 首击在武器打击通过合法性检查后占用，整次范围打击共用机会。每名实际受击者独立检查凭依。
const FIRST_STRIKE_BONUS := 3


static func _available(unit: BattleUnitState, id: String) -> Passive:
	var passive := unit.get_status("enemy_curse_" + id) as Passive
	return passive if passive != null and passive.triggered_turn != unit.turn_serial else null


static func ready(unit: BattleUnitState, id: String) -> bool:
	return _available(unit, id) != null


static func reserve_strike(unit: BattleUnitState, context: Dictionary) -> void:
	if unit.enemy_state == null:
		return
	for id in ["judgment", "possession"]:
		var passive := _available(unit, id)
		if passive == null:
			continue
		passive.triggered_turn = unit.turn_serial
		if id == "judgment":
			context.shared_bonus += FIRST_STRIKE_BONUS
		else:
			context.borrow_shadow = true


static func shadow_partner(target: BattleUnitState) -> BattleUnitState:
	if target == null or target.battle_controller == null or target.faction != BattleUnitState.Faction.PLAYER:
		return null
	for ally in target.battle_controller.player_units:
		if ally != target and ally.character_state != null and ally.is_deployed and ally.is_alive() and target.cell_distance_to(ally) == 1:
			return ally
	return null


static func preview_strike_bonus(unit: BattleUnitState, target: BattleUnitState = null) -> int:
	if unit.enemy_state == null:
		return 0
	var bonus := FIRST_STRIKE_BONUS if ready(unit, "judgment") else 0
	if ready(unit, "possession") and shadow_partner(target) != null:
		bonus += FIRST_STRIKE_BONUS
	return bonus


## 孤绝与武器首击无关。无具体目标时不预测孤绝。
static func damage_bonus(unit: BattleUnitState, target: BattleUnitState) -> int:
	var c := unit.battle_controller
	if c == null or target == null or not unit.has_status("enemy_curse_isolation"):
		return 0
	for ally in c.units:
		if ally != target and ally.faction == target.faction and ally.is_deployed and ally.is_alive() and c.map_data.get_distance(ally.cell, target.cell) <= 2:
			return 0
	return 2


static func is_passive(state: EnemyState) -> bool:
	return state.enemy_data.archetype_id != &"phalanx" and state.enemy_data.enemy_rank != EnemyEnums.EnemyRank.BOSS


static func passives(state: EnemyState) -> PackedStringArray:
	var ids := state.danger_curses.duplicate()
	if not state.battle_curse_id.is_empty() and is_passive(state):
		ids.append(state.battle_curse_id)
	return ids


static func label(state: EnemyState) -> String:
	var names := PackedStringArray()
	for id in passives(state):
		names.append(CurseCatalog.find(id).display_name)
	var text := "受咒·" + "、".join(names) if not names.is_empty() else ""
	if not state.battle_curse_id.is_empty() and not is_passive(state):
		text += ("　" if not text.is_empty() else "") + "施咒·" + CurseCatalog.find(state.battle_curse_id).display_name
	return text


static func show_passive(unit: BattleUnitState, battle_start := true) -> void:
	for id in passives(unit.enemy_state):
		if unit.has_status("enemy_curse_" + id):
			continue
		unit.add_status(Passive.new(id))
		if not battle_start:
			continue
		if id == "unrest":
			unit.add_status(TenacityStatus.new())
		elif id == "martyrdom":
			unit.add_status(BlockStatus.new())
			(unit.get_status("block") as BlockStatus).shared = true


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
