extends RefCounted
class_name ChapterOneEnemyRules

const ABYSS_SHARED_ARMOR := 16
const ABYSS_SHARED_ARMOR_KEY := "abyss_shared_armor"


static func on_battle_started(controller: BattleController) -> void:
	if controller == null:
		return
	for unit in controller.enemy_units:
		if _id(unit) == &"hungry_fish":
			HungryFishAbility.on_battle_started(controller, unit)
		if _id(unit) == &"kraken":
			KrakenAbility.spawn_arms(controller, unit, 3, unit.cell, 4)
		if _id(unit) == &"abyss_scale":
			unit.enemy_state.runtime_state["abyss_phase"] = 1
			unit.enemy_state.runtime_state[ABYSS_SHARED_ARMOR_KEY] = ABYSS_SHARED_ARMOR
			for player in controller.player_units:
				if player == null or not player.is_alive():
					continue
				player.remove_status("abyss_shared_armor")
				var shared_armor := AbyssSharedArmorStatus.new()
				shared_armor.boss_unit_id = unit.unit_id
				shared_armor.stacks = ABYSS_SHARED_ARMOR
				player.add_status(shared_armor)
			controller._emit_log("渊鳞展开 %d 点共有护甲，所有冒险者共享该护甲池。" % ABYSS_SHARED_ARMOR)


static func on_turn_started(controller: BattleController, unit: BattleUnitState) -> void:
	if controller == null or unit == null or not unit.is_alive():
		return
	if unit.faction == BattleUnitState.Faction.ENEMY and _has_living_priest(controller) and _is_on_water(controller, unit):
		controller.heal_unit(unit, unit, 2, "引潮光环")
	match _id(unit):
		&"harpoon_fish":
			HarpoonFishAbility.on_turn_started(controller, unit)
		&"fish_priest", &"high_priest":
			controller.apply_base_surface_element(unit.cell, BattleSurfaceState.Element.WATER)
		&"fish_champion":
			FishChampionRules.on_turn_started(controller, unit)
		&"kraken":
			KrakenAbility.recycle_excess(controller, unit)



static func on_turn_ended(controller: BattleController, unit: BattleUnitState) -> void:
	if controller == null or unit == null or not unit.is_alive():
		return
	if _id(unit) == &"kraken":
		KrakenAbility.spawn_arms(controller, unit, 1, unit.cell, 4)
	if _id(unit) == &"abyss_scale":
		controller.lose_life(unit, unit, 3, "深渊衰竭", {"environmental": true})
		if unit.is_alive() and int(unit.enemy_state.runtime_state.get("abyss_phase", 1)) == 2:
			unit.gain_armor(3, {"controller": controller, "reason": "abyss_phase_two"})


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


static func sync_abyss_shared_armor(controller: BattleController, remaining: int) -> void:
	if controller == null:
		return
	for player in controller.player_units:
		if player == null:
			continue
		var status := player.get_status("abyss_shared_armor")
		if status == null:
			continue
		if remaining <= 0:
			player.remove_status("abyss_shared_armor")
		else:
			status.stacks = remaining


static func break_abyss_shared_armor(controller: BattleController, unit: BattleUnitState) -> void:
	if controller == null or unit == null or unit.enemy_state == null \
			or _id(unit) != &"abyss_scale" \
			or int(unit.enemy_state.runtime_state.get("abyss_phase", 1)) >= 2:
		return
	unit.enemy_state.runtime_state[ABYSS_SHARED_ARMOR_KEY] = 0
	sync_abyss_shared_armor(controller, 0)
	unit.enemy_state.runtime_state["abyss_phase"] = 2
	unit.enemy_state.active_weapon_index = 1
	for cell in controller.map_data.get_all_cells():
		controller.surface_state.set_terrain(cell, BattleSurfaceState.Terrain.ABYSS)
	controller._emit_log("渊鳞的共有护甲被击穿，战场坠入深渊。")
	controller.state_changed.emit()


## 死亡反噬只响应已确认死亡；坚韧／复活等保护必须先为整批候选结算完毕。
static func on_death(controller: BattleController, target: BattleUnitState, context: Dictionary) -> void:
	if controller == null or target == null or target.enemy_state == null:
		return
	_notify_high_priests_of_death(controller, context.get("source"), target, context)


static func modify_agility(unit: BattleUnitState, current: int) -> int:
	if unit == null or unit.enemy_state == null:
		return current
	if unit.enemy_state.runtime_state.has("agility_override"):
		current = int(unit.enemy_state.runtime_state.agility_override)
	var bonus := unit.get_status("enemy_turn_agility_bonus") as EnemyTurnAgilityBonusStatus
	if bonus != null:
		current += bonus.stacks
	return current


static func modify_damage_bonus(unit: BattleUnitState, current: int) -> int:
	if unit != null and unit.faction == BattleUnitState.Faction.ENEMY and unit.battle_controller != null \
			and _has_living_priest(unit.battle_controller) and _is_on_water(unit.battle_controller, unit):
		return current + 1
	return current


static func modify_max_ap(unit: BattleUnitState, current: int) -> int:
	return current


static func switch_champion_weapon(controller: BattleController, unit: BattleUnitState, target: BattleUnitState) -> bool:
	return FishChampionRules.switch_weapon(controller, unit, target)


static func _notify_high_priests_of_death(controller: BattleController, source: BattleUnitState, target: BattleUnitState, context: Dictionary) -> void:
	if target.faction != BattleUnitState.Faction.ENEMY or _id(target) == &"high_priest":
		return
	for priest in controller.enemy_units:
		if priest == null or not priest.is_alive() or _id(priest) != &"high_priest":
			continue
		priest.statuses.clear()
		priest.curse_wave = 0
		priest.enemy_state.runtime_state.clear()
		controller.lose_life(source, priest, 5, "护卫死亡反噬", context)


static func _has_living_priest(controller: BattleController) -> bool:
	for unit in controller.enemy_units:
		if unit != null and unit.is_alive() and _id(unit) in [&"fish_priest", &"high_priest"]:
			return true
	return false


static func _is_on_water(controller: BattleController, unit: BattleUnitState) -> bool:
	return controller != null and unit != null and _cell_has_water(controller, unit.cell)


static func _cell_has_water(controller: BattleController, cell: Vector2i) -> bool:
	return controller.surface_state.get_readable_elements(cell).has(BattleSurfaceState.Element.WATER)


static func _id(unit: BattleUnitState) -> StringName:
	if unit == null or unit.enemy_state == null or unit.enemy_state.enemy_data == null:
		return &""
	return unit.enemy_state.enemy_data.archetype_id


## 回合开始分项收集，正面收益与施加地表不能被一个整章回调压进同一优先级。
static func collect_turn_started(c: BattleController, unit: BattleUnitState) -> void:
	if unit == null:
		return
	if unit.faction == BattleUnitState.Faction.ENEMY and _has_living_priest(c) and _is_on_water(c, unit):
		c.enqueue_trigger(Callable(c, "heal_unit"), [unit, unit, 2, "引潮光环"], BattleEffectPriority.BENEFIT, "引潮光环")
	match _id(unit):
		&"harpoon_fish":
			c.enqueue_trigger(Callable(HarpoonFishAbility, "on_turn_started"), [c, unit], BattleEffectPriority.BENEFIT, "踏浪")
		&"fish_priest", &"high_priest":
			c.enqueue_trigger(Callable(c, "apply_base_surface_element"), [unit.cell, BattleSurfaceState.Element.WATER], BattleEffectPriority.SURFACE, "引潮地表")
		&"fish_champion":
			c.enqueue_trigger(Callable(FishChampionRules, "on_turn_started"), [c, unit], BattleEffectPriority.BENEFIT, "潮痕大剑")
		&"kraken":
			c.enqueue_trigger(Callable(KrakenAbility, "recycle_excess"), [c, unit], BattleEffectPriority.BENEFIT, "腕足回收")
