extends RefCounted
class_name BattleTalentRules

## 只在真实事件上登记收益。预览和数值查询不改变每回合计数。
static func has(u: BattleUnitState, key: String) -> bool:
	return u != null and u.character_state != null and u.character_state.learned_talents.has(key)


static func damage_bonus(u: BattleUnitState) -> int:
	var bonus := DruidTalentRules.tree_bonus(u)
	if has(u, "war_god") or (has(u, "sun_moon") and u.is_druid_transformed()):
		bonus += 2
	return bonus


static func claim_turn(u: BattleUnitState, key: String) -> bool:
	if not has(u, key) or u.battle_controller == null or u.battle_controller.current_unit != u or u.turn_serial <= 0:
		return false
	var flag := "talent_" + key
	if u.battle_action_flags.get(flag, -1) == u.turn_serial:
		return false
	u.battle_action_flags[flag] = u.turn_serial
	return true


static func collect(u: BattleUnitState, keys: Array, once := false) -> void:
	if u.battle_controller == null or u.character_state == null or u.character_state.learned_talents.is_empty():
		return
	for key: String in keys:
		if not has(u, key) or (once and not claim_turn(u, key)):
			continue
		u.battle_controller.enqueue_trigger(Callable(BattleTalentRules, "_apply"), [u, key],
			BattleEffectPriority.BENEFIT, TalentCatalog.DETAILS[key].name, {"unit": u, "controller": u.battle_controller})


static func after_strike(u: BattleUnitState) -> void:
	if u.ranger_state.melee_struck_this_turn and u.ranger_state.ranged_struck_this_turn:
		collect(u, ["ambidextrous"], true)


static func _apply(u: BattleUnitState, key: String) -> void:
	var c := u.battle_controller
	var label := str(TalentCatalog.DETAILS[key].name)
	var ctx := {"controller": c, "unit": u, "reason": key}
	match key:
		"world_tree":
			DruidTalentRules.seed_roots(u)
		"revelation":
			# 指定牌只移入手中，不算抽牌。在手时保留首次打出减费。
			for card in u.draw_pile:
				if u.get_card_runtime_state(card, false).get("revelation", false):
					u.move_draw_card_to_hand(card)
					break
		"protection":
			u.gain_armor(6, ctx)
		"blood_finisher":
			c.lose_life(u, u, 2, label)
			u.current_ap += 1
			u.draw_cards(1, c.rng, ctx)
		"immortal":
			c.heal_unit(u, u, 4)
		"muster", "war_god":
			WarriorStanceService.enter_stance(c, u, ctx)
		"trap_master":
			RangerTalentRules.draw_traps(u)
		"moon_favor":
			c.enter_ranger_stealth(u, label)
		"eternal_hunt":
			c.lose_life(u, u, 3, label)
			u.current_ap += 2
			u.draw_cards(2, c.rng, ctx)
		"initiative":
			c.gain_ranger_combo(u, 3, ctx)
		"bloodlust":
			c.lose_life(u, u, 2, label)
			u.current_ap += 1
		"inspiration", "blood_moon":
			if key == "blood_moon":
				c.lose_life(u, u, 2, label)
			u.gain_temporary_mana(2, ctx)
		"frenzy", "ambidextrous", "regrowth":
			if key == "frenzy":
				c.gain_ranger_combo(u, 3, ctx)
			elif key == "ambidextrous":
				u.current_ap += 1
			u.draw_cards(1, c.rng, ctx)
		"moon_hunter":
			u.gain_armor(3, ctx)
		"swap_training":
			u.current_ap += 1
		"wrath", "holy_flame":
			for target in c.units.duplicate():
				if target.faction != u.faction and target.is_alive() and target.is_deployed and c.map_data.get_distance(target.cell, u.cell) == 1:
					c.apply_damage(u, target, 4, label, {"fixed_damage": true})
