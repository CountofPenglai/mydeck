extends Node

const WEAPONS := {
	"druid_brute_bear": [4, 2, 3, 1],
	"druid_wind_cheetah": [5, 3, 3, 1],
	"druid_rise_eagle": [4, 3, 2, 2],
	"druid_lantern_fire": [3, 1, 5, 2],
	"druid_dragon": [8, 1, 3, 2],
	"druid_star_firefly": [3, 3, 3, 3],
	"druid_kaleidoscope": [2, 5, 5, 2],
	"druid_double_slime": [2, 4, 6, 1],
}

var _exit_code := 0


func _ready() -> void:
	for key in WEAPONS:
		var item := load("res://resources/items/%s.tres" % key) as EquipmentData
		_check([item.base_damage, item.attack_range, item.back_face.base_damage, item.back_face.attack_range] == WEAPONS[key], "panel " + key)
	_prepare()
	_bear()
	_cheetah()
	_eagle()
	_dragon()
	_lantern()
	_refraction()
	_fireflies()
	_guardian()
	print("DRUID_WEAPONS: %d failures" % _exit_code)
	get_tree().quit(_exit_code)


func _check(ok: bool, label: String) -> void:
	if not ok:
		_exit_code += 1
		push_error("DRUID_WEAPONS: " + label)


func _fixture(name: String) -> Dictionary:
	var f := DruidExpansionFixture.make("druid_wild_shape", false)
	var u: BattleUnitState = f.u
	u.character_state.weapon_equipment = load("res://resources/items/druid_%s.tres" % name) as EquipmentData
	u.character_state.weapon_face = 0
	u.equipment_runtime_states.clear()
	u.turn_serial = 1
	f.r = u.get_equipment_runtime_state(u.character_state.weapon_equipment)
	return f


func _activate(f: Dictionary, id: String) -> bool:
	for action in f.u.get_equipment_actions({"controller":f.c}):
		if action.action_id == id:
			return f.c.activate_equipment_action(f.u, action.effect, id)
	return false


func _choose(f: Dictionary, cards: Array[CardData]) -> bool:
	return f.c.resolution_runner.submit_hand_card_choice(cards)


func _strike(f: Dictionary) -> void:
	var c: BattleController = f.c
	c.push_action_frame(BattleActionFrame.create(c.perform_strike, [f.u, f.enemy, null, "测试打击", "weapon"], 0, "武器打击", {"unit":f.u}))


func _prepare() -> void:
	for weapon in ["brute_bear", "star_firefly"]:
		var f := _fixture(weapon)
		var u: BattleUnitState = f.u
		_check(f.c.use_druid_prepare_transform(u) and u.is_druid_transformed(), "preparation changes form")
		if weapon == "brute_bear":
			_check(u.get_armor_stacks() == 2, "human mana entry before bear")
		else:
			_check(DruidFirefly.positions(f.r) == [u.cell], "human projection before transformation")


func _bear() -> void:
	var f := _fixture("brute_bear")
	var u: BattleUnitState = f.u
	for i in 2:
		u.add_card_to_mana_zone(CardData.new())
		u.battle_controller.resolve_effect_queue()
	_check(u.get_armor_stacks() == 2, "only first mana entry")
	u.gain_armor(6)
	u.set_druid_transformed(true)
	u.battle_controller.resolve_effect_queue()
	var profile := u.build_strike_profile_object()
	var before: int = f.enemy.get_current_health()
	_strike(f)
	_check(before - f.enemy.get_current_health() == profile.primary_base_damage + profile.primary_damage_bonus, "first hit uses preview")
	_check(profile.primary_damage_bonus - u.build_strike_profile_object().primary_damage_bonus == 4, "bear cap consumed")
	_check(u.get_armor_stacks() == 8, "no hand armor")


func _cheetah() -> void:
	var f := _fixture("wind_cheetah")
	var u: BattleUnitState = f.u
	var c: BattleController = f.c
	u.draw_pile.append(CardData.new())
	var start := u.cell
	var dest := start + Vector2i(-1, 0)
	BattleCardPathMovement.move_to_committed_cell(c, u, dest, 1, "第一步")
	_check(u.voluntary_steps == 1 and u.hand.size() == 1, "first step")
	BattleCardPathMovement.move_to_committed_cell(c, u, start, 1, "第二步")
	_check(u.voluntary_steps == 2 and u.hand.size() == 2, "two steps draw")
	u.set_druid_transformed(true)
	u.battle_controller.resolve_effect_queue()
	var profile := u.build_strike_profile_object()
	var before: int = f.enemy.get_current_health()
	_strike(f)
	_check(before - f.enemy.get_current_health() == (profile.primary_base_damage + profile.primary_damage_bonus) * 2, "chase once after form change")


func _eagle() -> void:
	var f := _fixture("rise_eagle")
	var u: BattleUnitState = f.u
	_check(_activate(f, "updraft") and _choose(f, []), "cancel stores nothing")
	_check(_activate(f, "updraft") and _choose(f, [f.card]), "choose real hand card")
	_check(u.mana_zone.has(f.card) and u.get_available_mana() == 1 and not _activate(f, "updraft"), "updraft limit")
	u.set_druid_transformed(true)
	u.battle_controller.resolve_effect_queue()
	_check(u.is_flying() and u.get_attack_range() == 3, "eagle range")
	u.add_card_to_mana_zone(CardData.new())
	u.battle_controller.resolve_effect_queue()
	u.add_card_to_mana_zone(CardData.new())
	u.battle_controller.resolve_effect_queue()
	_check(u.get_attack_range() == 4, "eagle cap")


func _dragon() -> void:
	var f := _fixture("dragon")
	var u: BattleUnitState = f.u
	u.gain_temporary_mana(6)
	_check(f.r.get_counter("age") == 0 and u.pay_mana(6), "only spent mana counts")
	u.battle_controller.resolve_effect_queue()
	u.set_druid_transformed(true)
	u.battle_controller.resolve_effect_queue()
	var p := u.build_strike_profile_object()
	_check(u.get_armor_stacks() == 5 and p.primary_base_damage == 8 and p.offhand_base_damage == 2 and p.add_offhand, "dragon armor and dual")
	_strike(f)
	_check(u.cell_distance_to(f.enemy) == 2, "tail pushes")
	u.set_druid_transformed(false)
	u.battle_controller.resolve_effect_queue()
	_check(f.r.get_counter("age") == 0, "age reset")


func _lantern() -> void:
	var f := _fixture("lantern_fire")
	var u: BattleUnitState = f.u
	var c: BattleController = f.c
	_check(not DruidLantern.accepts(CardRegistry.get_card(CardIds.DRUID_ROOTED_INSIGHT)), "insight cannot fuel the lantern")
	var cards: Array[CardData] = [f.card]
	for i in 3:
		if i > 0:
			cards.append(CardRegistry.get_card(CardIds.DRUID_VERDANT_STRIKE))
			u.hand.append(cards[i])
		_check(_activate(f, "fuel") and _choose(f, [cards[i]]), "load fuel %d" % i)
		_check(not _activate(f, "fuel"), "one per turn")
		u.turn_serial += 1
	_check(u.outside_cards.size() == 3 and u.exiled_pile.is_empty() and u.get_available_mana() == 6, "fuel outside")
	u.set_druid_transformed(true)
	u.battle_controller.resolve_effect_queue()
	var hp := u.get_current_health()
	var before: int = f.enemy.get_current_health()
	c.push_action_frame(BattleActionFrame.create(_double_attack, [c, f.enemy, u], 0, "一次双击"))
	_check(u.get_current_health() == hp and f.enemy.get_current_health() < before, "counter even absorbed")
	_check(u.discard_pile.has(cards[0]) and DruidLantern.fuel(f.r) == cards.slice(1), "FIFO once")
	_check(c.surface_state.get_element(f.enemy.cell) == BattleSurfaceState.Element.FIRE, "counter fire")
	u.mark_temporary_card(cards[1], 0, true, true)
	u.exile_expiring_temporary_cards(c)
	_check(DruidLantern.fuel(f.r) == [cards[2]] and u.outside_cards.size() == 1, "expire in lantern")


func _double_attack(c: BattleController, enemy: BattleUnitState, target: BattleUnitState) -> void:
	for i in 2:
		c.apply_damage(enemy, target, 1, "命中", {"attack":true})


func _refraction() -> void:
	var f := _fixture("kaleidoscope")
	var u: BattleUnitState = f.u
	var c: BattleController = f.c
	_check(c.play_card(u, f.card, []), "moon")
	_check(u.hand.size() == 1, "first copy")
	if u.hand.size() != 1:
		return
	var copy := u.hand[0]
	_check(copy != f.card and u.should_exile_card_after_play(copy) and u.get_card_ap_cost(copy) == 1, "fresh cost")
	var other := CardRegistry.get_card(CardIds.DRUID_WILD_SHAPE)
	u.hand.append(other)
	_check(c.play_card(u, other, []) and _choose(f, []), "dawn")
	_check(u.hand.size() == 2 and u.get_card_ap_cost(copy) == 0, "old copy reduced before new")
	var second := u.hand.back() as CardData
	_check(c.play_card(u, copy, []) and _choose(f, []), "copy may transform")
	_check(u.hand.size() == 1 and u.exiled_pile.has(copy) and u.get_card_ap_cost(second) == 0, "no third copy")
	u.move_hand_card_to_mana(second)
	u.exile_expiring_temporary_cards(c)
	_check(u.mana_zone.is_empty() and u.exiled_pile.has(second) and u.druid_state.remaining(second) == 0, "expire mana")


func _fireflies() -> void:
	var skip := _fixture("star_firefly")
	var sc: BattleController = skip.c
	var su: BattleUnitState = skip.u
	for i in 7:
		su.draw_pile.append(CardData.new())
	sc.push_action_frame(BattleActionFrame.create(sc._resolve_draw_phase, [su], 0, "放弃存牌"))
	var size := su.hand.size()
	_check(_choose(skip, []) and su.hand.size() == size and su.mana_zone.is_empty(), "decline without redraw")
	var f := _fixture("star_firefly")
	var u: BattleUnitState = f.u
	var c: BattleController = f.c
	for i in 6:
		u.draw_pile.append(CardData.new())
	c.push_action_frame(BattleActionFrame.create(c._resolve_draw_phase, [u], 0, "抽牌阶段"))
	var chosen := u.hand.back() as CardData
	_check(not _choose(f, [f.card]) and _choose(f, [chosen]), "phase-only selection")
	_check(u.mana_zone.has(chosen) and not c.resolution_runner.has_pending_hand_card_choice() and u.draw_pile.size() + u.hand.size() == 6, "draw once")
	u.add_card_to_mana_zone(CardData.new())
	u.battle_controller.resolve_effect_queue()
	_check(DruidFirefly.positions(f.r) == [u.cell], "one per cell")
	var first := u.cell
	for point in [Vector2i(3, 4), Vector2i(4, 3), Vector2i(4, 5)]:
		u.set_hex_cell(point, c.map_data)
		u.add_card_to_mana_zone(CardData.new())
		u.battle_controller.resolve_effect_queue()
	_check(DruidFirefly.positions(f.r).size() == 3 and not DruidFirefly.positions(f.r).has(first), "replace oldest")
	u.set_hex_cell(first, c.map_data)
	_check(_activate(f, "exchange_0") and u.cell == Vector2i(3, 4), "exchange")
	u.set_druid_transformed(true)
	u.battle_controller.resolve_effect_queue()
	var p := u.build_strike_profile_object()
	var before: int = f.enemy.get_current_health()
	_strike(f)
	var expected := p.primary_base_damage + p.primary_damage_bonus + p.offhand_base_damage + p.offhand_damage_bonus + 3
	_check(p.add_offhand and before - f.enemy.get_current_health() == expected, "one volley for paired strike")


func _guardian() -> void:
	var f := _fixture("double_slime")
	var u: BattleUnitState = f.u
	var c: BattleController = f.c
	u.notify_equipment_battle_started({"controller":c})
	u.battle_controller.resolve_effect_queue()
	var guard := f.r.get_data("guardian") as DruidGuardian
	_check(guard != null and guard.has_status("druid_root") and guard.get_max_health() == ceili(u.get_max_health() * 0.5), "rooted summon")
	if guard == null:
		return
	_check(GuardStatus.receiver(c, f.enemy, u) == guard and GuardStatus.receiver(c, f.enemy, u) == u, "guard once")
	c._rebuild_turn_order()
	_check(not c.turn_order.has(guard) and c.get_opposing_units(f.enemy).has(guard), "targetable without extra turn")
	u.discard_pile.append(CardData.new())
	_check(_activate(f, "seep") and u.mana_zone.size() == 1, "seep")
	var before := u.cell
	var other := guard.cell
	u.set_druid_transformed(true)
	u.battle_controller.resolve_effect_queue()
	_check(guard.cell == before and u.cell == other, "atomic exchange")
	guard.set_current_health(1)
	_strike(f)
	_check(guard.get_current_health() == 3, "heal once")
	guard.set_current_health(0)
	u.set_druid_transformed(false)
	u.battle_controller.resolve_effect_queue()
	_check(u.cell == other and not guard.is_alive(), "no revival")
