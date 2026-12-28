extends Node
class MemoryStore extends AdventureSaveStore:
	func save_run(run: PartyRunState) -> Error:
		return OK if AdventureSaveSchema.get_payload_status(_serialize_run(run)) == AdventureSaveSchema.PayloadStatus.CURRENT else ERR_INVALID_DATA
class MemorySession extends AdventureSessionService:
	func _enter_pending_battle_scene() -> bool:
		return pending_battle_scenario != null
var failures := 0
func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + label)
func _ready() -> void:
	for strong in [false, true]:
		_test_bastion_roundtrip(strong)
	for chapter in [1, 2]:
		_test_battle(chapter)
		_test_choke(chapter)
	print("BATTLE_TEMPLATE_INTEGRATION_CHECK: failures=%d" % failures)
	get_tree().quit(1 if failures else 0)
func _test_battle(chapter: int) -> void:
	var session := MemorySession.new()
	session.save_store = MemoryStore.new("battle_template_integration_memory")
	session.current_run = AdventureRunLifecycle.build_run(710 + chapter, AdventureDefinition.new())
	session.current_run.floor_index = chapter - 1
	# 使用该章的真实冻结遭遇；不把起点临时改成缺失出场快照的战斗格。
	if chapter == 2:
		session.current_run.floor_state = AdventureMapGenerator.new().generate(session.current_run.run_seed, 1, session.definition, session.current_run.random_streams)
	var room: AdventureRoomState
	for candidate in session.current_run.floor_state.rooms:
		if candidate.room_type == AdventureEnums.RoomType.NORMAL_BATTLE and int(AdventureEncounterContent.get_encounter(candidate).tier) == AdventureEnums.EncounterTier.STRONG:
			room = candidate
			break
	session.current_run.floor_state.current_room_id = room.room_id
	# 此诊断验证地图／移动／奖励衔接，不混入随机敌人的死亡召唤或变身阶段。
	var fixed := AdventureEncounterContent.get_encounter(room)
	fixed.enemies = ["bandit_bow" if chapter == 1 else "fortress_crossbow"]
	fixed.enemy_configs = AdventureEnemySnapshot.generate(chapter, fixed.enemies)
	room.runtime_data.encounter = fixed
	var prepared := session._prepare_battle_transaction(room, AdventureEnums.EncounterTier.STRONG)
	check(prepared, "prepare chapter %d adventure battle" % chapter)
	if not prepared:
		session.free()
		return
	var payload := session.current_run.pending_transaction.payload.duplicate(true)
	# 导出包必须保留各章的真实布局，不能靠备用场地通过检查。
	var expected := "reef_pass" if chapter == 1 else "bastion_gate"
	check(payload.battlefield_layout.template_id == expected, "loaded authored map " + expected)
	var initial := JSON.stringify(payload.battlefield_layout)
	check(session.restart_pending_battle(), "restart restores pending scenario")
	check(initial == JSON.stringify(session.current_run.pending_transaction.payload.battlefield_layout), "restart keeps exact initial map")
	var c := BattleController.new()
	c.setup(session.consume_pending_battle_scenario())
	for unit in c.player_units:
		var deployed := false
		for cell in c.map_data.player_deployment_cells:
			if c.deploy_player_unit_at_cell(unit, cell):
				deployed = true
				break
		check(deployed, "party deploys into authored zones")
	check(c.start_battle(), "authored battle starts")
	var u: BattleUnitState = c.player_units[0]
	c.current_unit = u
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	u.current_ap = 30
	u.character_state.weapon_equipment = ChapterOneEnemyCatalog.create_enemy(&"bandit_bow", 1).get_active_weapon()
	u.equipment_runtime_states.clear()
	var target: BattleUnitState = c.enemy_units[0]
	# Arrange a controlled shooting lane inside the generated chapter map.
	for other in c.units:
		if other != u and other != target:
			other.is_deployed = false
	for object in c.battle_objects.duplicate():
		if not object.is_active():
			continue # 先前的破坏可能已引爆相邻物件。
		check(object.can_be_damaged(), "random blocker can be destroyed")
		c.apply_object_damage(u, object, 999, "integration destruction")
		check(object.destroyed, "object destruction completes")
	# 破坏桶后会留火甚至起雾。让爆炸余波自然退去，再单独验证城墙和缺口。
	c.surface_state.advance_round(c.battle_round + 4)
	u.start_turn(c.config)
	u.current_ap = 30
	u.set_hex_cell(Vector2i(3, 2), c.map_data)
	target.set_hex_cell(Vector2i(6, 2), c.map_data)
	check(not c.can_basic_attack_target(u, target), "permanent wall blocks actual ranged attack")
	var path := c.get_movement_path(u, Vector2i(6, 4))
	check(not path.is_empty(), "walking route goes around permanent wall")
	if c._get_path_movement_cost(u, path) > u.walk_range(c.config):
		check(c.dash(u), "dash when detour is longer than walking allowance")
	check(c.move_unit_along_path(u, path) and u.cell == Vector2i(6, 4), "walk executes around wall")
	check(c.can_basic_attack_target(u, target), "new angle allows actual shot")
	check(c.basic_attack(u, target), "ranged attack executes after repositioning")
	# Fresh live target for gap geometry even if the first shot killed its target.
	target.enemy_state.current_health = target.get_max_health()
	target.is_deployed = true
	var row := 3 if chapter == 1 else 7
	u.set_hex_cell(Vector2i(7, row), c.map_data)
	target.set_hex_cell(Vector2i(10, row), c.map_data)
	check(c.can_basic_attack_target(u, target), "gap does not block shot")
	target.set_hex_cell(Vector2i(10, 5), c.map_data)
	# 飞行夹具替换整个角色资源，几何检查后恢复冒险来源，避免提交无身份的测试角色。
	var original := u.character_state
	BattleTemplateFixtures.set_flying(u, true)
	u.start_turn(c.config)
	u.current_ap = 20
	check(c.move_unit_to_cell(u, Vector2i(10, row)) and u.cell == Vector2i(10, row), "flight crosses authored gap")
	u.character_state = original
	u.druid_transformed = false
	u.equipment_runtime_states.clear()
	c.push_action_frame(BattleActionFrame.create(func():
		for enemy in c.enemy_units:
			c.apply_environment_damage(enemy, 9999, "integration battle finish")))
	c._check_battle_end()
	check(c.phase == BattleController.Phase.ENDED, "battle reaches completion")
	check(session.resolve_pending_battle_result(BattleResult.from_controller(c, true)), "victory resolves adventure transaction")
	check(session.has_pending_reward(), "victory enters actual reward flow")
	session.settle_pending_reward()
	check(not session.has_pending_battle(), "settled battle is not restarted")
	session.free()
func _test_choke(chapter: int) -> void:
	var s := (load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario).duplicate(true) as BattleScenario
	s.scene_prototype = null
	s.map_data = BattleMapTemplateService.build(BattleMapTemplateService.get_template(&"reef_pass" if chapter == 1 else &"bastion_gate"), 22, false)
	if s.map_data == null:
		check(false, "missing map layout for chapter %d" % chapter)
		return
	s.enemies = [ChapterOneEnemyCatalog.create_enemy(&"bandit_bow", 1), ChapterTwoEnemyCatalog.create_enemy(&"fortress_crossbow", 2), ChapterOneEnemyCatalog.create_enemy(&"bandit_bow", 3)]
	s.authored_enemy_spawn_cells.assign(BattleMapTemplateService.plan_spawns(s.map_data, s.get_enemy_states(), 12).cells)
	var c := BattleController.new()
	c.setup(s)
	for i in range(c.player_units.size()):
		c.deploy_player_unit_at_cell(c.player_units[i], Vector2i(2, i + 3))
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	for u in c.enemy_units:
		c.current_unit = u
		u.current_ap = 4
		u.ensure_initialized(c.config, c.rng)
		var p := EnemyIntentPlan.new()
		p.configure(PackedInt32Array([2, 2]), 1, 1)
		u.enemy_state.intent_plan = p
		var trace := {}
		var move := EnemyOpeningMovementPlanner.choose(c, u, p, trace)
		check(int(trace.get("path_expansions", 0)) <= 64 and int(trace.get("legality_checks", 0)) <= 12, "each enemy stays within decision budget")
		if move != null:
			check(c.move_unit_along_path(u, move.path), "enemy executes known route")
		var occupied := {}
		for unit in c.units:
			if not unit.is_deployed or not unit.is_alive():
				continue
			for cell in unit.get_occupied_cells():
				check(c.map_data.is_valid_cell(cell) and not occupied.has(cell), "mixed ranged units never overlap in choke")
				occupied[cell] = true

## 走冒险实际生成、完整存档编解码、重建战斗和控制器初始化链。
## 保留房间的原始队伍与随机序列，不写入玩家存档。
func _test_bastion_roundtrip(strong: bool) -> void:
	var session := MemorySession.new()
	var store := MemoryStore.new("battle_bastion_roundtrip_memory")
	session.save_store = store
	var run := AdventureRunLifecycle.build_run(712, AdventureDefinition.new())
	session.current_run = run
	run.floor_index = 1
	run.floor_state = AdventureMapGenerator.new().generate(run.run_seed, 1, session.definition, run.random_streams)
	var room: AdventureRoomState
	for candidate in run.floor_state.rooms:
		if candidate.room_type != AdventureEnums.RoomType.NORMAL_BATTLE:
			continue
		var tier := int(AdventureEncounterContent.get_encounter(candidate).get("tier", -1))
		if (tier == AdventureEnums.EncounterTier.STRONG) == strong:
			room = candidate
			break
	check(room != null, "real chapter two encounter exists")
	if room == null:
		session.free()
		return
	run.floor_state.current_room_id = room.room_id
	var prepared := session._prepare_battle_transaction(room, int(AdventureEncounterContent.get_encounter(room).tier))
	check(prepared, "prepare real chapter two group")
	if not prepared:
		session.free()
		return
	var payload := run.pending_transaction.payload
	check(payload.battlefield_generation_version == 2 and payload.battlefield_layout.template_id == "bastion_gate", "real bastion snapshot version 2")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(store._serialize_run(run)))
	check(AdventureSaveSchema.get_payload_status(saved) == AdventureSaveSchema.PayloadStatus.CURRENT, "full adventure save validated")
	var restored := store._deserialize_run(saved)
	check(restored != null, "restore saved chapter two encounter")
	if restored != null:
		var first := session.consume_pending_battle_scenario()
		var second := AdventureBattleScenarioBuilder.build(restored, restored.pending_transaction.payload)
		check(first != null and second != null, "both initial and restored encounters build")
		if first != null and second != null:
			for scenario: BattleScenario in [first, second]:
				check(scenario.feature_chapter == 2 and not scenario.generate_battlefield_features, "no duplicate feature generation")
				var c := BattleController.new()
				c.setup(scenario)
				var map := c.map_data
				var rebuilt := BattleLayoutSnapshot.encode(map, &"bastion_gate", int(payload.battlefield_layout.template_version), scenario.authored_enemy_spawn_cells)
				check(JSON.stringify(rebuilt) == JSON.stringify(payload.battlefield_layout), "same placement after save and restore")
				check(not map.high_ground.is_empty() and not map.low_walls.is_empty(), "authored elevation and low walls loaded")
				check(map.element_cells.size() >= (10 if strong else 8), "real oil clusters present")
				for entry in map.element_cells:
					check(c.surface_state.is_scorched_earth(entry.cell) and c.surface_state.has_base(entry.cell, BattleSurfaceState.Element.EARTH), "oil initialized once as consumable earth")
				check(map.object_placements.size() in ([2, 3] if strong else [1, 2]), "real military barrel counts")
				for item in map.object_placements:
					var obj := c.get_battle_object_at_cell(item.cell)
					check(obj != null and obj.definition.movable and obj.current_health == 4 and obj.definition.kind == BattleObjectDefinition.Kind.EXPLOSIVE_BARREL, "military barrels restored by real spawn path")
	session.free()
