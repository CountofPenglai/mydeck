extends Node

## 按公开招式驱动实际执行，验证受击归属、声明间隔、武器切换与真实费用。
var failures := 0
var behavior := TacticalEnemyBehavior.new()


func _weights(c: BattleController) -> Dictionary:
	var before := c.rng.state
	var weights := {}
	for node in EnemyMovePlanner.candidates(c, c.current_unit).children:
		weights[node.node_id] = node.base_weight
	_expect(c.rng.state == before, "read-only decision")
	return weights


func _declare(c: BattleController, key: StringName) -> void:
	var u := c.current_unit
	var data := u.enemy_state.enemy_data
	var weights := data.move_weights
	data.move_weights = {key: 10}
	c._lock_enemy_intent(u)
	data.move_weights = weights
	_expect(u.enemy_state.last_move_id == key, "declaration " + key)


func _step(c: BattleController) -> bool:
	return behavior.choose_action({"controller": c}, c.current_unit).action_started


func _expect(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("BASTION: FAIL " + label)


func _new(ids: Array[StringName], distance := 1) -> BattleController:
	var c := EnemyReworkFixture.create(ids, 2)
	var t := c.player_units[0]
	t.set_hex_cell(Vector2i(3 + distance, 4), c.map_data)
	c.player_units.assign([t])
	c.units.assign([t])
	c.units.append_array(c.enemy_units)
	c._rebuild_turn_order()
	return c


func _ready() -> void:
	_knight()
	_charge()
	_slash_at_landing()
	_martin_assist()
	_banner()
	_defend()
	print("BASTION_VETERANS: %d failures" % failures)
	get_tree().quit(failures)


func _knight() -> void:
	var c := _new([&"punishment_knight"])
	var u := c.current_unit
	var t := c.player_units[0]
	_expect(u.get_max_health() == 42 and u.get_attack() == 7, "knight stats")
	var hp := t.get_current_health()
	_declare(c, &"penitent_verdict")
	var data := u.enemy_state.enemy_data
	_expect(data.portrait == ChapterTwoEnemyCatalog.get_art_texture(&"punishment_knight", "portrait"), "sealed sword")
	u.set_current_health(21)
	u.set_current_health(40)
	_expect(data.portrait == ChapterTwoEnemyCatalog.get_art_texture(&"punishment_knight", "portrait", &"broken"), "broken sword persists after healing")
	_expect(data.battle_sprite == ChapterTwoEnemyCatalog.get_art_texture(&"punishment_knight", "battle", &"broken"), "broken sword sprite")
	_expect(_step(c) and t.get_current_health() == hp - 10, "committed normal strike")
	_expect(_weights(c).has(&"penitent_sentence") and not _weights(c).has(&"penitent_verdict"), "permanent phase")
	c = _new([&"punishment_knight", &"gray_shield_guard"])
	u = c.current_unit
	t = c.player_units[0]
	u.set_current_health(19)
	t.gain_armor(30, {"controller": c})
	_declare(c, &"penitent_sentence")
	var step := u.enemy_state.intent_plan.declarations[0]
	_expect(EnemyMoveWarning.cells(c, u, step).get("tracking", false), "yellow warning")
	_expect(_step(c) and c.enemy_units[1].get_current_health() == 27 and t.get_armor_stacks() == 20, "splash after absorbed strike")
	c = _new([&"punishment_knight"], 4)
	_declare(c, &"penitent_march")
	_expect(_step(c) and c.current_unit.get_armor_stacks() == 5 and c.current_unit.cell_distance_to(c.player_units[0]) == 2, "march")


func _charge() -> void:
	for wide in [false, true]:
		var c := _new([&"punishment_knight", &"gray_shield_guard"], 3)
		var u := c.current_unit
		var t := c.player_units[0]
		if wide:
			u.set_current_health(21)
		_declare(c, &"penitent_stampede" if wide else &"penitent_ride")
		var step := u.enemy_state.intent_plan.declarations[0]
		# 宽 3 的末端半圆还接触落点前方一格和两侧前方各一格。
		_expect(step.warning_cells.has(t.cell) and step.warning_cells.size() == (15 if wide else 4), "ride preview " + str(step.warning_cells))
		if wide:
			var flank := Vector2i(5, 3)
			_expect(step.warning_cells.has(flank), "wide charge covers the flank")
			c.enemy_units[1].set_hex_cell(flank, c.map_data)
		var hp := t.get_current_health()
		var before := t.cell
		_expect(_step(c) and hp - t.get_current_health() == (15 if wide else 19) and u.current_ap == 0, "ride center and adjacent slash " + str(wide) + " damage " + str(hp - t.get_current_health()))
		_expect(c.map_data.get_distance(before, t.cell) == (2 if wide else 0), "only wide center displaced " + str(wide))
		_expect(c.enemy_units[1].get_current_health() == (23 if wide else 33), "ride side target")
		u.set_current_health(20)
		_expect(not _weights(c).has(&"penitent_stampede"), "ride shared cooldown")


func _slash_at_landing() -> void:
	for wide in [false, true]:
		var c := _new([&"punishment_knight"], 3)
		var u := c.current_unit
		var t := c.player_units[0]
		if wide:
			u.set_current_health(21)
		_declare(c, &"penitent_stampede" if wide else &"penitent_ride")
		var step := u.enemy_state.intent_plan.declarations[0]
		# 窄冲锋落空后追斩；宽冲锋末端侧翼命中后仍须追斩。
		t.set_hex_cell(Vector2i(7, 5) if wide else Vector2i(8, 4), c.map_data)
		var before := t.get_current_health()
		_expect(step.warning_cells.has(t.cell) == wide and _step(c) and before - t.get_current_health() == (17 if wide else 7) and u.current_ap == 0, "slash at landing " + str(wide))


func _banner() -> void:
	var c := _new([&"standard_bearer", &"gray_shield_guard"], 3)
	var u := c.current_unit
	var ally := c.enemy_units[1]
	var t := c.player_units[0]
	_expect(u.get_attack() == 6 and ally.get_attack() == 6 and ally.get_damage_reduction() == 1, "mobile aura")
	var threat := t.get_threat_level()
	t.gain_armor(4, {"controller": c})
	_declare(c, &"banner_signal")
	_expect(_step(c) and t.get_armor_stacks() == 0 and t.get_threat_level() == threat + 1 and t.crossfire_sources.is_empty(), "mark despite armor")
	ChapterTwoEnemyRules.on_turn_started(c,u)
	_expect(t.get_threat_level() == threat, "mark expiry")
	u.current_ap = 4
	_declare(c, &"banner_advance")
	_expect(_step(c) and u.get_armor_stacks() == 3 and ally.has_status("standard_march"), "march benefits")
	t.set_current_health(4)
	_expect(_weights(c).keys() == [&"banner_plant"], "finisher forces plant")
	u.current_ap = 4
	_declare(c, &"banner_plant")
	var data := u.enemy_state.enemy_data
	_expect(data.portrait == ChapterTwoEnemyCatalog.get_art_texture(&"standard_bearer", "portrait"), "standard still carried during declaration")
	_expect(_step(c) and not t.is_alive() and u.get_attack_range() == 1, "plant then strike")
	_expect(data.portrait == ChapterTwoEnemyCatalog.get_art_texture(&"standard_bearer", "portrait", &"sword"), "sword drawn after planting")
	_expect(data.battle_sprite == ChapterTwoEnemyCatalog.get_art_texture(&"standard_bearer", "battle", &"sword"), "drawn sword sprite")


func _defend() -> void:
	var c := _new([&"standard_bearer", &"gray_shield_guard"], 6)
	var u := c.current_unit
	var ally := c.enemy_units[1]
	BattleStandard.on_death(c, ally)
	_declare(c, &"banner_plant")
	_expect(_step(c) and u.enemy_state.active_weapon_index == 1, "plant even without a target")
	var flag := BattleStandard.placed(c, u)
	_expect(flag != null and flag.current_health == 12 and not flag.blocks_line_of_sight() and flag.blocks_movement(), "standard object")
	_expect(not _weights(c).has(&"banner_return"), "first sword turn")
	u.turn_serial += 1
	u.current_ap = 4
	_declare(c, &"banner_return")
	var ok := _step(c)
	_expect(ok and u.get_armor_stacks() == 4, "defend standard " + str([ok, u.get_armor_stacks(), u.current_ap, flag.cell, u.cell, u.enemy_state.intent_plan.declarations[0].failure_reason, u.enemy_state.action_uses]))
	u.set_current_health(0)
	_expect(ally.get_attack() == 6, "standard persists")
	flag.current_health = 0
	_expect(ally.get_attack() == 5, "standard destroyed")


func _martin_assist() -> void:
	# 4 点协攻先触发，随后骑士的每段命中获得来自马丁的 2 点协攻加成。
	for move in [&"penitent_ride", &"penitent_stampede", &"penitent_blood"]:
		var c := _new([&"punishment_knight", &"field_priest"], 3)
		var u := c.current_unit
		var owner := c.enemy_units[1]
		owner.set_hex_cell(Vector2i(1, 4), c.map_data)
		if move != &"penitent_ride":
			u.set_current_health(17)
		MartinCompanion.attach(c, owner, u)
		_declare(c, move)
		var t := c.player_units[0]
		var hp := t.get_current_health()
		var damage := {&"penitent_ride": 27, &"penitent_stampede": 21, &"penitent_blood": 13}
		_expect(_step(c) and hp - t.get_current_health() == damage[move], "assisted " + move + " damage " + str(hp - t.get_current_health()))
		_expect(MartinCompanion.at_home(c, owner) == 3 and not u.has_status("martin_companion"), "companion returned exactly once after " + move)
