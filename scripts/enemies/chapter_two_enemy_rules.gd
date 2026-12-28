extends RefCounted
class_name ChapterTwoEnemyRules

const TEMPORARY_JINX := preload("res://resources/cards/monster_cards/temporary_jinx.tres")
const BattleDangerService = preload("res://scripts/adventure/adventure_battle_danger_service.gd")
const BLOOD_INDUSTRY := preload("res://resources/cards/curse_industry_blood.tres")
const MUTATION_CARDS := [
	preload("res://resources/cards/monster_cards/lashing_tentacle.tres"),
	preload("res://resources/cards/monster_cards/blood_mouth.tres"),
	preload("res://resources/cards/monster_cards/extra_limbs.tres"),
	preload("res://resources/cards/monster_cards/scorch_sac.tres"),
]


static func on_battle_started(controller: BattleController) -> void:
	if controller == null:
		return
	var bow_count := 0
	for unit in controller.enemy_units:
		if unit == null or unit.enemy_state == null:
			continue
		ChapterTwoEnemyCatalog.apply_art_variant(unit.enemy_state, &"base")
		# 双弩按编队次序错开起手，之后各自按声明推进，不依赖行动先后。
		if _id(unit) == &"fortress_crossbow":
			bow_count += 1
			if bow_count == 2:
				unit.enemy_state.runtime_state.next_attack = &"fortress_load"
		if _id(unit) == SiegeOrders.S:
			unit.add_status(SiegeBlockStatus.new())
		if _id(unit) == &"gray_shield_guard":
			unit.gain_armor(4, {"controller": controller})
		if _id(unit) == &"spectral_knight":
			SpectralRelics.prepare(controller, unit)
		match _id(unit):
			&"corrupt_heart_veil":
				unit.enemy_state.runtime_state["phase"] = 1
				unit.enemy_state.runtime_state["gospel_pending"] = false
			&"blood_construct":
				unit.enemy_state.runtime_state["inverted"] = false
				unit.enemy_state.runtime_state["rebirth_used"] = false
			&"gray_bastion_paladin":
				CathedralBattle.prepare(controller, unit)
			&"triumph_statue":
				unit.enemy_state.runtime_state["support_no_turn"] = true
				unit.enemy_state.runtime_state["last_badge_health"] = unit.get_current_health()


static func on_turn_started(controller: BattleController, unit: BattleUnitState) -> void:
	if controller == null or unit == null or not unit.is_alive() or unit.enemy_state == null:
		return
	match _id(unit):
		&"standard_bearer":
			BattleStandard.expire_mark(controller, unit)
		&"corrupt_heart_veil":
			if int(unit.enemy_state.runtime_state.get("phase", 1)) == 2:
				_pull_farthest_player(controller, unit, 3)


static func on_turn_ended(controller: BattleController, unit: BattleUnitState) -> void:
	if controller == null or unit == null or unit.enemy_state == null:
		return
	match _id(unit):
		&"holy_spearman":
			if unit.is_alive() and unit.turn_serial > int(unit.enemy_state.runtime_state.get("bloom_turn", 99999)):
				controller.lose_life(unit, unit, 3, "血绽")
		&"creation_shard":
			if bool(unit.enemy_state.runtime_state.get("overloaded", false)) and unit.is_alive():
				unit.enemy_state.runtime_state["overloaded"] = false
				controller.lose_life(unit, unit, unit.get_current_health(), "造物过载")
		&"corrupt_heart_veil":
			if int(unit.enemy_state.runtime_state.get("phase", 1)) == 1:
				_push_adjacent_players(controller, unit, 3)
				if controller.battle_round >= 3:
					unit.enemy_state.runtime_state["gospel_pending"] = true
			else:
				for player in controller.player_units:
					if player != null and player.is_alive() and unit.cell_distance_to(player) <= 2:
						controller.apply_damage(unit, player, player.curse_zone.size(), "诅咒共振", {"fixed_damage": true})
		&"gray_bastion_paladin", &"military_god_remains":
			if controller.cathedral != null:
				controller.cathedral.end_turn(unit)
			if CathedralBattle.has_badge(unit, "cup"):
				controller.heal_unit(unit, unit, 4, "圣杯徽记")


static func on_card_played(controller: BattleController, unit: BattleUnitState, card: CardData) -> void:
	if controller == null or unit == null or unit.enemy_state == null or card == null:
		return
	if _id(unit) == &"blood_construct" and card.is_curse_card():
		unit.gain_curse_wave(2, {"controller": controller, "reason": "blood_construct_industry"})


static func on_movement_completed(_controller: BattleController, unit: BattleUnitState, context: Dictionary) -> void:
	if unit == null or unit.enemy_state == null or bool(context.get("forced", false)):
		return
	unit.enemy_state.runtime_state.erase("forced_march_move_bonus")


static func on_armor_changed(_controller: BattleController, _unit: BattleUnitState, _previous: int, _current: int) -> void:
	pass


static func on_after_damage_dealt(controller: BattleController, unit: BattleUnitState, context: Dictionary) -> void:
	if controller == null or unit == null or unit.enemy_state == null or int(context.get("amount", 0)) <= 0:
		return
	var target := context.get("target") as BattleUnitState
	match _id(unit):
		&"corrupt_heart_veil":
			if int(unit.enemy_state.runtime_state.get("phase", 1)) == 2 and target != null:
				var action_id := int(context.get("action_id", 0))
				var key := "veil_wave_%d_%d" % [action_id, target.unit_id]
				if not bool(unit.battle_action_flags.get(key, false)) and target.curse_wave > 0:
					unit.battle_action_flags[key] = true
					controller.apply_damage(unit, target, target.curse_wave, "咒波增幅", {
						"fixed_damage": true,
						"veil_wave_bonus": true,
					})


static func on_after_damage_taken(controller: BattleController, unit: BattleUnitState, _context: Dictionary) -> void:
	if controller.cathedral != null:
		controller.cathedral.damaged(controller, unit)


static func modify_agility(_unit: BattleUnitState, current: int) -> int:
	return current


static func modify_damage_bonus(unit: BattleUnitState, current: int, context: Dictionary = {}) -> int:
	if unit == null or unit.enemy_state == null:
		return current
	var target := context.get("target") as BattleUnitState
	match _id(unit):
		&"creation_shard":
			if bool(unit.enemy_state.runtime_state.get("overloaded", false)):
				current += 3
	return current


static func modify_damage_reduction(unit: BattleUnitState, current: int, _context: Dictionary = {}) -> int:
	if unit == null or unit.enemy_state == null:
		return current
	current += BattleStandard.aura(unit, true)
	if CathedralBattle.has_badge(unit, "shield"):
		current += 2
	return current


static func modify_max_ap(_unit: BattleUnitState, current: int) -> int:
	return current


static func modify_move_distance(unit: BattleUnitState, current: int) -> int:
	if unit == null or unit.enemy_state == null:
		return current
	current += int(BattleStandard.aura(unit) > 0)
	current += int(unit.enemy_state.runtime_state.get("forced_march_move_bonus", 0))
	if CathedralBattle.has_badge(unit, "wing"):
		current += 2
	return current


static func decorate_intent_plan(controller: BattleController, unit: BattleUnitState, plan: EnemyIntentPlan) -> void:
	if controller == null or unit == null or unit.enemy_state == null or plan == null:
		return
	match _id(unit):
		&"creation_shard":
			plan.forced_steps.push_front(_special_step("shard_exchange", "放逐手牌并生成怪物化职业牌"))
			if unit.get_current_health() <= unit.get_max_health() / 2:
				plan.forced_steps.push_front(_special_step("shard_overload", "过载：本回合伤害+3，行动后死亡"))
		&"corrupt_heart_veil":
			if bool(unit.enemy_state.runtime_state.get("gospel_pending", false)):
				plan.forced_steps.push_front(_special_step("gospel", "福音"))
		&"blood_construct":
			var inverted := bool(unit.enemy_state.runtime_state.get("inverted", false))
			if not inverted and unit.curse_wave > 0:
				plan.forced_steps.push_front(_special_step("construct_invert", "倒转并显化畸变"))
			elif not inverted and unit.get_current_health() > 5 and _find_enemy(controller, &"flesh_spawn") == null:
				plan.forced_steps.push_front(_special_step("construct_spawn", "支付5生命派出血肉衍生物"))
			elif inverted and _has_devour_target(controller, unit):
				plan.forced_steps.push_front(_special_step("construct_devour", "吞噬相邻非首领友军"))
			elif inverted and unit.curse_wave == 0 and not bool(unit.enemy_state.runtime_state.get("rebirth_used", false)):
				plan.forced_steps.push_front(_special_step("construct_rebirth", "往生"))


static func execute_intent_step(controller: BattleController, unit: BattleUnitState, step: Dictionary) -> bool:
	if str(step.get("type", "")) != "chapter_two_special":
		return false
	match str(step.get("action", "")):
		"shard_exchange":
			_resolve_shard_exchange(controller, unit)
		"shard_overload":
			unit.enemy_state.runtime_state["overloaded"] = true
			controller._emit_log("%s 令自身过载，本回合获得+3伤害加值。" % unit.get_display_name())
		"gospel":
			resolve_gospel(controller, unit, ChapterTwoEnemyCatalog.create_gospel_card())
		"construct_invert":
			_invert_construct(controller, unit)
		"construct_spawn":
			_try_spawn_flesh(controller, unit)
		"construct_devour":
			_try_devour(controller, unit)
		"construct_rebirth":
			_resolve_construct_rebirth(controller, unit)
		_:
			return false
	controller.state_changed.emit()
	return true


static func resolve_gospel(controller: BattleController, unit: BattleUnitState, card: CardData) -> void:
	if controller == null or unit == null or not unit.is_alive():
		return
	for target in controller.units:
		if target == null or target == unit or not target.is_alive():
			continue
		var total := 6 + unit.get_damage_bonus({
			"controller": controller,
			"card": card,
			"target": target,
			"resolved_damage_type": CardEnums.DamageType.INTELLIGENCE,
		})
		var dealt := controller.apply_damage(unit, target, total, "福音", {
			"source_card": card,
			"resolved_damage_type": CardEnums.DamageType.INTELLIGENCE,
		})
		if dealt > 0:
			target.gain_curse_wave(1, {"controller": controller, "reason": "gospel"})
			_add_temporary_jinx(target, controller)
	unit.enemy_state.runtime_state["gospel_pending"] = false
	unit.enemy_state.runtime_state["phase"] = 2
	unit.enemy_state.runtime_state["strength_override"] = 6
	unit.enemy_state.runtime_state["agility_override"] = 3
	unit.enemy_state.runtime_state["intelligence_override"] = 1
	unit.enemy_state.runtime_state["max_health_override"] = 169
	unit.enemy_state.runtime_state["base_damage_override"] = 5
	unit.enemy_state.runtime_state["range_override"] = 2
	unit.current_ap = 0
	ChapterTwoEnemyCatalog.apply_art_variant(unit.enemy_state, &"phase_two")
	controller._emit_log("腐心帷幕开启福音，转入第二阶段。")


static func is_in_formation(controller: BattleController, unit: BattleUnitState) -> bool:
	return not _adjacent_military_allies(controller, unit).is_empty()


static func is_support_unit(unit: BattleUnitState) -> bool:
	return _has_tag(unit, "support")


static func _resolve_shard_exchange(controller: BattleController, unit: BattleUnitState) -> void:
	if unit.hand.is_empty():
		return
	var removed: CardData = unit.hand[controller.rng.randi_range(0, unit.hand.size() - 1)]
	unit.hand.erase(removed)
	unit.exiled_pile.append(removed)
	var pools := ["mage", "warlock", "ranger", "monster"]
	var pool_id: String = pools[controller.rng.randi_range(0, pools.size() - 1)]
	var generated := ChapterTwoEnemyCatalog.create_variant_card(pool_id, controller.rng.randi())
	if generated != null:
		unit.hand.append(generated)
		controller._emit_log("%s 放逐%s，并从%s副本池生成%s。" % [unit.get_display_name(), removed.card_name, pool_id, generated.card_name])


static func _invert_construct(controller: BattleController, unit: BattleUnitState) -> void:
	if controller == null or unit == null or unit.enemy_state == null \
			or bool(unit.enemy_state.runtime_state.get("inverted", false)) or unit.curse_wave <= 0:
		return
	var count := mini(4, unit.curse_wave)
	unit.consume_curse_wave(unit.curse_wave, {"controller": controller, "reason": "blood_construct_invert"})
	unit.enemy_state.runtime_state["inverted"] = true
	unit.enemy_state.active_weapon_index = 1
	unit.enemy_state.runtime_state["strength_override"] = 4
	unit.enemy_state.runtime_state["agility_override"] = 1
	unit.enemy_state.runtime_state["intelligence_override"] = 4
	ChapterTwoEnemyCatalog.apply_art_variant(unit.enemy_state, &"inverted")
	for index in range(count):
		var template := MUTATION_CARDS[index % MUTATION_CARDS.size()] as CardData
		if template != null:
			var manifested := template.duplicate(true) as CardData
			unit.enchant_zone.append(manifested)
			unit.distortion_state.register_manifestation(manifested)
	controller._emit_log("%s 消耗咒波并倒转，显化%d张临时畸变牌。" % [unit.get_display_name(), count])


static func _resolve_construct_rebirth(controller: BattleController, unit: BattleUnitState) -> void:
	if controller == null or unit == null or unit.enemy_state == null \
			or not bool(unit.enemy_state.runtime_state.get("inverted", false)) \
			or unit.curse_wave != 0 or bool(unit.enemy_state.runtime_state.get("rebirth_used", false)):
		return
	unit.enemy_state.runtime_state["rebirth_used"] = true
	controller.gain_life(unit, unit, 10, "魔血往生")
	var curse := BLOOD_INDUSTRY as CardData
	if curse != null:
		var runtime_curse := curse.duplicate(true) as CardData
		runtime_curse.reward_eligible = false
		unit.draw_pile.append(runtime_curse)
		unit.shuffle_draw_pile(controller.rng)


static func _try_spawn_flesh(controller: BattleController, owner: BattleUnitState) -> void:
	if owner.get_current_health() <= 5 or _find_enemy(controller, &"flesh_spawn") != null:
		return
	var cell := _find_adjacent_clear_cell(controller, owner)
	if cell == BattleHexGrid.INVALID_CELL:
		return
	controller.lose_life(owner, owner, 5, "血肉派生")
	if not owner.is_alive():
		return
	var state := ChapterTwoEnemyCatalog.create_enemy(&"flesh_spawn", controller.rng.randi())
	if state == null:
		return
	var spawn := controller.spawn_enemy_unit(state, cell, 2, owner)
	if spawn == null:
		return
	spawn.enemy_state.runtime_state["shared_deck_owner_id"] = owner.unit_id
	controller._emit_log("%s 派出血肉衍生物。" % owner.get_display_name())


static func _try_devour(controller: BattleController, unit: BattleUnitState) -> void:
	for ally in controller.enemy_units:
		if ally == null or ally == unit or not ally.is_alive() or _has_tag(ally, "boss") or unit.cell_distance_to(ally) > 1:
			continue
		var health := ally.get_current_health()
		var base_damage := ally.enemy_state.get_active_weapon().base_damage if ally.enemy_state != null and ally.enemy_state.get_active_weapon() != null else 0
		ally.set_current_health(0)
		controller._notify_unit_death(unit, ally, {"reason": "blood_construct_devour"})
		unit.enemy_state.runtime_state["danger_unscaled_health_bonus"] = int(unit.enemy_state.runtime_state.get("danger_unscaled_health_bonus", 0)) + health
		unit.enemy_state.current_health += health
		unit.enemy_state.flat_damage_bonus += base_damage
		controller._emit_log("%s 吞噬%s，获得其生命与武器伤害加值。" % [unit.get_display_name(), ally.get_display_name()])
		return


static func _has_devour_target(controller: BattleController, unit: BattleUnitState) -> bool:
	for ally in controller.enemy_units:
		if ally != null and ally != unit and ally.is_alive() and not _has_tag(ally, "boss") \
				and unit.cell_distance_to(ally) <= 1:
			return true
	return false


static func _pull_farthest_player(controller: BattleController, unit: BattleUnitState, distance: int) -> void:
	var targets: Array[BattleUnitState] = []
	for player in controller.player_units:
		if player != null and player.is_alive():
			targets.append(player)
	if targets.is_empty():
		return
	targets.sort_custom(func(a: BattleUnitState, b: BattleUnitState) -> bool:
		var da := unit.cell_distance_to(a)
		var db := unit.cell_distance_to(b)
		if da != db:
			return da > db
		if a.get_current_health() != b.get_current_health():
			return a.get_current_health() < b.get_current_health()
		return a.turn_order_index < b.turn_order_index
	)
	controller.force_move_toward(targets[0], unit.cell, distance, unit)


static func _push_adjacent_players(controller: BattleController, unit: BattleUnitState, distance: int) -> void:
	for player in controller.player_units:
		if player != null and player.is_alive() and unit.cell_distance_to(player) <= 1:
			controller.force_move_away(player, unit.cell, distance, unit)


static func _adjacent_military_allies(controller: BattleController, unit: BattleUnitState) -> Array[BattleUnitState]:
	var result: Array[BattleUnitState] = []
	if controller == null or unit == null:
		return result
	for ally in controller.enemy_units:
		if ally != null and ally != unit and ally.is_alive() and _has_tag(ally, "military") and unit.cell_distance_to(ally) <= 1:
			result.append(ally)
	return result


static func _find_enemy(controller: BattleController, archetype: StringName) -> BattleUnitState:
	for unit in controller.enemy_units:
		if unit != null and unit.is_alive() and _id(unit) == archetype:
			return unit
	return null


static func _find_adjacent_clear_cell(controller: BattleController, unit: BattleUnitState) -> Vector2i:
	for cell in controller.map_data.get_cells_in_range(unit.cell, 1):
		if cell != unit.cell and controller.targeting.is_unit_cell_clear(null, cell, false):
			return cell
	return BattleHexGrid.INVALID_CELL


static func _add_temporary_jinx(target: BattleUnitState, controller: BattleController) -> void:
	var template := TEMPORARY_JINX as CardData
	if target == null or template == null:
		return
	var card := template.duplicate(true) as CardData
	target.draw_pile.append(card)
	target.mark_temporary_card(card, 0, false, false)
	target.shuffle_draw_pile(controller.rng)


static func _special_step(action: String, label: String) -> Dictionary:
	return {"type": "chapter_two_special", "action": action, "label": label, "ap": 0, "attack": 0, "defense": 0}


static func _has_tag(unit: BattleUnitState, tag: String) -> bool:
	return unit != null and unit.enemy_state != null and unit.enemy_state.enemy_data != null \
		and unit.enemy_state.enemy_data.unit_tags.has(tag)


static func _id(unit: BattleUnitState) -> StringName:
	if unit == null or unit.enemy_state == null or unit.enemy_state.enemy_data == null:
		return &""
	return unit.enemy_state.enemy_data.archetype_id
