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
		printerr("CATHEDRAL: FAIL " + label)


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
	_passives()
	_oracle(false)
	_oracle(true)
	_half_only()
	_awakening()
	for id in [&"paladin_press", &"paladin_double", &"paladin_guard", &"paladin_verdict"]:
		_execute(id)
	for id in CathedralMoves.MIRACLES:
		_execute(id)
	print("CATHEDRAL: %d failures" % failures)
	get_tree().quit(int(failures > 0))


func _start() -> BattleController:
	var c := _new([CathedralBattle.PALADIN])
	ChapterTwoEnemyRules.on_battle_started(c)
	c.current_unit.current_ap = 5
	c.battle_round = 1
	return c


func _break(c: BattleController, i: int) -> void:
	c.apply_object_damage(c.player_units[0], c.cathedral.pillars[i], 8)


func _kill(c: BattleController) -> void:
	c.push_action_frame(BattleActionFrame.create(Callable(BattleDeathService, "request_execution"), [c, c.player_units[0], c.current_unit]))


func _passives() -> void:
	var c := _start()
	var u := c.current_unit
	var t := c.player_units[0]
	_expect(u.get_max_health() == 75 and u.get_max_ap(c.config) == 5 and u.get_damage_reduction() == 2, "opening passives")
	_expect(not c.cathedral.altar.can_be_damaged() and c.cathedral.pillars.size() == 4, "reserved altar")
	var hp := t.get_current_health()
	c.perform_strike(u, t)
	var hit := hp - t.get_current_health()
	hp = t.get_current_health()
	c.perform_strike(u, t)
	_expect(hit == hp - t.get_current_health() + 3, "first strike only")
	u.set_current_health(60)
	ChapterTwoEnemyRules.on_turn_ended(c, u)
	_expect(u.get_current_health() == 64, "cup")
	_break(c, 1)
	_break(c, 2)
	_break(c, 3)
	ChapterTwoEnemyRules.on_turn_ended(c, u)
	_expect(u.get_current_health() == 64 and u.get_damage_reduction() == 0 and u.get_max_ap(c.config) == 4, "immediate loss")
	u.add_status(TenacityStatus.new())
	_kill(c)
	_expect(u.is_alive() and u.get_current_health() == 1 and c.enemy_units.size() == 1, "tenacity before revival")


func _oracle(twisted: bool) -> void:
	var c := _start()
	var u := c.current_unit
	_declare(c, &"paladin_guard")
	var p := u.enemy_state.intent_plan
	c.push_action_frame(BattleActionFrame.create(func():
		_break(c, 0)
		_break(c, 2)
		if twisted:
			c.apply_damage(c.player_units[0], u, 38, "half", DamageContext.fixed_metadata()), []))
	var status := u.get_status("oracle") as OracleStatus
	_expect(status.miracle == (CardIds.ENEMY_GOD_RAIN if twisted else CardIds.ENEMY_GOD_BLADES), "first broken + final health")
	if twisted:
		_expect(not EnemyIntentPresentation.area_warnings(c).is_empty(), "oracle warning")
		c.player_units[0].set_hex_cell(Vector2i(9, 5), c.map_data)
	var hp := c.player_units[0].get_current_health()
	var ap := u.current_ap
	status.on_turn_start(u, {"controller": c})
	_expect(u.enemy_state.regular_plan == p and _step(c) and u.current_ap == ap, "oracle before move, free")
	_expect((c.player_units[0].get_current_health() == hp) == twisted, "red area stays put")
	_step(c)
	_expect(u.enemy_state.intent_plan == p and not u.has_status("oracle"), "restore regular plan")
	_break(c, 1)
	_expect(not u.has_status("oracle"), "never retry")


func _half_only() -> void:
	var c := _start()
	var u := c.current_unit
	c.push_action_frame(BattleActionFrame.create(func():
		c.lose_life(u, u, 38)
		c.heal_unit(u, u, 10, "救援")))
	var status := u.get_status("oracle") as OracleStatus
	_expect(CathedralMoves.CARDS.find(status.miracle) >= 4, "crossing half by life loss triggers even if healed")
	var first := status.miracle
	_break(c, 2)
	_expect(first == status.miracle, "subsequent break cannot rewrite warning")


func _awakening() -> void:
	var c := _start()
	var p := c.current_unit
	var altar := c.cathedral.altar.cell
	c.turn_order.assign([p, c.player_units[0]])
	c.current_turn_index = 0
	c.push_action_frame(BattleActionFrame.create(func():
		BattleDeathService.request_execution(c, c.player_units[0], p)
		_break(c, 1), []))
	var u := c.enemy_units.back() as BattleUnitState
	_expect(p.is_death_confirmed() and u != p and c.phase == BattleController.Phase.BATTLE and not c._check_battle_end(), "revive before victory")
	_expect(u.cell == altar and u.get_max_health() == 98 and u.get_damage_reduction() == 2 and not c.turn_order.has(u), "fresh unit, later initiative")
	_expect(u.enemy_state.last_move_id == &"god_fall" and u.get_max_ap(c.config) == 4, "broken wing first")
	c._finish_enemy_decision_action(p, {"action_started": true})
	_expect(c.current_unit == c.player_units[0], "counter death advances turn after awakening")
	c.current_unit = u
	_expect(_weights(c).size() == 4, "one version per emblem")


func _execute(id: StringName) -> void:
	var c := _start()
	if id in CathedralMoves.MIRACLES:
		_kill(c)
		c.current_unit = c.enemy_units.back()
		if CathedralMoves.MIRACLES.find(id) >= 4:
			_break(c, CathedralMoves.MIRACLES.find(id) % 4)
	var u := c.current_unit
	var t := c.player_units[0]
	t.set_hex_cell(u.cell + Vector2i.RIGHT, c.map_data)
	u.current_ap = u.get_max_ap(c.config)
	u.set_current_health(u.get_max_health() - 20)
	var hp := u.get_current_health()
	var victim_hp := t.get_current_health()
	if id == &"god_strip":
		t.gain_armor(4)
	var move: EnemyMoveDefinition
	for m in u.enemy_state.enemy_data.moves:
		if m.move_id == id:
			move = m
	u.enemy_state.intent_plan = EnemyMovePlanner.commit(c, u, move, 2)
	if id == &"god_wing":
		_break(c, 1)
	var ap := u.current_ap
	var cost := move.base_caps[0]
	for i in 3:
		if not _step(c) or u.enemy_state.intent_plan.move_paid:
			break
	_expect(u.enemy_state.intent_plan.move_paid and u.current_ap <= ap - cost, str(id) + " actual payment")
	match id:
		&"god_shield", &"paladin_guard":
			_expect(u.get_armor_stacks() == (14 if id == &"god_shield" else 10), "armor " + str(id))
		&"god_strip":
			_expect(u.get_armor_stacks() == 4 and t.get_armor_stacks() == 0, "actual armor")
		&"god_cup":
			_expect(u.get_current_health() == hp + 12 and t.get_current_health() == victim_hp - 6, "whole cup")
		&"god_thirst":
			_expect(u.get_current_health() == hp + 6 and t.get_current_health() == victim_hp - 6, "twisted cup")
		_:
			_expect(t.get_current_health() < victim_hp, str(id) + " hit")
