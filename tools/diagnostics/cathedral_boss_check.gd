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
	_cathedral_layout()
	_passives()
	_combinations()
	_marked_grab()
	_wing_and_cups()
	_cup_interruptions()
	_interrupted_fall()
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
	c.current_unit.current_ap = 4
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
	_expect(u.get_max_health() == 97 and u.get_max_ap(c.config) == 4 and u.is_flying() and u.get_move_distance(c.config) == 5 and u.get_damage_reduction() == 2, "opening passives")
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
			c.apply_damage(c.player_units[0], u, ceili(u.get_max_health() * .5), "half", DamageContext.fixed_metadata()), []))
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
		c.lose_life(u, u, ceili(u.get_max_health() * .5))
		c.heal_unit(u, u, 10, "救援")))
	var status := u.get_status("oracle") as OracleStatus
	_expect(CathedralMoves.CARDS.find(status.miracle) >= 4, "crossing half by life loss triggers even if healed")
	var first := status.miracle
	_break(c, 2)
	_expect(first == status.miracle, "subsequent break cannot rewrite warning")


func _awakening() -> void:
	var c := _start()
	var p := c.current_unit
	p.enemy_state.danger_curses = PackedStringArray(["judgment", "martyrdom"])
	EnemyCurseRules.show_passive(p)
	_expect(p.has_status("block"), "paladin receives opening block")
	var altar := c.cathedral.altar.cell
	c.turn_order.assign([p, c.player_units[0]])
	c.current_turn_index = 0
	c.push_action_frame(BattleActionFrame.create(func():
		BattleDeathService.request_execution(c, c.player_units[0], p)
		_break(c, 1), []))
	var u := c.enemy_units.back() as BattleUnitState
	_expect(p.is_death_confirmed() and u != p and c.phase == BattleController.Phase.BATTLE and not c._check_battle_end(), "revive before victory")
	_expect(u.cell == altar and u.get_current_health() == 127 and u.get_max_health() == 254 and u.get_damage_reduction() == 2 and not c.turn_order.has(u), "fresh unit, later initiative")
	_expect(u.has_status("enemy_curse_judgment") and EnemyCurseRules.preview_strike_bonus(u, c.player_units[0]) == 3, "remains inherit danger passives")
	_expect(u.has_status("enemy_curse_martyrdom") and not u.has_status("block"), "revival does not repeat opening block")
	_expect(u.enemy_state.last_move_id == &"god_fall" and u.get_max_ap(c.config) == 4, "broken wing first")
	c._finish_enemy_decision_action(p, {"action_started": true})
	_expect(c.current_unit == c.player_units[0], "counter death advances turn after awakening")
	c.current_unit = u
	_expect(_weights(c).size() == 2, "after opening wing only shield and cup compete")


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
		# 给牵引留足三格，避免撞上圣骸，把刚夺得的护甲消耗掉。
		t.set_hex_cell(u.cell + Vector2i.RIGHT * 4, c.map_data)
		t.gain_armor(4)
	var move: EnemyMoveDefinition
	for m in u.enemy_state.enemy_data.moves:
		if m.move_id == id:
			move = m
	u.enemy_state.intent_plan = EnemyMovePlanner.commit(c, u, move, 2)
	if id == &"paladin_press":
		var press := BattleThreat.new(c, u)
		_expect(press.movement == u.walk_range(c.config) and press.steps[0].motion == &"path", "approach before press")
	var stationary := id in [&"paladin_double", &"god_wing", &"god_shield", &"god_strip", &"god_thirst"]
	if stationary:
		var threat := BattleThreat.new(c, u)
		_expect(not move.allow_opening and move.stand_after and threat.movement == 0, str(id) + " no walking")
		if id == &"paladin_double" or id == &"god_wing":
			var motion := &"charge" if id == &"paladin_double" else &"transfer"
			_expect(threat.steps[0].motion == motion, str(id) + " card displacement still visible")
		else:
			_expect(threat.steps[0].motion == &"", str(id) + " no caster displacement")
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
			_expect(u.get_armor_stacks() == (24 if id == &"god_shield" else 10), "armor " + str(id))
		&"god_strip":
			_expect(u.get_armor_stacks() == 4 and t.get_armor_stacks() == 0, "actual armor")
		&"god_cup":
			_expect(u.get_current_health() == hp + 20 and t.get_current_health() == victim_hp and c.cathedral.cups.is_empty(), "whole cup")
		&"god_thirst":
			_expect(u.get_current_health() == hp + 8 and t.get_current_health() == victim_hp - 8, "twisted cup")
		_:
			_expect(t.get_current_health() < victim_hp, str(id) + " hit")
	if stationary:
		var landing := u.cell
		for i in 4:
			if not _step(c):
				break
		_expect(u.cell == landing and u.enemy_state.intent_plan.is_finished(), str(id) + " no closing move")


func _cathedral_layout() -> void:
	var run := AdventureRunLifecycle.build_run(1196, AdventureDefinition.new())
	var entry := EnemyReworkFixture.cathedral_entry(run)
	_expect(entry.ok, "cathedral entry " + str(entry.errors))
	if not entry.ok:
		return
	var payload: Dictionary = JSON.parse_string(JSON.stringify(entry.payload))
	var snapshot: Dictionary = payload.battlefield_layout
	_expect(snapshot.template_id == "gray_cathedral" and snapshot.object_placements.size() == 8, "dedicated map and furniture persisted")
	var scenario := AdventureBattleScenarioBuilder.build(run, payload)
	_expect(scenario != null, "load saved cathedral")
	if scenario == null:
		return
	var c := BattleController.new()
	c.setup(scenario)
	var map := c.map_data
	_expect(map.get_layout_cells().size() == 129 and map.get_all_cells().size() == 127, "129 cells including two solid columns")
	_expect(map.player_deployment_cells.size() == 10 and map.enemy_spawn_cells == [Vector2i(5, 4)], "deployment and boss spawn")
	for point in [Vector2i(2, 7), Vector2i(7, 7)]:
		_expect(map.blocks_static_sight(point) and not map.is_valid_cell(point), "permanent column " + str(point))
	for point in CathedralBattle.PEWS:
		var pew := c.get_battle_object_at_cell(point)
		_expect(pew != null and pew.current_health == 4 and pew.blocks_movement(), "pew " + str(point))
	for model in ["chapel_pew", "broken_pew", "little_chalice"]:
		var mesh := BattleTerrainRenderer3D.CathedralProps.build(model)
		_expect(mesh.get_surface_count() == 1 and mesh.get_aabb().has_volume(), "map model " + model)
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	var t := c.player_units[0]
	t.is_deployed = true
	t.set_hex_cell(Vector2i(5, 8), map)
	var boss := c.enemy_units[0]
	c.current_unit = boss
	ChapterTwoEnemyRules.on_battle_started(c)
	_expect(boss.get_current_health() == 155 and boss.cell == Vector2i(5, 4), "danger zero paladin")
	_expect(c.cathedral.altar.cell == Vector2i(5, 2) and c.cathedral.altar.blocks_movement(), "altar before revival")
	for i in 4:
		_expect(c.cathedral.pillars[i].cell == CathedralBattle.ANCHORS[i] and c.cathedral.pillars[i].current_health == 8, "badge on anchor")
	var visible := CathedralMoves.press(c, boss, true)
	_expect(visible.cells.has(t.cell) and visible.target == t, "press projects legal best target")
	_kill(c)
	var remains := c.enemy_units.back() as BattleUnitState
	_expect(remains.get_current_health() == 203 and remains.get_max_health() == 406 and remains.cell == CathedralBattle.ALTAR, "revived health floored before doubling")
	_expect(remains.get_move_distance(c.config) == 6 and remains.get_max_ap(c.config) == 4, "wing movement only")
	c.current_unit = remains
	var area := CathedralMoves.blades(c, remains.cell)
	_break(c, 0)
	_expect(CathedralMoves.blades(c, remains.cell).size() < area.size(), "broken pillar removes only its own rays")
	_expect(c.get_battle_object_at_cell(CathedralBattle.ANCHORS[0]) == null, "destroyed pillar clears floor")


func _combinations() -> void:
	var c := _start()
	var u := c.current_unit
	_expect(_weights(c) == {&"paladin_press": 50.0, &"paladin_double": 30.0, &"paladin_guard": 20.0}, "opening weights")
	_declare(c, &"paladin_guard")
	_expect(_weights(c) == {&"paladin_verdict": 100.0}, "guard forces verdict")
	_declare(c, &"paladin_verdict")
	_expect(not _weights(c).has(&"paladin_guard"), "cannot guard after verdict")
	_kill(c)
	u = c.enemy_units.back()
	c.current_unit = u
	_expect(_weights(c) == {&"god_shield": 10.0, &"god_cup": 10.0}, "miracle groups after opening wing")
	_declare(c, &"god_shield")
	_break(c, 0)
	_expect(_weights(c).keys() == [&"god_rain"], "broken sword read after shield")
	_declare(c, &"god_rain")
	_expect(u.enemy_state.runtime_state.miracle_ages.cup == 2, "sword does not advance ages")


func _commit(c: BattleController, key: StringName) -> void:
	var u := c.current_unit
	u.current_ap = 4
	for move in u.enemy_state.enemy_data.moves:
		if move.move_id == key:
			u.enemy_state.intent_plan = EnemyMovePlanner.commit(c, u, move, 2)
			return
	_expect(false, "unknown move " + key)


func _marked_grab() -> void:
	for shielded in [false, true]:
		var c := _start()
		var u := c.current_unit
		var t := c.player_units[0]
		t.set_hex_cell(Vector2i(7, 4), c.map_data)
		if shielded:
			t.gain_armor(100)
		_commit(c, &"paladin_double")
		var d := u.enemy_state.intent_plan.declarations[0]
		var warning := CathedralMoves.warning(c, u, d)
		_expect(warning.grab.has(t.cell), "grab preview")
		var started := _step(c)
		_expect(started and u.current_ap == 2 and u.cell == warning.landing, "charge step and AP " + str([u.current_ap, u.cell, warning.landing]))
		_expect(u.enemy_state.intent_plan.paladin_marks.has(t.unit_id) != shielded, "mark only after losing life")
		_step(c)
		if shielded:
			_expect(t.cell == Vector2i(7, 4) and u.current_ap == 2, "armor skips throw cost")
		else:
			_expect(u.current_ap == 0 and t.cell == Vector2i(10, 4), "throw across caster two cells behind")
		_step(c)
		_expect(u.enemy_state.intent_plan.paladin_marks.is_empty(), "temporary marks cleared")

	var interrupted := _start()
	interrupted.player_units[0].set_hex_cell(Vector2i(7, 4), interrupted.map_data)
	_commit(interrupted, &"paladin_double")
	interrupted.current_unit.current_ap = 0
	var start := interrupted.current_unit.cell
	_expect(not _step(interrupted) and interrupted.current_unit.cell == start, "interrupted charge cannot walk instead")


func _wing_and_cups() -> void:
	var c := _start()
	_kill(c)
	var u := c.enemy_units.back() as BattleUnitState
	c.current_unit = u
	var t := c.player_units[0]
	t.set_hex_cell(Vector2i(5, 5), c.map_data)
	t.gain_armor(100)
	_commit(c, &"god_wing")
	var hp := t.get_current_health()
	_expect(_step(c) and t.get_current_health() == hp and u.cell_distance_to(t) == 1 and t.get_armor_stacks() == 80, "blocked spear transfers without slam")
	_commit(c, &"god_cup")
	_expect(c.cathedral.cups.size() == 3, "three cups on declaration")
	var cup := c.cathedral.cups[0]
	_expect(not cup.blocks_movement() and not cup.can_be_damaged(), "chalice passable but not attackable")
	c.apply_transfer_to_cell(t, cup.cell, "踩碎")
	_expect(not cup.is_active() and t.get_current_health() == hp, "even a fully blocked step destroys cup")
	u.set_current_health(50)
	_expect(_step(c) and u.get_current_health() == 90 and c.cathedral.cups.is_empty(), "two surviving cups")


func _cup_interruptions() -> void:
	var c := _start()
	_break(c, 3)
	_expect(c.cathedral.cups.size() == 3, "oracle places chalices at reveal")
	var old := c.cathedral.cups.duplicate()
	_kill(c)
	_expect(c.cathedral.cups.is_empty() and old.all(func(cup): return not cup.is_active()), "no oracle chalices after awakening")
	var u := c.enemy_units.back() as BattleUnitState
	c.current_unit = u
	_commit(c, &"god_thirst")
	u.set_current_health(50)
	c.player_units[0].gain_armor(5)
	_expect(_step(c) and u.get_current_health() == 53, "lifesteal excludes armor damage")
	_commit(c, &"god_thirst")
	c.player_units[0].gain_armor(100)
	_expect(_step(c) and u.get_current_health() == 53, "no lifesteal from a fully armored target")
	c = _start()
	_kill(c)
	u = c.enemy_units.back()
	c.current_unit = u
	_commit(c, &"god_cup")
	u.set_current_health(50)
	u.current_ap = 2
	_expect(not _step(c), "insufficient AP interrupts chalice healing")
	ChapterTwoEnemyRules.on_turn_ended(c, u)
	_expect(c.cathedral.cups.is_empty() and u.get_current_health() == 54, "interruption clears chalices but preserves pillar healing")


func _interrupted_fall() -> void:
	var c := _start()
	_break(c, 1)
	_kill(c)
	var u := c.enemy_units.back() as BattleUnitState
	c.current_unit = u
	u.set_hex_cell(Vector2i(2, 6), c.map_data)
	var t := c.player_units[0]
	t.set_hex_cell(Vector2i(7, 6), c.map_data)
	_commit(c, &"god_fall")
	var d := u.enemy_state.intent_plan.declarations[0]
	d.warning_direction = 0
	var first := Vector2i(4, 6)
	var trap := c.spawn_battle_object(BattleObjectDefinition.Kind.SNARE_TRAP, first)
	trap.owner = t
	trap.owner_faction = t.faction
	trap.is_trap = true

	c.spawn_battle_object(BattleObjectDefinition.Kind.SLEEPING_REMAINS, Vector2i(9, 6))
	var hp := t.get_current_health()
	u.gain_armor(100)
	var warning := CathedralMoves.warning(c, u, d)
	_expect(warning.landing == Vector2i(3, 6) and not warning.cells.has(t.cell) and trap.is_active(), "preview stops at snare boundary before pull")
	_expect(_step(c) and u.cell == first and not trap.is_active() and t.get_current_health() == hp, "snare pulls to center before distant target")
	_expect(u.get_armor_stacks() > 90, "no wall damage beyond snare")
