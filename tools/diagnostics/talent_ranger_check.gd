extends Node

var failures := 0


func _ready() -> void:
	_traps()
	_combo()
	_extra_turn()
	_goddess(false)
	_goddess(true)
	print("TALENT_RANGER: %d failures" % failures)
	get_tree().quit(failures)


func _check(ok: bool, text: String) -> void:
	if not ok:
		failures += 1
		printerr("TALENT_RANGER: FAIL " + text)


func _new() -> BattleController:
	var c := EnemyReworkFixture.create([&"phalanx"])
	for u in c.player_units:
		if u.is_ranger():
			c.current_unit = u
			u.is_deployed = true
			u.set_hex_cell(Vector2i(2, 4), c.map_data)
			u.start_turn(c.config)
			u.prepare_battle_deck(c.rng)
	return c


func _traps() -> void:
	var c := _new()
	var u := c.current_unit
	var e := c.enemy_units[0]
	u.character_state.learned_talents = PackedStringArray(["trap_master"])
	var size := u.hand.size()
	for id in RangerTalentRules.TRAPS:
		u.draw_pile.append(CardRegistry.get_card(id))
	BattleTalentRules.collect(u, ["trap_master"])
	c.resolution_runner.resolve_effect_queue()
	_check(u.hand.size() == size + 2 and u.get_trap_limit() == 3, "trap opening")
	var center := Vector2i(4, 4)
	var bonus := u.get_damage_bonus({"controller": c, "resolved_damage_type": CardEnums.DamageType.INTELLIGENCE, "trap_damage": true}) + CharacterAttributeRules.get_damage_bonus(u.get_intelligence())
	var shock := c.trap_controller.place_movement_trap(u, center, BattleObjectDefinition.Kind.SHOCK_TRAP)
	var before := e.get_current_health()
	c.trap_controller._trigger_shock(shock)
	_check(e.has_status("stun") and e.get_status("stun").stacks == 2 and before - e.get_current_health() == 12 + bonus, "shock")
	c.apply_surface_element(center, BattleSurfaceState.Element.WATER)
	var trap := c.trap_controller.place_elemental_trap(u, center)
	before = e.get_current_health()
	c.trap_controller._resolve_explosion(trap)
	_check(before - e.get_current_health() == 10 + bonus and c.surface_state.get_element(e.cell) == BattleSurfaceState.Element.WATER, "element then spread")
	var wire := c.trap_controller.place_movement_trap(u, center, BattleObjectDefinition.Kind.SNARE_TRAP)
	before = e.get_current_health()
	c.trap_controller._capture(wire, e)
	_check(e.has_status("ranger_rooted") and before - e.get_current_health() == 8 + bonus, "snare")


func _combo() -> void:
	var c := _new()
	var u := c.current_unit
	u.character_state.learned_talents = PackedStringArray(["eternal_hunt", "chameleon"])
	u.ranger_state.combo_points = 8
	var hp := u.get_current_health()
	var ap := u.current_ap
	var card := CardRegistry.get_card(CardIds.RANGER_OVERDRAWN_INSPIRATION)
	u.hand.append(card)
	_check(c.play_card(u, card, [u], {}, CardEnums.CardPlayMode.COMBO), "play")
	_check(u.ranger_state.inspiration_draws.size() == 4 and u.ranger_state.combo_points == 0, "track four draws, extra combo")
	_check(u.current_ap == ap + 2 and u.get_current_health() == hp - 3, "milestone")
	_check(u.hand.any(func(item): return item.card_id == CardIds.RANGER_HUNT_MOMENT), "finisher")
	var pursuit := CardRegistry.get_card(CardIds.RANGER_SEAMLESS_PURSUIT)
	_check(not pursuit.effect.requires_ordered_discard_choice({"user": u, "play_mode": CardEnums.CardPlayMode.COMBO}), "no discard")
	u.character_state.learned_talents = PackedStringArray(["moon_favor"])
	BattleTalentRules.collect(u, ["moon_favor"])
	c.resolution_runner.resolve_effect_queue()
	_check(c.consume_ranger_stealth_for_attack(u) >= 1.5 and u.is_stealthed(), "first attack retains stealth")
	_check(c.consume_ranger_stealth_for_attack(u) >= 1.5 and not u.is_stealthed(), "second breaks")


func _extra_turn() -> void:
	var c := _new()
	var u := c.current_unit
	u.character_state.learned_talents = PackedStringArray(["endless_hunt"])
	u.set_current_health(1)
	_check(not RangerTalentRules.hunt(c, u), "cannot self kill")
	u.set_current_health(13)
	var round_before := c.battle_round
	var index := c.current_turn_index
	var turn := u.turn_serial
	_check(RangerTalentRules.hunt(c, u) and u.get_current_health() == 7, "pay half rounded down")
	_check(not RangerTalentRules.hunt(c, u), "once")
	u.current_ap = 0
	var hand := u.hand.size()
	c.end_current_turn()
	_check(c.current_unit == u and u.turn_serial == turn + 1 and c.current_turn_index == index and c.battle_round == round_before, "same round")
	_check(u.hand.size() > hand and u.current_ap == u.get_max_ap(c.config) and not RangerTalentRules.can_hunt(c, u), "extra full turn")


func _goddess(heavy: bool) -> void:
	var c := _new()
	var u := c.current_unit
	var e := c.enemy_units[0]
	e.enemy_state.fixed_max_health_override = 1000
	e.set_current_health(400)
	u.character_state.weapon_equipment = load("res://resources/items/ranger_sea_dragon_pair.tres" if heavy else "res://resources/items/ranger_beloved_pair.tres").duplicate(true)
	u.equipment_runtime_states.clear()
	u.notify_equipment_battle_started({"controller": c})
	c.resolve_effect_queue()
	var runtime := u.get_equipment_runtime_state(u.character_state.weapon_equipment)
	var hits := []
	c.basic_attack_triggered.connect(func(ctx):
		hits.append({"beloved_final": ctx.get("beloved_final", false), "goddess_followup": ctx.get("goddess_followup", false)}))
	e.set_hex_cell(Vector2i(5, 4), c.map_data)
	var pillar := c.spawn_battle_object(BattleObjectDefinition.Kind.UNSTABLE_PILLAR, Vector2i(3, 4))
	if pillar == null:
		pillar = c.spawn_battle_object(BattleObjectDefinition.Kind.UNSTABLE_PILLAR, Vector2i(4, 4))
	_check(pillar != null and not c.can_basic_attack_target(u, e, u.cell, "paired"), "blocked before")
	u.character_state.learned_talents = PackedStringArray(["hunt_goddess"])
	_check(u.is_flying() and c.can_basic_attack_target(u, e, u.cell, "paired"), "thrown range")
	if not heavy:
		runtime.set_data("preloaded_ammo", [{"final": true}])
	var ap := u.current_ap
	_check(c.basic_attack(u, e, "paired"), "ranged")
	_check(u.current_ap == ap - c.config.basic_attack_ap_cost and hits.size() == 2, "exactly two strikes one cost")
	_check(not u.can_use_attack_mode("paired"), "cooldown or broken")
	if not heavy and hits.size() == 2:
		var final := 0
		var follow := 0
		for ctx in hits:
			if ctx.get("beloved_final", false):
				final += 1
			if ctx.get("goddess_followup", false) and not ctx.get("beloved_final", false):
				follow += 1
		_check(final == 1 and follow == 1 and u.is_stealthed() and runtime.get_data("preloaded_ammo").is_empty(), "only original is final")
	c.battle_objects.clear()
	e.set_hex_cell(Vector2i(3, 4), c.map_data)
	u.set_current_health(2)
	var before := e.get_current_health()
	c.push_action_frame(BattleActionFrame.create(func(): c.perform_strike(u, e, null, "近战", "weapon")))
	_check(hits.size() == 4 and u.get_current_health() == mini(u.get_max_health(), 2 + before - e.get_current_health()), "independent melee and lifesteal")
	c.push_action_frame(BattleActionFrame.create(func(): c.perform_strike(u, e, null, "近战", "weapon")))
	_check(hits.size() == 5, "once per weapon")
