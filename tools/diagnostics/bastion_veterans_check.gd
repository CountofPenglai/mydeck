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
	_phase_and_throw()
	_push_surfaces()
	_lead()
	_charge()
	_slash_at_landing()
	_martin_assist()
	_banner()
	_banner_formation()
	_defend()
	_risk()
	_lineups()
	print("BASTION_VETERANS: %d failures" % failures)
	get_tree().quit(failures)


func _kill(c: BattleController, t: BattleUnitState) -> void:
	c.push_action_frame(BattleActionFrame.create(func(): c.apply_damage(null, t, 500, "阵亡", {"fixed_damage": true}), [], 0, "阵亡"))


func _knight() -> void:
	var c := _new([&"punishment_knight", &"field_priest"])
	var u := c.current_unit
	var t := c.player_units[0]
	var ally := c.enemy_units[1]
	_expect(u.get_max_health() == 88 and u.get_attack() == 9, "knight stats")
	var hp := t.get_current_health()
	u.enemy_state.last_move_id = &"penitent_march"
	_expect(_weights(c).get(&"penitent_march") == 7.5, "exact repeat penalty")
	_declare(c, &"penitent_verdict")
	u.set_current_health(12)
	_expect(not PenitentRules.permits(u, &"penitent_blood"), "half health is not a phase")
	ally.combat_tags.append("minion")
	PenitentRules.on_death(c, ally)
	_expect(not PenitentRules.permits(u, &"penitent_blood"), "minion excluded")
	ally.combat_tags.clear()
	_kill(c, ally)
	_expect(u.enemy_state.runtime_state.has("broken"), "Martin body triggers frenzy")
	_expect(u.enemy_state.enemy_data.battle_sprite == ChapterTwoEnemyCatalog.get_art_texture(&"punishment_knight", "battle", &"broken"), "broken sword sprite")
	_expect(_step(c) and t.get_current_health() == hp - 11 and t.cell != Vector2i(4,4), "committed normal throw")
	_expect(not _weights(c).has(&"penitent_sentence") and not _weights(c).has(&"penitent_verdict"), "throw interval spans phase")
	c = _new([&"punishment_knight", &"gray_shield_guard"])
	u = c.current_unit
	t = c.player_units[0]
	u.enemy_state.runtime_state.broken = true
	t.gain_armor(30, {"controller": c})
	_declare(c, &"penitent_sentence")
	_expect(u.enemy_state.intent_plan.declarations[0].target_ids.has(t.unit_id), "prefer player for throw")
	_expect(_step(c) and t.get_armor_stacks() == 15 and u.current_ap == 0, "thrown unit takes impact only")
	c = _new([&"punishment_knight"], 4)
	hp = c.player_units[0].get_current_health()
	_declare(c, &"penitent_march")
	_expect(_step(c) and c.current_unit.get_armor_stacks() == 6 and c.current_unit.cell_distance_to(c.player_units[0]) == 2 and c.player_units[0].get_current_health() == hp - 8, "march and cleave")

func _phase_and_throw() -> void:
	var c := _new([&"punishment_knight", &"gray_shield_guard"], 6)
	var u := c.current_unit
	var ally := c.enemy_units[1]
	var player := c.player_units[0]
	ally.add_status(TenacityStatus.new())
	_kill(c, ally)
	_expect(ally.get_current_health() == 1 and not u.enemy_state.runtime_state.has("broken"), "tenacity prevents transition")
	ally.set_current_health(ally.get_max_health())
	u.enemy_state.runtime_state.broken = true
	_declare(c, &"penitent_sentence")
	var d := u.enemy_state.intent_plan.declarations[0]
	_expect(d.target_ids.has(ally.unit_id), "throw reaches ally only")
	var hp := player.get_current_health()
	var before := ally.get_current_health()
	_expect(_step(c) and before - ally.get_current_health() == 15 and hp - player.get_current_health() == 11, "ally throw and splash")
	c = _new([&"punishment_knight"], 1)
	u = c.current_unit
	player = c.player_units[0]
	_declare(c, &"penitent_verdict")
	player.set_hex_cell(Vector2i(11, 4), c.map_data)
	hp = player.get_current_health()
	_step(c)
	_expect(hp == player.get_current_health() and u.enemy_state.intent_plan.declarations[0].status == &"failed", "lost grab fails")
	c = _new([&"punishment_knight"], 1)
	u = c.current_unit
	u.set_hex_cell(Vector2i(1, 4), c.map_data)
	c.player_units[0].set_hex_cell(Vector2i(11, 4), c.map_data)
	c._lock_enemy_intent(u)
	_expect(u.enemy_state.last_move_id == &"sprint_close", "far knight sprints")


func _push_surfaces() -> void:
	var c := _new([&"punishment_knight"])
	var u := c.current_unit
	var t := c.player_units[0]
	c.surface_state.set_base_element(t.cell, BattleSurfaceState.Element.EARTH)
	c.surface_state.set_base_element(Vector2i(5, 4), BattleSurfaceState.Element.EARTH)
	_declare(c, &"penitent_ride")
	u.enemy_state.intent_plan.opening_movement_started = true
	_expect(_step(c) and t.cell == Vector2i(10, 4) and u.cell == Vector2i(9, 4), "mud never shortens forced movement")
	c = _new([&"punishment_knight"], 3)
	u = c.current_unit
	t = c.player_units[0]
	var before := t.get_current_health()
	var hp := u.get_current_health()
	c.apply_advanced_surface(Vector2i(5, 4), BattleSurfaceState.Element.ICE)
	c.force_move_toward(t, u.cell, 1, u)
	_expect(t.cell == Vector2i(4, 4) and before - t.get_current_health() == 4 and hp - u.get_current_health() == 4, "ice collision while pulling")


func _lead() -> void:
	var c := _new([&"standard_bearer", &"gray_shield_guard"], 4)
	var u := c.current_unit
	u.enemy_state.switch_weapon()
	var t := c.player_units[0]
	var hp := t.get_current_health()
	var ally := c.enemy_units[1]
	ally.set_hex_cell(Vector2i(4, 4), c.map_data)
	_declare(c, &"banner_lead")
	u.enemy_state.intent_plan.opening_movement_started = true
	_expect(_step(c) and u.cell == Vector2i(6, 4) and ally.cell == Vector2i(4, 4), "lead crosses allies")
	_expect(u.current_ap == 2 and u.get_armor_stacks() == 0 and hp - t.get_current_health() == 14, "isolated lead without shield armor")


func _charge() -> void:
	var c := _new([&"punishment_knight"], 1)
	var u := c.current_unit
	var t := c.player_units[0]
	var hp := t.get_current_health()
	_declare(c, &"penitent_ride")
	u.enemy_state.intent_plan.opening_movement_started = true
	var d := u.enemy_state.intent_plan.declarations[0]
	_expect(d.target_ids.has(t.unit_id) and EnemyMoveWarning.cells(c, u, d).tracking, "plow locked unit")
	_expect(_step(c) and u.current_ap == 0, "plow paid")
	_expect(u.cell == Vector2i(9,4) and t.cell == Vector2i(10,4) and hp - t.get_current_health() == 11,
		"push six, hit once " + str([u.cell, t.cell, hp - t.get_current_health()]))
	u.enemy_state.runtime_state.broken = true
	_expect(not _weights(c).has(&"penitent_ride") and _weights(c).has(&"penitent_stampede"), "independent charge intervals")

	c = EnemyReworkFixture.create([&"punishment_knight"], 2)
	u = c.current_unit
	t = c.player_units[0]
	t.set_hex_cell(Vector2i(5,4), c.map_data)
	_declare(c, &"penitent_ride")
	u.enemy_state.intent_plan.opening_movement_started = true
	var interceptor := c.player_units[1]
	interceptor.is_deployed = true
	interceptor.set_hex_cell(Vector2i(4,4), c.map_data)
	var before := interceptor.get_current_health()
	hp = t.get_current_health()
	_expect(_step(c) and u.current_ap == 0 and u.cell == Vector2i(3,4), "intercept halts charge")
	_expect(before - interceptor.get_current_health() == 15 and hp - t.get_current_health() == 4, "interceptor takes contact and both take collision " + str([before - interceptor.get_current_health(),hp - t.get_current_health()]))

	c = _new([&"punishment_knight"], 2)
	u = c.current_unit
	t = c.player_units[0]
	_declare(c, &"penitent_ride")
	u.enemy_state.intent_plan.opening_movement_started = true
	t.set_hex_cell(Vector2i(6, 2), c.map_data)
	hp = t.get_current_health()
	_expect(_step(c) and hp - t.get_current_health() == 11, "plow follows off-axis lock")
	_expect(u.cell == Vector2i(7, 1) and t.cell_distance_to(u) == 1, "push follows each hex of diagonal route " + str([u.cell, t.cell]))
	# 目标在六格外，必须先用两格常规移动校准，再支付全部 AP 冲锋。
	c = _new([&"punishment_knight"], 8)
	u = c.current_unit
	t = c.player_units[0]
	hp = t.get_current_health()
	_declare(c, &"penitent_ride")
	_expect(_step(c) and u.cell == Vector2i(5,4) and u.current_ap == 4, "align before plow")
	_expect(_step(c) and u.current_ap == 0 and hp - t.get_current_health() >= 11, "plow after alignment")


func _slash_at_landing() -> void:
	var c := _new([&"punishment_knight", &"gray_shield_guard"], 3)
	var u := c.current_unit
	var t := c.player_units[0]
	u.enemy_state.runtime_state.broken = true
	_declare(c, &"penitent_stampede")
	var step := u.enemy_state.intent_plan.declarations[0]
	_expect(step.warning_cells.has(t.cell) and step.warning_cells.size() == 15, "wide red area")
	c.enemy_units[1].set_hex_cell(Vector2i(5,3), c.map_data)
	var before := t.get_current_health()
	var start := t.cell
	_expect(_step(c) and before - t.get_current_health() == 16 and u.current_ap == 0, "wide center damage")
	_expect(c.map_data.get_distance(start,t.cell) == 2 and c.enemy_units[1].get_current_health() == c.enemy_units[1].get_max_health() - 11, "wide push and friendly fire")
	c = _new([&"punishment_knight"], 3)
	u = c.current_unit
	t = c.player_units[0]
	u.enemy_state.runtime_state.broken = true
	_declare(c, &"penitent_stampede")
	t.set_hex_cell(Vector2i(7,5), c.map_data)
	before = t.get_current_health()
	_expect(_step(c) and before - t.get_current_health() == 20, "slash at landing")


func _banner_formation() -> void:
	var c := _new([&"standard_bearer", &"gray_shield_guard", &"holy_spearman"], 8)
	var bearer := c.current_unit
	var guard := c.enemy_units[1]
	var spear := c.enemy_units[2]
	guard.set_hex_cell(Vector2i(2, 4), c.map_data)
	spear.set_hex_cell(Vector2i(3, 5), c.map_data)
	_declare(c, &"banner_advance")
	var start := bearer.cell
	_expect(_step(c) and bearer.cell != start, "standard advances instead of waiting")
	_expect(guard.get_armor_stacks() == 9 and spear.get_armor_stacks() == 9, "march keeps both allies under the flag")
	_step(c)
	_expect(BattleStandard.aura(guard) > 0 and BattleStandard.aura(spear) > 0, "closing does not abandon the formation")
	_expect(bearer.current_ap == 2, "does not dash out of aura after march")


func _banner() -> void:
	var c := _new([&"standard_bearer", &"gray_shield_guard"], 4)
	var u := c.current_unit
	var ally := c.enemy_units[1]
	var t := c.player_units[0]
	_expect(u.get_max_health() == 65 and u.get_attack() == 7 and ally.get_attack() == 7 and ally.get_damage_reduction() == 0 and u.get_move_distance(c.config) == 5, "mobile aura")
	var threat := t.get_threat_level()
	t.gain_armor(8, {"controller": c})
	_declare(c, &"banner_signal")
	_expect(_step(c) and t.get_armor_stacks() == 0 and t.get_threat_level() == threat + 2 and t.crossfire_sources.is_empty() and t.get_status("slow").stacks == 2, "mark despite armor")
	ChapterTwoEnemyRules.on_turn_started(c,u)
	_expect(t.get_threat_level() == threat, "mark expiry")
	u.current_ap = 4
	_declare(c, &"banner_advance")
	_expect(_step(c) and u.get_armor_stacks() == 9 and u.get_move_distance(c.config) == 7, "march benefits")
	u.current_ap = 4
	_expect(_weights(c).keys() == [&"banner_plant"], "engagement forces plant")
	_declare(c, &"banner_plant")
	var data := u.enemy_state.enemy_data
	_expect(data.portrait == ChapterTwoEnemyCatalog.get_art_texture(&"standard_bearer", "portrait"), "standard still carried during declaration")
	_expect(_step(c) and u.enemy_state.active_weapon_index == 1 and u.current_ap == 0, "plant then strike")
	_expect(data.portrait == ChapterTwoEnemyCatalog.get_art_texture(&"standard_bearer", "portrait", &"sword"), "sword drawn after planting")
	_expect(data.battle_sprite == ChapterTwoEnemyCatalog.get_art_texture(&"standard_bearer", "battle", &"sword"), "drawn sword sprite")


func _defend() -> void:
	for destroy in [false,true]:
		var c := _new([&"standard_bearer", &"gray_shield_guard"], 6)
		var u := c.current_unit
		var ally := c.enemy_units[1]
		u.notify_attacked()
		_declare(c, &"banner_plant")
		_expect(_step(c) and u.enemy_state.active_weapon_index == 1, "plant even without a target")
		var flag := BattleStandard.placed(c, u)
		if flag == null:
			_expect(false, "missing flag")
			continue
		_expect(flag.current_health == 16 and not flag.blocks_line_of_sight() and flag.blocks_movement() and ally.get_damage_reduction() == 2, "standard object")
		_expect(not _weights(c).has(&"banner_return"), "first sword turn")
		u.enemy_state.last_move_id = &"banner_lead"
		u.current_ap = 4
		flag.current_health = 7
		_declare(c, &"banner_return")
		if destroy:
			c.apply_object_damage(c.player_units[0], flag, 50, "毁旗")
		_expect(_step(c) and u.current_ap == 0, "shout paid")
		_expect(u.enemy_state.active_weapon_index == int(destroy) and BattleStandard.placed(c,u) == null, "pickup result")
		_expect(ally.get_attack() == (6 if destroy else 10), "shout strength " + str(ally.get_attack()))
		if not destroy:
			_expect(not BattleStandard.should_plant(c,u), "command before replant")
		_kill(c,u)
		var dropped := BattleStandard.placed(c,u)
		_expect((dropped == null if destroy else dropped != null and dropped.current_health == 7 and dropped.cell == u.cell), "death uses remaining durability")


func _risk() -> void:
	var c := EnemyReworkFixture.create([&"standard_bearer"], 2)
	var u := c.current_unit
	u.enemy_state.switch_weapon()
	var t := c.player_units[0]
	_declare(c, &"banner_surround")
	var d := u.enemy_state.intent_plan.declarations[0]
	var old := t.cell
	var before := t.get_current_health()
	t.set_hex_cell(Vector2i(4,4), c.map_data)
	var other := c.player_units[1]
	other.is_deployed = true
	other.set_hex_cell(old, c.map_data)
	var hp := other.get_current_health()
	var spared := c.player_units[2]
	spared.is_deployed = true
	spared.set_hex_cell(Vector2i(6, 5), c.map_data)
	var untouched := spared.get_current_health()
	var warning := BattleThreat.new(c, u)
	_expect(warning.fixed_area and warning.locks.is_empty() and warning.details().contains("高危区域"), "area badge without lock")
	_expect(d.in_high_risk(spared), "non-victim inside original area")
	var warnings := EnemyIntentPresentation.area_warnings(c)
	_expect(warnings.any(func(w): return w.get("high_risk",false) and w.center == old and w.cells.size() == 7 and not w.tracking), "red snapshot without target lock")
	_expect(_step(c), "dynamic thrust")
	_expect(before - t.get_current_health() == 13 and hp - other.get_current_health() == 22, "per-target risk " + str([before - t.get_current_health(), hp - other.get_current_health()]))
	_expect(untouched == spared.get_current_health() and not spared.has_status("slow"), "no hit from risk alone")
	EnemyIntentExecutor.complete_pending(u)
	_expect(t.has_status("slow") and other.has_status("slow") and EnemyIntentPresentation.area_warnings(c).is_empty(), "line marks and warning cleanup")
	c = _new([&"standard_bearer"], 3)
	u = c.current_unit
	u.enemy_state.switch_weapon()
	_declare(c, &"banner_surround")
	u.current_ap = 0
	hp = c.player_units[0].get_current_health()
	_step(c)
	_expect(hp == c.player_units[0].get_current_health() and EnemyIntentPresentation.area_warnings(c).is_empty(), "no damage or stale red area after interruption")


func _lineups() -> void:
	var c := EnemyReworkFixture.create([&"gray_shield_guard",&"gray_shield_guard",&"fortress_crossbow",&"fortress_crossbow"], 2)
	ChapterTwoEnemyRules.on_battle_started(c)
	for i in [2,3]:
		var u := c.enemy_units[i]
		var first := &"fortress_snipe" if i == 2 else &"fortress_load"
		var second := &"fortress_load" if i == 2 else &"fortress_snipe"
		_expect(u.enemy_state.runtime_state.get("next_attack", &"fortress_snipe") == first, "crossbow order")
		c._lock_enemy_intent(u)
		_expect(u.enemy_state.last_move_id == first and u.enemy_state.runtime_state.next_attack == second, "independent advancement")
		c._lock_enemy_intent(u)
		_expect(u.enemy_state.last_move_id == second, "cycle advances even without execution")


func _martin_assist() -> void:
	# 4 点协攻先触发，随后骑士的每段命中获得来自马丁的 2 点协攻加成。
	for move in [&"penitent_ride", &"penitent_stampede", &"penitent_blood"]:
		var c := _new([&"punishment_knight", &"field_priest"], 1 if move == &"penitent_ride" else 3)
		var u := c.current_unit
		var owner := c.enemy_units[1]
		owner.set_hex_cell(Vector2i(1, 4), c.map_data)
		if move != &"penitent_ride":
			u.enemy_state.runtime_state.broken = true
		MartinCompanion.attach(c, owner, u)
		_declare(c, move)
		u.enemy_state.intent_plan.opening_movement_started = true
		var t := c.player_units[0]
		var hp := t.get_current_health()
		var damage := {&"penitent_ride": 17, &"penitent_stampede": 22, &"penitent_blood": 16}
		_expect(_step(c) and hp - t.get_current_health() == damage[move], "assisted " + move + " damage " + str(hp - t.get_current_health()))
		_expect(MartinCompanion.at_home(c, owner) == 3 and not u.has_status("martin_companion"), "companion returned exactly once after " + move)
