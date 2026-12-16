extends Node

## 主祭战通过声明和正常 AI 执行验证开场、扣血及预警，不直接调用卡牌效果。
var failures := 0
var behavior := TacticalEnemyBehavior.new()


func _ready() -> void:
	_link()
	_heal()
	_water()
	_wave()
	print("CHAPTER_ONE_BOSS: %d failures" % failures)
	get_tree().quit(failures)


func _new() -> BattleController:
	var c := EnemyReworkFixture.create([&"high_priest", &"fish_champion", &"fish_guard"])
	var t := c.player_units[0]
	c.player_units.assign([t])
	c.units.assign([t, c.enemy_units[0], c.enemy_units[1], c.enemy_units[2]])
	c._rebuild_turn_order()
	ChapterOneEnemyRules.on_battle_started(c)
	return c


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


func _link() -> void:
	for shares in [[1, 0, 0], [1, 1, 0], [1, 1, 1], [2, 2, 2], [6, 2, 2]]:
		var c := _new()
		var p := c.current_unit
		p.gain_armor(2)
		c.apply_damage(c.player_units[0], p, 2 + shares[0] + shares[1] + shares[2])
		for i in 3:
			var t := c.enemy_units[i]
			_expect(t.get_max_health() - t.get_current_health() == shares[i], "share after armor " + str(shares))
	var c := _new()
	var p := c.current_unit
	var ally := c.enemy_units[1]
	var guard := c.enemy_units[2]
	var damage := ally.get_damage_bonus()
	p.gain_armor(3)
	c.push_action_frame(BattleActionFrame.create(func(): c.lose_life(p, guard, 99)))
	_expect(p.get_current_health() == p.get_max_health() - 5 and p.get_armor_stacks() == 3, "backlash preserves armor")
	c.apply_damage(ally, p, 13)
	_expect(ally.get_current_health() == ally.get_max_health() - 2, "dead member excluded")
	c.push_action_frame(BattleActionFrame.create(func(): c.lose_life(p, p, 100)))
	_expect(not ally.has_status("soul_link") and ally.get_damage_bonus() == damage - 1, "priest death ends link and bonus")


func _heal() -> void:
	var c := _new()
	var p := c.current_unit
	var a := c.enemy_units[1]
	var b := c.enemy_units[2]
	a.set_current_health(8)
	b.set_current_health(15)
	_expect(_weights(c).get(&"lake_heal") == 12, "wounded heal")
	_declare(c, &"lake_heal")
	a.set_current_health(a.get_max_health() - 1)
	_expect(_step(c) and a.get_current_health() == a.get_max_health() and b.get_current_health() == 15, "committed target")
	_expect(p.get_current_health() == p.get_max_health() - 8 and p.current_ap == 2, "whole sacrifice")
	_declare(c, &"lake_heal")
	p.set_current_health(8)
	_step(c)
	_expect(b.get_current_health() == 15 and p.get_current_health() == 8, "insufficient sacrifice")


func _water() -> void:
	var c := _new()
	var a := c.enemy_units[1]
	var t := c.player_units[0]
	a.set_hex_cell(Vector2i(6, 5), c.map_data)
	_expect(_weights(c).get(&"lake_spring") == 12, "spring hits enemy and covers ally")
	_declare(c, &"lake_spring")
	var hp := t.get_current_health()
	_expect(_step(c) and hp - t.get_current_health() == 3, "spring center damage")
	_expect(BattleCombatConditions.on_water(c, a.cell) and BattleCombatConditions.on_water(c, t.cell), "water spread")
	_expect(_weights(c).get(&"lake_bless") == 10, "one wet ally")
	_declare(c, &"lake_bless")
	_expect(_step(c) and a.get_armor_stacks() == 3 and c.current_unit.get_armor_stacks() == 0, "bless others only")


func _wave() -> void:
	for ap in [3, 4]:
		var c := _new()
		var p := c.current_unit
		var t := c.player_units[0]
		p.turn_serial = 3
		_expect(_weights(c).keys() == [&"lake_wave"], "fourth turn forced")
		c._lock_enemy_intent(p)
		var d := p.enemy_state.intent_plan.declarations[0]
		_expect(d.warning_cells.has(t.cell), "red warning")
		var hp := t.get_current_health()
		p.set_hex_cell(Vector2i(1, 1), c.map_data)
		p.current_ap = ap
		_step(c)
		_expect(hp - t.get_current_health() == (9 if ap == 4 else 0), "fixed wave after push and AP check " + str(ap))
		p.turn_serial = 4
		_expect(not _weights(c).has(&"lake_wave"), "no retry")
		p.turn_serial = 7
		_expect(_weights(c).keys() == [&"lake_wave"], "eighth turn forced")


func _expect(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("CHAPTER_ONE_BOSS: FAIL " + label)
