extends CardEffect
class_name ChapterOneEnemyClassCardEffect

enum Kind {
	SLAM,
	CHARGE,
	DEFENSIVE_STANCE,
	PERILOUS_ASSAULT,
	CROSSBOW_TETHER,
	VERDANT_STRIKE,
	MOONLIGHT,
	ROOTED_INSIGHT,
	CANOPY_SHAPE,
	WILD_SHAPE,
}

@export var kind: int = Kind.SLAM


func can_play(context: Dictionary = {}) -> bool:
	var user := context.get("user") as BattleUnitState
	return user != null and user.faction == BattleUnitState.Faction.ENEMY


func is_unit_target_allowed(context: Dictionary = {}, target: BattleUnitState = null) -> bool:
	var user := context.get("user") as BattleUnitState
	if user == null or target == null or not target.is_alive():
		return false
	if kind == Kind.MOONLIGHT:
		return true
	return target.faction != user.faction


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log: bool = true) -> bool:
	var user := context.get("user") as BattleUnitState
	if user == null:
		return false
	if kind in [Kind.DEFENSIVE_STANCE, Kind.ROOTED_INSIGHT, Kind.CANOPY_SHAPE, Kind.WILD_SHAPE]:
		return targets.is_empty() or (targets.size() == 1 and targets[0] == user)
	if targets.size() != 1 or not (targets[0] is BattleUnitState):
		return false
	var target := targets[0] as BattleUnitState
	if not is_unit_target_allowed(context, target):
		return false
	var card := context.get("card") as CardData
	var allowed_range := card.get_effective_range(user) if card != null else user.get_attack_range()
	return user.cell_distance_to(target) <= allowed_range


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var controller := context.get("controller") as BattleController
	var user := context.get("user") as BattleUnitState
	var card := context.get("card") as CardData
	if controller == null or user == null:
		return
	var target := targets[0] as BattleUnitState if targets.size() == 1 and targets[0] is BattleUnitState else null
	match kind:
		Kind.SLAM:
			controller.resolution_runner.enqueue_inline_steps([
				func(): controller.perform_strike(user, target, card, "猛击"),
				func():
					if target != null and target.is_alive() and user.get_armor_stacks() > 0:
						_apply_stun(target, 1)], "猛击", context)
		Kind.CHARGE:
			push_error("怪物冲锋必须配置共享ChargeCardEffect")
		Kind.DEFENSIVE_STANCE:
			user.gain_armor(6, _context(controller, user, card))
		Kind.PERILOUS_ASSAULT:
			controller.resolution_runner.enqueue_inline_steps([
				func(): controller.perform_strike(user, target, card, "险步突袭"),
				func():
					if user.is_alive() and target != null and user.cell_distance_to(target) <= 1:
						controller.force_move_away(user, target.cell, 1, target)], "险步突袭", context)
		Kind.CROSSBOW_TETHER:
			var result := {"damage": 0}
			controller.resolution_runner.enqueue_inline_steps([
				func(): result.damage = controller.perform_strike(user, target, card, "弩索牵引"),
				func():
					if result.damage > 0 and target != null and target.is_alive():
						controller.force_move_toward(target, user.cell, 1, user)], "弩索牵引", context)
		Kind.VERDANT_STRIKE:
			controller.resolution_runner.enqueue_inline_steps([
				func(): controller.perform_strike(user, target, card, "苍翠打击"),
				func(): user.gain_armor(mini(5, user.hand.size()), _context(controller, user, card))], "苍翠打击", context)
		Kind.MOONLIGHT:
			if target != null and target.faction == user.faction:
				controller.heal_unit(user, target, 4, "月光")
			else:
				_deal_intelligence_damage(controller, user, target, card, 4, "月光")
		Kind.ROOTED_INSIGHT:
			user.draw_cards(2, controller.rng, _context(controller, user, card))
		Kind.CANOPY_SHAPE:
			user.gain_armor(6, _context(controller, user, card))
			user.draw_cards(1, controller.rng, _context(controller, user, card))
		Kind.WILD_SHAPE:
			var status := user.get_status("enemy_turn_damage_bonus") as EnemyTurnDamageBonusStatus
			if status == null:
				status = EnemyTurnDamageBonusStatus.new()
				user.add_status(status)
			status.add_stacks(2)
			user.draw_cards(1, controller.rng, _context(controller, user, card))


func _deal_intelligence_damage(
	controller: BattleController,
	user: BattleUnitState,
	target: BattleUnitState,
	card: CardData,
	base_damage: int,
	label: String
) -> int:
	if target == null:
		return 0
	var damage_type := CardEnums.DamageType.INTELLIGENCE
	var total := base_damage + user.get_damage_bonus({
		"controller": controller,
		"card": card,
		"target": target,
		"resolved_damage_type": damage_type,
	})
	return controller.apply_damage(user, target, total, label, {
		"source_card": card,
		"resolved_damage_type": damage_type,
	})


func _apply_stun(target: BattleUnitState, amount: int) -> void:
	var stun := StunStatus.new()
	stun.stacks = amount
	target.add_status(stun)


func _context(controller: BattleController, user: BattleUnitState, card: CardData) -> Dictionary:
	return {"controller": controller, "source": user, "source_card": card}

func uses_queued_resolution_steps(_context: Dictionary = {}, _targets: Array = []) -> bool:
	return kind in [Kind.SLAM, Kind.PERILOUS_ASSAULT, Kind.CROSSBOW_TETHER, Kind.VERDANT_STRIKE]
