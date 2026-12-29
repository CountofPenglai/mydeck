extends Node

class DiscardController extends BattleController:
	var finished := false
	func _advance_after_turn_end_action(_unit: BattleUnitState) -> void:
		finished = true


var failures := 0


func _ready() -> void:
	var catalog := load("res://resources/card_catalog.tres") as CardCatalog
	for id in [CardIds.WARRIOR_BLOCK, CardIds.WARRIOR_HEROIC_ASSAULT, CardIds.RANGER_ROLL, CardIds.DRUID_RESCUE]:
		_check(catalog.query().any(func(card): return card.card_id == id), "catalog " + id)
	_turn()
	_tactics()
	_damage()
	_warrior()
	_ranger()
	_druid()
	print("DEFENSE_UPDATE: %d failures" % failures)
	get_tree().quit(failures)


func _check(value: bool, label: String) -> void:
	if not value:
		failures += 1
		printerr("DEFENSE_UPDATE: FAIL " + label)


func _turn() -> void:
	var c := DiscardController.new()
	c.setup(load("res://resources/battle/sample_battle_scenario.tres"))
	c.phase = BattleController.Phase.BATTLE
	var u := c.player_units[0]
	u.is_deployed = true
	u.set_hex_cell(Vector2i(2, 4), c.map_data)
	c.current_unit = u
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	_check(c.config.player_draw_count == 2, "turn draw unchanged")
	for enemy in c.enemy_units:
		_check(enemy.get_starting_hand_size(c.config) == 3 + floori(enemy.get_intelligence() / 2.0), "enemy opening hand unchanged")
	for player in c.player_units:
		_check(player.get_starting_hand_size(c.config) == 1 + floori(player.get_intelligence() / 2.0), "starting hand")
		_check(player.get_hand_limit(c.config) == 5 + floori(player.get_intelligence() / 2.0), "hand limit")
		_check(player.dash_gain(c.config) == floori(player.get_move_distance(c.config) * 0.5), "dash half")
	u.gain_armor(40)
	_check(u.get_armor_stacks() >= 40, "overflow retained")
	c.push_action_frame(BattleActionFrame.create(BattleTurnPhaseService.resolve_start, [c, u]))
	_check(u.get_armor_stacks() == u.get_armor_limit(), "trim once before start effects")
	u.hand.clear()
	var limit := u.get_hand_limit(c.config)
	for i in limit + 2:
		u.hand.append(CardRegistry.get_card(CardIds.WARRIOR_BLOCK).duplicate(true))
	var cards: Array[CardData] = [u.hand[1], u.hand[limit]]
	c.end_current_turn()
	_check(c.resolution_runner.has_pending_hand_card_choice() and not c.finished, "discard blocks end")
	_check(not c.resolution_runner.submit_hand_card_choice([cards[0]]), "cannot under-discard")
	_check(c.resolution_runner.submit_hand_card_choice(cards), "choose overflow")
	_check(c.finished and u.hand.size() == limit and u.discard_pile.has(cards[0]) and u.discard_pile.has(cards[1]), "discard then end")


func _tactics() -> void:
	for key in ["swap", "kick", "taunt"]:
		var f := WarriorWeaponTestFixture.create("heavy_greatsword")
		var u: BattleUnitState = f.u
		var t: BattleUnitState = f.e
		var target := t if key != "taunt" else null
		_check(not BattleTactics.perform(f.c, u, key, target), "unlearned " + key)
		u.character_state.learned_talents.append(key)
		_check(BattleTactics.perform(f.c, u, key, target) and u.current_ap == 9, key)
		_check(not BattleTactics.ready(f.c, u, key), "spent " + key)
		match key:
			"taunt": _check(u.has_status("taunt"), "taunt status")
			"swap": _check(u.cell == Vector2i(3, 4) and t.cell == Vector2i(2, 4), "enemy swap")
			"kick": _check(t.cell == Vector2i(4, 4), "kick one")


func _damage() -> void:
	var f := WarriorWeaponTestFixture.create("heavy_greatsword")
	var c: BattleController = f.c
	var u: BattleUnitState = f.u
	var t: BattleUnitState = f.e
	for i in 2:
		AttackDefenseStatus.grant(t, AttackDefenseStatus.REDUCTION, 2)
		AttackDefenseStatus.grant(u, AttackDefenseStatus.BONUS, 1)
	c.push_action_frame(BattleActionFrame.create(func():
		c.apply_damage(u, t, 3, "fixed", DamageContext.fixed_metadata({"attack": true}))
		c.apply_damage(u, t, 8, "one", {"attack": true})
		c.apply_damage(u, t, 8, "two", {"attack": true})))
	_check(t.get_current_health() == 985 and not t.has_status(AttackDefenseStatus.REDUCTION), "entire action +2 -4, fixed ignores both")
	AttackDefenseStatus.grant(u, AttackDefenseStatus.WEAKEN)
	AttackDefenseStatus.grant(u, AttackDefenseStatus.WEAKEN)
	c.push_action_frame(BattleActionFrame.create(func(): c.apply_damage(u, t, 9, "new", {"attack": true})))
	_check(t.get_current_health() == 980, "weaken floors once without stacking")


func _warrior() -> void:
	for id in [CardIds.WARRIOR_BLOCK, CardIds.WARRIOR_SHRUG, CardIds.WARRIOR_HOLD_LINE, CardIds.WARRIOR_PARRY, CardIds.WARRIOR_HEROIC_ASSAULT]:
		var f := WarriorWeaponTestFixture.create("heavy_greatsword")
		var u: BattleUnitState = f.u
		var card := CardRegistry.get_card(id)
		u.hand.assign([card])
		u.draw_pile.assign([CardRegistry.get_card(CardIds.BATTLE_SLAM)])
		var targets := [u]
		var forecast: BattleDamagePreview.Result
		if id in [CardIds.WARRIOR_PARRY, CardIds.WARRIOR_HEROIC_ASSAULT]:
			WarriorStanceService.enter_stance(f.c, u)
		if id == CardIds.WARRIOR_HEROIC_ASSAULT:
			f.e.set_hex_cell(Vector2i(6, 4), f.c.map_data)
			var ally: BattleUnitState = f.c.player_units[1]
			ally.is_deployed = true
			ally.set_hex_cell(Vector2i(4, 4), f.c.map_data)
			targets = [f.e.cell]
			var context := {"controller": f.c, "card": card, "user": u}
			var line := card.effect.preview_charge(context, f.e.cell)
			forecast = BattleDamagePreview.charge(context, f.e, line)
			_check(forecast.hits.size() == 2, "preview charge and sweep")
		_check(f.c.play_card(u, card, targets), card.card_name)
		match id:
			CardIds.WARRIOR_BLOCK: _check(u.get_armor_stacks() == 7, "block armor")
			CardIds.WARRIOR_SHRUG: _check(u.get_armor_stacks() == 8 and u.hand.size() == 1, "shrug")
			CardIds.WARRIOR_HOLD_LINE: _check(u.has_status("opportunity") and u.has_status(AttackDefenseStatus.COUNTER), "two reactions")
			CardIds.WARRIOR_PARRY: _check(u.has_status("block") and u.hand.size() == 1 and not WarriorStanceService.has_stance(u), "parry")
			CardIds.WARRIOR_HEROIC_ASSAULT:
				_check(u.cell == Vector2i(7, 4) and not WarriorStanceService.has_stance(u) and f.e.get_current_health() == forecast.health, "charge plus sweep match preview")
				_check(f.c.player_units[1].cell == Vector2i(4, 4), "allies can be crossed without pushing")


func _ranger() -> void:
	var f := WarriorWeaponTestFixture.create("heavy_greatsword")
	var c: BattleController = f.c
	var u: BattleUnitState
	for member in c.player_units:
		if member.is_ranger():
			u = member
	c.current_unit = u
	u.current_ap = 10
	u.is_deployed = true
	u.set_hex_cell(Vector2i(4, 4), c.map_data)
	for combo in [4, 5]:
		var card := CardRegistry.get_card(CardIds.RANGER_LIGHT_STEP)
		u.hand.assign([card])
		u.draw_pile.assign([CardRegistry.get_card(CardIds.RANGER_ROLL)])
		u.ranger_state.combo_points = combo
		_check(c.play_card(u, card, [u]), "light step")
		_check(u.get_armor_stacks() == 0 and u.hand.size() == 1 and u.hand[0].card_id == CardIds.RANGER_ROLL, "light step draws one without armor")
		_check(u.bonus_movement == combo - 3, "light step adds one movement")
		_check(AttackDefenseStatus.amount(u, AttackDefenseStatus.REDUCTION) == (3 if combo == 5 else 0), "use combo before play")
	var health := u.get_current_health()
	c.push_action_frame(BattleActionFrame.create(func():
		c.apply_damage(f.e, u, 5, "first", {"attack": true})
		c.apply_damage(f.e, u, 5, "second", {"attack": true})))
	_check(health - u.get_current_health() == 4 and not u.has_status(AttackDefenseStatus.REDUCTION), "one reduction covers both hits")
	var prediction := CardRegistry.get_card(CardIds.RANGER_PREDICTION)
	u.hand.append(prediction)
	_check(c.play_card(u, prediction, [f.e]) and f.e.has_status(AttackDefenseStatus.WEAKEN), "prediction")
	var roll := CardRegistry.get_card(CardIds.RANGER_ROLL)
	u.hand.assign([roll])
	_check(c.play_card(u, roll, [Vector2i(5, 4)]) and u.has_status(AttackDefenseStatus.BONUS), "roll")


func _druid() -> void:
	for inverse in [false, true]:
		for name in ["druid_bark", "druid_thorns", "druid_rescue", "druid_root_shelter"]:
			var f := DruidExpansionFixture.make(name, inverse)
			var u: BattleUnitState = f.u
			var other: BattleUnitState = f.c.player_units[0]
			other.is_deployed = true
			other.set_hex_cell(Vector2i(2, 4), f.c.map_data)
			var t := u if inverse else other
			t.set_current_health(t.get_max_health() - 5)
			var targets := [t]
			var extra := {}
			if name == "druid_bark":
				u.gain_mana(1)
				extra.pay_resonance = true
			if name == "druid_rescue":
				if inverse:
					targets = [Vector2i(3, 4)]
				else:
					extra.landing_cell = Vector2i(3, 4)
			if name == "druid_root_shelter":
				other.add_status(DruidRootStatus.new())
			_check(f.c.play_card(u, f.card, targets, extra), name + str(inverse))
			match name:
				"druid_bark": _check(t.get_armor_stacks() == (7 if inverse else 4) and t.get_current_health() == t.get_max_health() - 3, "bark resonance")
				"druid_thorns": _check(t.get_armor_stacks() == (7 if inverse else 5) and t.has_status(AttackDefenseStatus.SPINES if inverse else AttackDefenseStatus.THORN), "thorns")
				"druid_rescue": _check(t.cell == Vector2i(3, 4) and t.get_armor_stacks() == (11 if inverse else 5) and (not inverse or u.has_status("guard")), "rescue")
				"druid_root_shelter": _check(t.get_armor_stacks() == (6 if inverse else 10) and (not inverse or other.has_status(AttackDefenseStatus.SYMBIOSIS)), "roots")
