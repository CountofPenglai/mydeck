extends RefCounted
class_name ChapterOneEnemyRules

static func on_battle_started(controller: BattleController) -> void:
	if controller == null:
		return
	for unit in controller.enemy_units:
		if _id(unit) == &"high_priest":
			SoulLinkStatus.cast(controller, unit, controller.enemy_units)
		if _id(unit) == &"phalanx":
			PhalanxAttackEffect.install(unit)
		if _id(unit) == &"fish_guard":
			unit.add_status(GuardStatus.new())
		if _id(unit) == &"hungry_fish":
			HungryFishAbility.on_battle_started(controller, unit)
		if _id(unit) == &"kraken":
			KrakenAbility.spawn_arms(controller, unit, 3, unit.cell, 4)


static func on_turn_started(controller: BattleController, unit: BattleUnitState) -> void:
	if controller == null or unit == null or not unit.is_alive():
		return
	match _id(unit):
		&"fish_priest", &"high_priest":
			controller.apply_base_surface_element(unit.cell, BattleSurfaceState.Element.WATER)
		&"kraken":
			KrakenAbility.recycle_excess(controller, unit)



static func on_turn_ended(controller: BattleController, unit: BattleUnitState) -> void:
	if controller == null or unit == null or not unit.is_alive():
		return
	if _id(unit) == &"kraken":
		KrakenAbility.spawn_arms(controller, unit, 1, unit.cell, 4)
	if _id(unit) == &"phalanx":
		PhalanxAttackEffect.malfunction(controller, unit)
	if _id(unit) == SunkenHuntCoordination.HUNTER and unit.enemy_state.last_move_id == &"hunter_extract":
		SunkenHuntCoordination.clear_marks(controller, unit)
	if _id(unit) == &"abyss_scale":
		controller.lose_life(unit, unit, 3, "深渊衰竭", {"environmental": true})



static func on_movement_completed(_controller: BattleController, _unit: BattleUnitState, _context: Dictionary) -> void:
	pass


static func on_card_played(controller: BattleController, unit: BattleUnitState, card: CardData) -> void:
	if controller == null or unit == null or card == null or _id(unit) != &"unclean_one" or not card.is_curse_card():
		return
	var corruption := mini(4, int(unit.enemy_state.runtime_state.get("corruption", 0)) + 1)
	var previous := int(unit.enemy_state.runtime_state.get("corruption", 0))
	if corruption <= previous:
		return
	unit.enemy_state.runtime_state["corruption"] = corruption
	unit.enemy_state.runtime_state["max_health_bonus"] = corruption * 2
	unit.enemy_state.flat_damage_bonus += 1
	controller.heal_unit(unit, unit, 2, "污化")
	controller._emit_log("%s 获得污化%d。" % [unit.get_display_name(), corruption])


static func on_armor_changed(_controller: BattleController, _unit: BattleUnitState, _previous: int, _current: int) -> void:
	pass


## 死亡反噬只响应已确认死亡；坚韧／复活等保护必须先为整批候选结算完毕。
static func on_death(controller: BattleController, target: BattleUnitState, context: Dictionary) -> void:
	if controller == null or target == null or target.enemy_state == null:
		return
	if _id(target) in [&"high_priest", &"fish_priest"]:
		TideBlessingStatus.expire_from(controller, target)
	if _id(target) in [SunkenHuntCoordination.ANCHOR, SunkenHuntCoordination.HUNTER]:
		SunkenHuntCoordination.on_death(controller, target)
	SoulLinkStatus.on_confirmed_death(controller, target, context.get("source"))


static func modify_agility(unit: BattleUnitState, current: int) -> int:
	if unit == null or unit.enemy_state == null:
		return current
	if unit.enemy_state.runtime_state.has("agility_override"):
		current = int(unit.enemy_state.runtime_state.agility_override)
	return current


static func modify_max_ap(unit: BattleUnitState, current: int) -> int:
	return current


static func _id(unit: BattleUnitState) -> StringName:
	if unit == null or unit.enemy_state == null or unit.enemy_state.enemy_data == null:
		return &""
	return unit.enemy_state.enemy_data.archetype_id


## 回合开始分项收集，正面收益与施加地表不能被一个整章回调压进同一优先级。
static func collect_turn_started(c: BattleController, unit: BattleUnitState) -> void:
	if unit == null:
		return
	match _id(unit):
		&"fish_priest", &"high_priest":
			c.enqueue_trigger(Callable(c, "apply_base_surface_element"), [unit.cell, BattleSurfaceState.Element.WATER], BattleEffectPriority.SURFACE, "引潮地表")
		&"phalanx":
			c.enqueue_trigger(PhalanxAttackEffect.retrieve, [c, unit], BattleEffectPriority.PENALTY, "槌头回收")
		&"kraken":
			c.enqueue_trigger(Callable(KrakenAbility, "recycle_excess"), [c, unit], BattleEffectPriority.BENEFIT, "腕足回收")


static func move_for(u: BattleUnitState, id: StringName) -> EnemyMoveDefinition:
	for move in u.enemy_state.enemy_data.moves:
		if move.move_id == id:
			return move
	push_error("缺失招式 %s %s" % [_id(u), id])
	return null
