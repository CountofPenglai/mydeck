extends Node

var failures := 0


func _ready() -> void:
	_sun_moon()
	_orbit()
	_unity()
	_burn()
	_world_tree()
	_surge()
	print("TALENT_DRUID: %d failures" % failures)
	get_tree().quit(failures)


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("TALENT_DRUID: FAIL " + label)


func _fixture(key: String, talent: String) -> Dictionary:
	var f := DruidExpansionFixture.make(key, false)
	f.u.turn_serial = 1
	f.u.character_state.learned_talents = PackedStringArray([talent])
	return f


func _sun_moon() -> void:
	var f := _fixture("druid_wild_shape", "sun_moon")
	var u: BattleUnitState = f.u
	var c: BattleController = f.c
	var runner := c.resolution_runner
	var first: CardData = f.card
	var second := CardRegistry.get_card(CardIds.DRUID_WILD_SHAPE)
	var third := CardRegistry.get_card(CardIds.DRUID_WILD_SHAPE)
	var moon := CardData.Guidance.MOON
	var dawn := CardData.Guidance.DAWN
	var human_range := u.get_attack_range()
	u.character_state.learned_talents.clear()
	_check(human_range == u.get_attack_range(), "sun moon does not extend human reach")
	u.character_state.learned_talents.append("sun_moon")
	u.discard_pile.append(second)
	_check(c.play_card(u, first, []), "moon starts a search")
	var choice := runner.get_pending_hand_card_choice() as BattleCardChoiceState
	_check(choice != null and "每个自身回合" in choice.prompt, "search prompt reflects talent")
	_check(runner.submit_hand_card_choice([second]), "moon retrieves dawn")
	_check(not DruidGuidance.can_retrieve(u, moon) and DruidGuidance.can_retrieve(u, dawn), "dawn and moon have separate limits")
	var bonus := BattleTalentRules.damage_bonus(u)
	var reduction := u.get_damage_reduction()
	u.character_state.learned_talents.clear()
	_check(bonus == BattleTalentRules.damage_bonus(u) and reduction == u.get_damage_reduction(), "sun moon does not modify beast damage or protection")
	u.character_state.learned_talents.append("sun_moon")
	u.draw_pile.append(CardRegistry.get_card(CardIds.DRUID_ROCKFALL))
	u.draw_pile.append(CardRegistry.get_card(CardIds.DRUID_ROCKFALL))
	u.draw_pile.append(CardRegistry.get_card(CardIds.DRUID_ROCKFALL))
	_check(c.play_card(u, second, []) and runner.submit_hand_card_choice([first]), "dawn retrieves moon")
	var rules := first.get_resolution_rules_for_context({"user": u})
	_check("每个自身回合各可成功检索1次" in rules and "已用完" in rules, "spent search in detailed rules")
	_check(c.play_card(u, first, []) and u.is_druid_transformed() and not runner.has_pending_hand_card_choice(), "same turn moon changes form without searching")
	u.hand.append(third)
	_check(c.play_card(u, third, []) and not u.is_druid_transformed() and not runner.has_pending_hand_card_choice(), "different card shares spent dawn")
	f.enemy.start_turn(c.config)
	_check(not DruidGuidance.can_retrieve(u, moon) and not DruidGuidance.can_retrieve(u, dawn), "other turns do not refresh searches")
	u.start_turn(c.config)
	_check(DruidGuidance.can_retrieve(u, moon) and DruidGuidance.can_retrieve(u, dawn), "both refresh on next own turn")
	_check("已用完" not in first.get_resolution_rules_for_context({"user": u}), "rules reflect refresh")
	var next := CardRegistry.get_card(CardIds.DRUID_WILD_SHAPE)
	u.hand.append(next)
	_check(c.play_card(u, next, []) and runner.submit_hand_card_choice([first]), "moon searches again")
	_check(c.play_card(u, first, []) and runner.submit_hand_card_choice([second]), "dawn searches again")


func _orbit() -> void:
	var f := _fixture("druid_verdant_strike", "orbit")
	var u: BattleUnitState = f.u
	var c: BattleController = f.c
	var runner := c.resolution_runner
	var dawn := CardRegistry.get_card(CardIds.DRUID_VERDANT_STRIKE)
	var wrong := CardRegistry.get_card(CardIds.DRUID_ROOTED_INSIGHT)
	u.discard_pile.append(dawn)
	u.discard_pile.append(wrong)
	var hp := u.get_current_health()
	_check(c.play_card(u, f.card, [u]), "moon")
	_check(u.is_druid_transformed() and runner.has_pending_hand_card_choice() and u.get_available_mana() == 1, "body then change then search")
	_check(not runner.submit_hand_card_choice([wrong]) and runner.submit_hand_card_choice([dawn]), "opposite only")
	_check(u.hand.has(dawn) and c.get_card_ap_cost(u, dawn) == 0 and u.current_ap == 9, "first search free")
	c.surface_state.add_residue(u.cell, BattleSurfaceState.Element.WATER, c.battle_round)
	_check(c.get_card_ap_cost(u, dawn) == 0, "water alone has no AP tax")
	f.enemy.enemy_state = ChapterOneEnemyCatalog.create_enemy(&"abyss_scale", 17)
	_check(c.get_card_ap_cost(u, dawn) == 1, "orbit waives base cost only")
	c.surface_state.remove_residue(u.cell, BattleSurfaceState.Element.WATER)
	_check(c.play_card(u, dawn, [f.enemy]), "free beast strike")
	_check(not u.is_druid_transformed() and u.discard_pile.has(dawn) and u.get_available_mana() == 1, "strike then dawn")
	_check(runner.submit_hand_card_choice([f.card]), "retrieve the first awakening as moon")
	_check(c.get_card_ap_cost(u, f.card) == 0 and hp - u.get_current_health() == 2 and u.current_ap == 9, "independent allowance and hp")
	var duplicate := CardRegistry.get_card(CardIds.DRUID_VERDANT_STRIKE)
	u.discard_pile.append(duplicate)
	_check(c.play_card(u, f.card, [u]) and u.is_druid_transformed(), "second moon still changes form")
	_check(not runner.has_pending_hand_card_choice() and u.discard_pile.has(duplicate), "orbit does not grant extra searches")
	_check(c.get_card_ap_cost(u, duplicate) == 1 and hp - u.get_current_health() == 4, "only first of kind")


func _unity() -> void:
	var f := _fixture("druid_wild_shape", "unity")
	var u: BattleUnitState = f.u
	var c: BattleController = f.c
	var moon := CardRegistry.get_card(CardIds.DRUID_VERDANT_STRIKE)
	var face := {"druid_orientation":CardEnums.DruidOrientation.INVERTED}
	u.character_state.learned_talents.append("blood_moon")
	u.draw_pile.append(moon)
	u.draw_pile.append(CardRegistry.get_card(CardIds.DRUID_ROCKFALL))
	u.set_current_health(10)
	_check(c.play_card(u, f.card, [], face) and u.get_current_health() == 18, "inverse in human form")
	_check(not u.is_druid_transformed() and c.resolution_runner.submit_hand_card_choice([moon]), "no change still fetches")
	_check(u.get_available_mana() == 0 and u.hand.has(moon), "no phantom form trigger")
	u.character_state.learned_talents.clear()
	_check(not c.play_card(u, moon, [f.enemy], face), "face requires talent")
	u.character_state.learned_talents.append("unity")
	_check(c.play_card(u, moon, [f.enemy], face) and not u.is_druid_transformed() and u.get_armor_stacks() >= 4, "inverse uses human weapon")
	_check(not c.resolution_runner.has_pending_hand_card_choice() and u.discard_pile.has(f.card), "return instinct and beast strike share the same dawn search")


func _burn() -> void:
	var f := _fixture("druid_moonlit_mend", "burn_forest")
	var u: BattleUnitState = f.u
	var c: BattleController = f.c
	u.current_ap = 0
	var fuel := CardData.new()
	u.add_card_to_mana_zone(fuel)
	var opts := {"burn_card":fuel,"pay_resonance":true}
	_check(c.can_play_card_with_mode(u, f.card, CardEnums.CardPlayMode.NORMAL), "affordable via burn")
	_check(not c.play_card(u, f.card, [f.enemy], opts) and u.mana_zone.has(fuel), "cannot spend fuel twice")
	u.pay_mana(1)
	u.gain_temporary_mana(1)
	_check(c.play_card(u, f.card, [f.enemy], opts), "empty fuel plus resonance")
	_check(u.current_ap == 0 and u.get_available_mana() == 0 and u.exiled_pile.has(fuel), "exiled")
	var curse := CardRegistry.get_card(CardIds.CURSE_INDUSTRY_DEVOTION)
	u.add_card_to_mana_zone(curse)
	u.hand.append(f.card)
	_check(not c.play_card(u, f.card, [f.enemy], {"burn_card":curse}) and u.mana_zone.has(curse), "reject curse")


func _world_tree() -> void:
	var f := _fixture("druid_rooted_insight", "world_tree")
	var u: BattleUnitState = f.u
	var ally: BattleUnitState = f.c.player_units[0]
	if ally == u:
		ally = f.c.player_units[1]
	ally.is_deployed = true
	var atk := ally.build_strike_profile_object("weapon").primary_damage_bonus
	var defend := ally.get_damage_reduction()
	BattleTalentRules.collect(u, ["world_tree"])
	f.c.resolution_runner.resolve_effect_queue()
	_check(not u.has_status("druid_root") and ally.has_status("druid_root") and not f.enemy.has_status("druid_root"), "allies except self")
	_check(ally.build_strike_profile_object("weapon").primary_damage_bonus == atk + 2 and ally.get_damage_reduction() == defend + 2, "weapon and defense")
	ally.remove_status("druid_root")
	_check(ally.get_damage_reduction() == defend, "aura checks live roots")
	var base := u.get_damage_bonus()
	u.add_status(DruidRootStatus.new())
	_check(u.get_damage_bonus() == base + 2, "later self root qualifies")


func _surge() -> void:
	var f := _fixture("druid_moonlit_mend", "mana_surge")
	var u: BattleUnitState = f.u
	var c: BattleController = f.c
	var opt := {"pay_resonance":true}
	_check(not c.play_card(u, f.card, [f.enemy], opt) and u.current_ap == 10, "unaffordable resonance")
	u.gain_temporary_mana(2)
	_check(c.play_card(u, f.card, [f.enemy], opt) and u.current_ap == 10, "first restores paid mana as AP")
	var next := CardRegistry.get_card(CardIds.DRUID_MOONLIT_MEND)
	u.hand.append(next)
	_check(c.play_card(u, next, [f.enemy], opt) and u.current_ap == 9, "no later refund")
