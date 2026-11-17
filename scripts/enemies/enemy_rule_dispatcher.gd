extends RefCounted
class_name EnemyRuleDispatcher


static func on_battle_started(controller: BattleController) -> void:
	controller.resolution_runner.invoke_trigger(Callable(ChapterOneEnemyRules, "on_battle_started"), [controller])
	controller.resolution_runner.invoke_trigger(Callable(ChapterTwoEnemyRules, "on_battle_started"), [controller])


static func on_turn_started(controller: BattleController, unit: BattleUnitState) -> void:
	ChapterOneEnemyRules.collect_turn_started(controller, unit)
	var priority := BattleEffectPriority.PENALTY if unit.enemy_state != null and unit.enemy_state.enemy_data.archetype_id == &"corrupt_heart_veil" else BattleEffectPriority.BENEFIT
	controller.enqueue_trigger(Callable(ChapterTwoEnemyRules, "on_turn_started"), [controller, unit], priority, "第二章回合开始")

static func on_turn_ended(controller: BattleController, unit: BattleUnitState) -> void:
	var id := unit.enemy_state.enemy_data.archetype_id if unit != null and unit.enemy_state != null else &""
	controller.enqueue_trigger(Callable(ChapterOneEnemyRules, "on_turn_ended"), [controller, unit], BattleEffectPriority.PENALTY if id == &"abyss_scale" else BattleEffectPriority.BENEFIT, "第一章回合结束")
	controller.enqueue_trigger(Callable(ChapterTwoEnemyRules, "on_turn_ended"), [controller, unit], BattleEffectPriority.BENEFIT if id == &"gray_bastion_paladin" else BattleEffectPriority.PENALTY, "第二章回合结束")


static func on_card_played(controller: BattleController, unit: BattleUnitState, card: CardData) -> void:
	controller.resolution_runner.invoke_trigger(Callable(ChapterOneEnemyRules, "on_card_played"), [controller, unit, card])
	controller.resolution_runner.invoke_trigger(Callable(ChapterTwoEnemyRules, "on_card_played"), [controller, unit, card])


static func on_movement_completed(controller: BattleController, unit: BattleUnitState, context: Dictionary) -> void:
	controller.resolution_runner.invoke_trigger(Callable(ChapterOneEnemyRules, "on_movement_completed"), [controller, unit, context])
	controller.resolution_runner.invoke_trigger(Callable(ChapterTwoEnemyRules, "on_movement_completed"), [controller, unit, context])


static func on_armor_changed(controller: BattleController, unit: BattleUnitState, previous: int, current: int) -> void:
	controller.resolution_runner.invoke_trigger(Callable(ChapterOneEnemyRules, "on_armor_changed"), [controller, unit, previous, current])
	controller.resolution_runner.invoke_trigger(Callable(ChapterTwoEnemyRules, "on_armor_changed"), [controller, unit, previous, current])


static func on_after_damage_dealt(controller: BattleController, unit: BattleUnitState, context: Dictionary) -> void:
	controller.resolution_runner.invoke_trigger(Callable(ChapterTwoEnemyRules, "on_after_damage_dealt"), [controller, unit, context])


static func on_after_damage_taken(controller: BattleController, unit: BattleUnitState, context: Dictionary) -> void:
	controller.resolution_runner.invoke_trigger(Callable(ChapterTwoEnemyRules, "on_after_damage_taken"), [controller, unit, context])


static func on_after_strike(controller: BattleController, unit: BattleUnitState, context: Dictionary) -> void:
	controller.resolution_runner.invoke_trigger(Callable(ChapterTwoEnemyRules, "on_after_strike"), [controller, unit, context])


static func modify_agility(unit: BattleUnitState, current: int) -> int:
	return ChapterTwoEnemyRules.modify_agility(
		unit,
		ChapterOneEnemyRules.modify_agility(unit, current)
	)


static func modify_damage_bonus(unit: BattleUnitState, current: int, context: Dictionary = {}) -> int:
	return ChapterTwoEnemyRules.modify_damage_bonus(
		unit,
		ChapterOneEnemyRules.modify_damage_bonus(unit, current),
		context
	)


static func modify_damage_reduction(unit: BattleUnitState, current: int, context: Dictionary = {}) -> int:
	return ChapterTwoEnemyRules.modify_damage_reduction(unit, current, context)


static func modify_max_ap(unit: BattleUnitState, current: int) -> int:
	return ChapterTwoEnemyRules.modify_max_ap(
		unit,
		ChapterOneEnemyRules.modify_max_ap(unit, current)
	)


static func modify_move_distance(unit: BattleUnitState, current: int) -> int:
	return ChapterTwoEnemyRules.modify_move_distance(unit, current)


static func on_death(controller: BattleController, target: BattleUnitState, context: Dictionary) -> void:
	# 与其他死亡派生共同入树，不能在逐个尝试防止死亡时提前触发反噬。
	if target.enemy_state != null:
		controller.enqueue_trigger(Callable(ChapterOneEnemyRules, "on_death"), [controller, target, context], BattleEffectPriority.PENALTY, "护卫死亡反噬", context)
	if target.enemy_state != null and target.enemy_state.enemy_data.archetype_id == &"hungry_fish":
		controller.resolution_runner.invoke_trigger(Callable(HungryFishAbility, "on_death"), [controller, target, context])
	if target.enemy_state != null and target.enemy_state.enemy_data.archetype_id == &"kraken":
		KrakenAbility.clear_owned(controller, target)

static func try_handle_lethal(controller: BattleController, source: BattleUnitState, target: BattleUnitState, context: Dictionary) -> bool:
	return ChapterTwoEnemyRules.try_handle_lethal(controller, source, target, context)


static func execute_intent_step(controller: BattleController, unit: BattleUnitState, step: Dictionary) -> bool:
	if str(step.get("type", "")) == "switch":
		return ChapterOneEnemyRules.switch_champion_weapon(
			controller,
			unit,
			_find_unit(controller, int(step.get("target_id", -1)))
		)
	return ChapterTwoEnemyRules.execute_intent_step(controller, unit, step)


static func can_take_turn(unit: BattleUnitState) -> bool:
	return not ChapterTwoEnemyRules.is_support_unit(unit)


static func _find_unit(controller: BattleController, unit_id: int) -> BattleUnitState:
	for unit in controller.units:
		if unit != null and unit.unit_id == unit_id and unit.is_alive():
			return unit
	return null
