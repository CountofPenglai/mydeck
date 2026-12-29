extends Node

## 预警与发动使用同一敌人，分别改变位置、额外费用、坚韧及甲板占用。
var failures := 0
var behavior := TacticalEnemyBehavior.new()


func _ready() -> void:
	_ship()
	_charge()
	_wire_edge()
	_double_charge()
	_diagonal_return()
	_pull()
	_center()
	_coast()
	_hunt()
	_sink()
	_hidden_sink()
	_hide()
	_feast()
	_phase_two()
	_frenzy_timing()
	print("ABYSS_SCALE: %d failures" % failures)
	get_tree().quit(failures)


func _ship() -> void:
	var run := AdventureRunLifecycle.build_run(713519, AdventureDefinition.new())
	var room: AdventureRoomState = run.floor_state.rooms.filter(func(r): return r.room_type == AdventureEnums.RoomType.BOSS_BATTLE)[0]
	room.runtime_data.encounter = {
		"id": "abyss_scale_boss", "tier": AdventureEnums.EncounterTier.BOSS, "seed": 10,
		"enemies": ["abyss_scale"], "enemy_configs": AdventureEnemySnapshot.generate(1, ["abyss_scale"]),
	}
	room.content_revealed = true
	room.visited = true
	run.floor_state.danger = AdventureDangerService.THRESHOLDS[1] # 第二档危险增幅 20%
	var preview := AdventureEncounterPreviewService.describe(run, room)
	var entry := AdventureBattleSetupService.try_create_payload(run, room, AdventureEnums.EncounterTier.BOSS)
	_expect(entry.ok, "ship setup " + str(entry.errors))
	if not entry.ok:
		return
	var payload: Dictionary = JSON.parse_string(JSON.stringify(entry.payload))
	var layout: Dictionary = payload.battlefield_layout
	_expect(layout.template_id == "abyss_ship" and layout.terrain_cells.size() == 56 and layout.object_placements.is_empty(), "ship frozen without random clutter")
	var scenario := AdventureBattleScenarioBuilder.build(run, payload)
	_expect(scenario != null, "ship saved layout decodes")
	if scenario == null:
		return
	var c := BattleController.new()
	c.setup(scenario)
	var map := c.map_data
	var boss := c.enemy_units[0]
	_expect(preview.enemies[0].max_health == 327 and boss.get_current_health() == preview.enemies[0].max_health, "second danger tier preview and deployed health")
	_expect(preview.enemies[0].damage_bonus_percent == 45 and boss.enemy_state.danger_damage_bonus_percent == 45, "second danger tier preview and deployed damage")
	_expect(map.get_layout_cells().size() == 72 and map.get_all_cells().size() == 66, "ship outline")
	_expect(map.player_deployment_cells.size() == 10 and map.enemy_spawn_cells == [Vector2i(8, 2)], "deployment zones")
	for cell in map.get_all_cells():
		var deck := cell.y in [3, 4, 5] and cell.x >= 4 and cell.x <= (7 if cell.y == 4 else 6)
		_expect(map.is_player_deployment_cell(cell) == deck and c.surface_state.get_terrain(cell) == (BattleSurfaceState.Terrain.NONE if deck else BattleSurfaceState.Terrain.ABYSS), "deck and abyss visible before deployment " + str(cell))
	for reef in [Vector2i(6, 1), Vector2i(3, 2), Vector2i(8, 6), Vector2i(3, 7), Vector2i(4, 7), Vector2i(4, 8)]:
		_expect(map.get_cell_kind(reef) == BattleMapData.CellKind.SOLID and map.blocks_static_sight(reef), "reef " + str(reef))
	var u := c.enemy_units[0]
	var t := c.player_units[0]
	_expect(u.cell == Vector2i(8, 2) and c.deploy_player_unit_at_cell(t, Vector2i(6, 4)), "C9 and E7")
	var charge := BattleHexCharge.towards(c, u, t, 6)
	_expect(not charge.reef and charge.cells.has(t.cell) and charge.path.back() == Vector2i(4, 6), "C9 strikes E7 on the way to G5 " + str(charge.path))
	t.set_hex_cell(Vector2i(5, 3), map)
	charge = BattleHexCharge.towards(c, u, t, 6)
	_expect(not charge.reef and charge.cells.has(t.cell) and charge.path.back() == Vector2i(3, 4), "C9 tracks D6 without snapping to C4 " + str(charge.path))
	u.set_hex_cell(Vector2i(7, 2), map)
	t.set_hex_cell(Vector2i(6, 4), map)
	charge = BattleHexCharge.towards(c, u, t, 6)
	_expect(charge.reef and charge.path.back() == Vector2i(5, 6), "C8 toward E7 hits southern reef")
	c.surface_state.set_terrain(t.cell, BattleSurfaceState.Terrain.ABYSS)
	var restart := AdventureBattleScenarioBuilder.build(run, payload)
	_expect(restart.map_data.terrain_cells.size() == 56 and restart.authored_enemy_spawn_cells == [Vector2i(8, 2)], "sinking does not modify saved layout")


func _new() -> BattleController:
	var c := EnemyReworkFixture.create([&"abyss_scale"])
	var t := c.player_units[0]
	c.player_units.assign([t])
	c.units.assign([t, c.current_unit])
	c._rebuild_turn_order()
	# 招式单测沿用空白长方形场地，专属战场由入场集成检查覆盖。
	for cell in c.map_data.get_all_cells():
		if not c.map_data.is_player_deployment_cell(cell):
			c.surface_state.set_terrain(cell, BattleSurfaceState.Terrain.ABYSS)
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


func _charge() -> void:
	var c := _new()
	var u := c.current_unit
	var t := c.player_units[0]
	c.map_data.layout_rows = PackedStringArray(["............", "............", "............", "............", "........#...", "............", "............", "............", "............"])
	t.set_hex_cell(Vector2i(6, 5), c.map_data)
	_declare(c, &"abyss_charge")
	var d := u.enemy_state.intent_plan.declarations[0]
	t.set_hex_cell(Vector2i(6, 4), c.map_data)
	var area := EnemyMoveWarning.cells(c, u, d)
	_expect(area.get("tracking", false) and area.cells.back() == Vector2i(7, 4), "charge tracks up to reef")
	var hp := t.get_current_health()
	_expect(_step(c) and u.cell == Vector2i(7, 4), "cross target and stop before reef")
	_expect(u.get_current_health() == u.get_max_health() - 6 and hp - t.get_current_health() == 10, "reef damage and hit")
	_expect(not _step(c) and u.current_ap == 2, "reef damages charger, no further attack")
	_expect(_weights(c).get(&"abyss_charge") == 5, "repeat penalty")


func _coast() -> void:
	var c := _new()
	var u := c.current_unit
	var t := c.player_units[0]
	u.set_hex_cell(Vector2i(7, 4), c.map_data)
	t.set_hex_cell(Vector2i(10, 4), c.map_data)
	var before := t.get_current_health()
	u.enter_stealth()
	_declare(c, &"abyss_charge")
	_expect(_weights(c).get(&"abyss_charge") == 10, "hidden branch ignores repeat penalty")
	_expect(EnemyMovePosition.reserve(c, u, u.enemy_state.intent_plan.move, 4) == 3, "solo reserve includes both charges")
	_expect(_step(c) and u.cell == Vector2i(11, 4), "coast is not a reef")
	_expect(before - t.get_current_health() == 15 and not u.is_stealthed(), "ambush charge")
	_expect(_step(c) and u.current_ap == 1 and u.enemy_state.intent_plan.declarations.size() == 2, "return even with one opponent")


func _pair() -> BattleController:
	var c := EnemyReworkFixture.create([&"abyss_scale"])
	var t := c.player_units[0]
	var other := c.player_units[1]
	other.is_deployed = true
	other.set_hex_cell(Vector2i(7, 4), c.map_data)
	t.threat_level_modifier = 5
	c.player_units.assign([t, other])
	c.units.assign([t, other, c.current_unit])
	c._rebuild_turn_order()
	return c


func _wire_edge() -> void:
	var c := _new()
	var u := c.current_unit
	var t := c.player_units[0]
	c.map_data.layout_rows = PackedStringArray(["............", "............", "............", "............", ".......#....", "............", "............", "............", "............"])
	t.set_hex_cell(Vector2i(6, 4), c.map_data)
	t.trap_limit_modifier = 1
	var wire := c.trap_controller.place_movement_trap(t, Vector2i(5, 4), BattleObjectDefinition.Kind.SNARE_TRAP)
	_declare(c, &"abyss_charge")
	var hp := t.get_current_health()
	var start := u.get_current_health()
	_expect(wire != null and _step(c) and u.cell == Vector2i(5, 4) and u.has_status("ranger_rooted"), "wire at last legal landing stops charge")
	_expect(t.get_current_health() == hp, "no hit beyond wire on occupied tail")
	_expect(u.get_current_health() < start and not u.enemy_state.intent_plan.followup_cancelled, "trap triggers without reef beyond wire")


func _double_charge() -> void:
	for mode in ["clear", "reef", "lost", "short", "coast"]:
		var c := _pair()
		var u := c.current_unit
		var a := c.player_units[0]
		var b := c.player_units[1]
		if mode == "reef":
			c.map_data.layout_rows = PackedStringArray(["............", "............", "............", "............", "........#...", "............", "............", "............", "............"])
			a.set_hex_cell(Vector2i(4, 2), c.map_data)
		if mode == "coast":
			u.set_hex_cell(Vector2i(5, 4), c.map_data)
		_declare(c, &"abyss_charge")
		var plan := u.enemy_state.intent_plan
		_expect(plan.declarations.size() == 2 and plan.declarations[0].target_ids.has(a.unit_id) and plan.declarations[1].target_ids.is_empty(), "single lock " + mode)
		var rng := c.rng.state
		var warnings := EnemyIntentPresentation.area_warnings(c)
		_expect(warnings.size() == 2 and warnings[0].landing == warnings[1].origin and warnings[1].charge_index == 2 and c.rng.state == rng, "return projection " + mode)
		b.threat_level_modifier = 10
		if mode == "reef":
			a.set_hex_cell(Vector2i(6, 4), c.map_data)
			warnings = EnemyIntentPresentation.area_warnings(c)
			_expect(warnings.size() == 1 and warnings[0].cancels_return, "reef preview hides return")
		if mode == "short":
			u.current_ap = 2
		var start := u.current_ap
		var before := a.get_current_health()
		_expect(_step(c) and start - u.current_ap == 2, "pay first charge " + mode)
		if mode == "lost":
			b.is_deployed = false
		var again := _step(c)
		if mode in ["clear", "coast", "lost"]:
			_expect(again and u.current_ap == 1 and u.cell == warnings[1].landing, "return from actual landing " + mode)
			_expect(before - a.get_current_health() >= 10, "first line strikes designated player " + mode)
		else:
			_expect(not again and u.current_ap == start - 2, "no retarget or unpaid return " + mode)


func _diagonal_return() -> void:
	var c := _new()
	var u := c.current_unit
	var t := c.player_units[0]
	_declare(c, &"abyss_charge")
	var plan := u.enemy_state.intent_plan
	var side := plan.abyss_turn
	t.set_hex_cell(Vector2i(6, 2), c.map_data)
	var warnings := EnemyIntentPresentation.area_warnings(c)
	_expect(warnings.size() == 2 and warnings[0].cells.has(t.cell) and plan.abyss_turn == side, "only first leg tracks, turn stays committed")
	var hp := t.get_current_health()
	_expect(_step(c) and hp - t.get_current_health() == 10 and u.cell == warnings[0].landing, "oblique first charge hits named unit")
	t.set_hex_cell(Vector2i(1, 5), c.map_data)
	var next := EnemyMoveWarning.cells(c, u, plan.declarations[1])
	_expect(next.cells == warnings[1].cells and _step(c) and u.cell == warnings[1].landing, "no retarget between legs")
	var heading := Vector2i(4, -2)
	var turned := Vector2i(-2, -2) if side > 0 else Vector2i(-2, 4)
	_expect(plan.declarations[0].charge_heading == heading and plan.declarations[1].charge_heading == turned, "exact 120 degree turn")
	_expect(AbyssScaleRules.turn_heading(AbyssScaleRules.turn_heading(turned, side), side) == heading, "three turns close")


func _pull() -> void:
	var c := _new()
	var t := c.player_units[0]
	var u := c.current_unit
	_declare(c, &"abyss_hunt")
	_expect(_step(c), "first hunt hit")
	t.set_hex_cell(Vector2i(u.cell.x + 3, u.cell.y), c.map_data)
	var hp := t.get_current_health()
	_expect(_step(c) and u.cell_distance_to(t) == 1 and hp - t.get_current_health() == 8, "complete pull before bite")


func _center() -> void:
	var c := _pair()
	var u := c.current_unit
	var a := c.player_units[0]
	var b := c.player_units[1]
	a.set_hex_cell(Vector2i(2, 4), c.map_data)
	b.set_hex_cell(Vector2i(0, 4), c.map_data)
	_declare(c, &"abyss_sink")
	var plan := u.enemy_state.intent_plan
	var step := plan.declarations[0]
	var hp := a.get_current_health()
	var other := b.get_current_health()
	_expect(step.warning_origin == a.cell and step.warning_cells.has(b.cell) and plan.declarations.size() == 1 and plan.get_slot_cap(0) == 2, "one 2 AP sink with radius two")
	_expect(_step(c) and u.current_ap == 2 and hp - a.get_current_health() == 6 and b.get_current_health() == other, "only center hit")
	for t in [a, b]:
		_expect(t.has_status("slow") and t.get_status("slow").stacks == 2, "two slow including center and edge")
	_step(c)
	_expect(not u.enemy_state.action_uses.has(CardIds.ENEMY_ABYSS_BITE) and a.get_current_health() == hp - 6, "no follow-up on adjacent center")
	_expect(not AbyssScaleRules.is_deck(c, a.cell) and AbyssScaleRules.is_deck(c, b.cell) and not AbyssScaleRules.is_deck(c, Vector2i(1, 4)), "center and ring sink")


func _hunt() -> void:
	for ap in [2, 3]:
		var c := _new()
		var u := c.current_unit
		var t := c.player_units[0]
		t.set_hex_cell(Vector2i(u.cell.x + 4, u.cell.y), c.map_data)
		var before := t.get_current_health()
		u.current_ap = ap
		_declare(c, &"abyss_hunt")
		_expect(EnemyMovePosition.reserve(c, u, u.enemy_state.intent_plan.move, 4) == 3, "gaze does not charge boss")
		_expect(_step(c) and u.cell_distance_to(t) == 1 and before - t.get_current_health() == 6, "hunt approaches three steps")
		_step(c)
		_expect(before - t.get_current_health() == (14 if ap == 3 else 6), "bite gated by AP " + str(ap))


func _sink() -> void:
	var c := _new()
	var u := c.current_unit
	var t := c.player_units[0]
	t.set_hex_cell(Vector2i(1, 4), c.map_data)
	_declare(c, &"abyss_sink")
	var d := u.enemy_state.intent_plan.declarations[0]
	_expect(d.warning_cells.has(t.cell) and AbyssScaleRules.is_deck(c, d.warning_origin), "ship forecast")
	t.set_hex_cell(Vector2i(10, 4), c.map_data)
	_expect(_step(c) and not AbyssScaleRules.is_deck(c, d.warning_origin), "empty center still sinks")
	var count := 0
	for cell in c.map_data.get_all_cells():
		count += int(AbyssScaleRules.is_deck(c, cell))
	_expect(count == 20 and u.cell_distance_to(t) > 1, "seven tiles sink")
	for cell in c.map_data.get_all_cells():
		c.surface_state.set_terrain(cell, BattleSurfaceState.Terrain.ABYSS)
	_expect(not _weights(c).has(&"abyss_sink"), "exhausted deck disabled")


func _hidden_sink() -> void:
	var c := _new()
	var u := c.current_unit
	var t := c.player_units[0]
	t.set_hex_cell(Vector2i(1, 6), c.map_data)
	u.enter_stealth()
	_declare(c, &"abyss_sink")
	var d := u.enemy_state.intent_plan.declarations[0]
	_expect(d.warning_cells.is_empty() and AbyssScaleRules.is_deck(c, t.cell), "hidden sink not locked early")
	_expect(_step(c) and d.warning_origin == t.cell, "hidden sink aims at occupied deck on reveal")
	_expect(not AbyssScaleRules.is_deck(c, t.cell) and t.has_status("slow"), "revealed center matches actual destruction")


func _hide() -> void:
	var c := _new()
	var u := c.current_unit
	var origin := u.cell
	_declare(c, &"abyss_hide")
	_expect(_step(c) and u.is_stealthed() and u.cell != origin and c.map_data.get_distance(origin, u.cell) <= 5, "dive and hide")
	_expect(u.cell_distance_to(c.player_units[0]) >= 2 and not _step(c), "stand clear")
	var w := _weights(c)
	_expect(w.size() == 2 and w.get(&"abyss_charge") == 10 and w.get(&"abyss_sink") == 10, "two hidden moves only")
	_declare(c, &"abyss_sink")
	var d := u.enemy_state.intent_plan.declarations[0]
	_expect(d.warning_cells.is_empty(), "no early area while hidden")
	u.leave_stealth()
	_expect(not d.warning_cells.is_empty(), "reveal publishes locked cells")


func _feast() -> void:
	for mode in ["ap", "range", "heal", "tenacity", "lethal", "execute"]:
		var c := _new()
		var u := c.current_unit
		var t := c.player_units[0]
		var threshold := floori(t.get_max_health() * 0.25)
		t.set_current_health(threshold + 1)
		_expect(not _weights(c).has(&"abyss_gluttony"), "no random feast")
		c.push_action_frame(BattleActionFrame.create(func(): c.lose_life(t, t, 1, "trigger")))
		_expect(AbyssScaleRules.frenzy(u) and u.enemy_state.intent_plan.move.move_id == &"abyss_gluttony", "settled threshold triggers feast")
		match mode:
			"ap": u.current_ap = 2
			"range": t.set_hex_cell(Vector2i(10, 4), c.map_data)
			"heal": t.set_current_health(t.get_max_health())
			"tenacity": t.add_status(TenacityStatus.new())
			"lethal":
				t.set_current_health(1)
				t.add_status(TenacityStatus.new())
		_step(c)
		var failed: bool = mode in ["ap", "range"]
		_expect(EnemyMoveAuthority.available(u, CardIds.ENEMY_ABYSS_GLUTTONY) == failed, "feast limit " + mode)
		_expect(u.get_current_health() == (182 if failed or mode == "execute" else 167), "backlash " + mode)
		_expect(t.is_death_confirmed() == (mode == "execute"), "death check " + mode)
		if not failed:
			_expect(u.current_ap == 1, "curse ignores abyss surcharge")


func _expect(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("ABYSS_SCALE: FAIL " + label)


func _phase_two() -> void:
	var c := _new()
	var u := c.current_unit
	var t := c.player_units[0]
	var attack := CardRegistry.get_card(CardIds.ENEMY_STRIKE_MELEE)
	_expect(c._is_abyss_card_surcharge_pending(t, attack) and not c._is_abyss_card_surcharge_pending(u, attack), "gaze only taxes opponents")
	u.enemy_state.runtime_state.frenzy = true
	_declare(c, &"abyss_charge")
	var rows := EnemyIntentPresentation.area_warnings(c)
	_expect(rows.size() == 3 and rows[2].origin == rows[1].landing, "three legs preview")
	_expect(_step(c) and _step(c) and _step(c) and u.current_ap == 0, "three independent payments")
	c = _new()
	u = c.current_unit
	t = c.player_units[0]
	u.enemy_state.runtime_state.frenzy = true
	_declare(c, &"abyss_maw")
	var d := u.enemy_state.intent_plan.declarations[0]
	_expect(d.warning_cells.size() == 37 and AbyssScaleRules.maw_target(c, u, d) == t, "maw live marking")
	t.set_hex_cell(Vector2i(11, 0), c.map_data)
	var hp := t.get_current_health()
	_expect(AbyssScaleRules.maw_target(c, u, d) == null and _step(c) and u.current_ap == 2 and t.get_current_health() == hp, "red area evaded but AP spent")


func _frenzy_timing() -> void:
	var c := _new()
	var u := c.current_unit
	var t := c.player_units[0]
	u.enter_stealth()
	t.set_current_health(3)
	c.push_action_frame(BattleActionFrame.create(func(): c.lose_life(t, t, 1)))
	var feast := u.enemy_state.intent_plan
	c._lock_all_enemy_intents()
	var panel := EnemyInspectionModel.build(u, c)
	_expect(feast == u.enemy_state.intent_plan and not panel.hidden and "饕餮" in panel.compact_text, "opening and stealth preserve announced feast")
	c = _new()
	u = c.current_unit
	t = c.player_units[0]
	t.set_current_health(floori(t.get_max_health() * 0.25) + 2)
	_declare(c, &"abyss_charge")
	var ongoing := u.enemy_state.intent_plan
	_expect(_step(c) and AbyssScaleRules.frenzy(u) and ongoing == u.enemy_state.intent_plan, "no interruption on blood threshold")
	_expect(ongoing.declarations.size() == 2 and _step(c) and u.current_ap == 1, "original charge length retained")
	c._lock_enemy_intent(u)
	_expect(u.enemy_state.intent_plan.move.move_id == &"abyss_gluttony" and not u.enemy_state.runtime_state.has("next_feast"), "next declaration replaced once")
