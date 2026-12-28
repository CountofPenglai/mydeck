extends Node

var failures := 0

func _ready() -> void:
	var path := "res://scripts/battle/ui/enemy_inspection_model.gd"
	if not ResourceLoader.exists(path):
		check(false, "read-only inspection model missing")
	else:
		_test_model(load(path))
		_test_movement()
		await _test_live_panel()
	print("ENEMY_INSPECTION_DIAG: completed; failures=%d" % failures)
	get_tree().quit(1 if failures else 0)

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + label)

func _test_model(model) -> void:
	var s := (load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario).duplicate(true) as BattleScenario
	s.scene_prototype = null
	s.enemies = [ChapterOneEnemyCatalog.create_enemy(&"hungry_fish", 421)]
	var c := BattleController.new()
	c.setup(s)
	var u: BattleUnitState = c.enemy_units[0]
	var p := EnemyMovePlanner.commit(c, u, u.enemy_state.enemy_data.moves[0], 1)
	u.enemy_state.intent_plan = p
	var m: Dictionary = model.build(u, c)
	check(m.intent_rows.size() == p.move.action_ids.size(), "only real action rows")
	var public_steps := BattleThreat.new(c, u).steps
	check(m.intent_rows.size() == public_steps.size(), "pending steps match the map")
	for i in mini(public_steps.size(), m.intent_rows.size()):
		check(m.intent_rows[i].damage == public_steps[i].damage and m.intent_rows[i].estimate == public_steps[i].estimate,
			"detail and map show the same primary and secondary damage")
	for i in m.intent_rows.size():
		check(not m.intent_rows[i].fallback and m.intent_rows[i].cap == p.move.base_caps[i], "actual step AP displayed")
	var rng_state := c.rng.state
	var hand := u.hand.duplicate()
	var ap := u.current_ap
	for i in range(100):
		model.build(u, c)
	check(c.rng.state == rng_state and u.hand == hand and u.current_ap == ap, "inspection is pure")
	check(not m.style_text.is_empty() and m.stats.size() >= 6, "readable stats and style")
	u.enemy_state.runtime_state["base_damage_override"] = 77
	m = model.build(u, c)
	check(m.stats.any(func(row): return row.label == "武器基础 / 通用加值" and row.value.begins_with("77 /")), "phase damage override displayed")
	check(not m.traits_text.contains("显化") and not m.traits_text.contains("手牌 "), "no retired deck and distortion text")


func _test_movement() -> void:
	var c := EnemyReworkFixture.create([&"hungry_fish"])
	var u := c.current_unit
	var move := preload("res://resources/enemy_moves/fish_pounce.tres").duplicate() as EnemyMoveDefinition
	var plan := EnemyMovePlanner.commit(c, u, move, 1)
	u.enemy_state.intent_plan = plan
	var rng_state := c.rng.state
	var start := u.walk_range(c.config)
	var threat := BattleThreat.new(c, u)
	var detail := EnemyInspectionModel.build(u, c)
	check(start > 1 and threat.movement == start and detail.movement == start, "map and detail share the walking allowance")
	check(threat.steps[0].motion == &"path" and threat.steps[0].damage.x > 0 and threat.steps[1].motion == &"",
		"only the moving attack gets both symbols")
	check(detail.intent_rows[0].motion == &"path" and detail.intent_rows[1].motion == &"", "inspection shares movement symbols")
	u.movement_spent = 1
	check(EnemyIntentPresentation.movement(c, u) == start - 1, "spent steps leave the active allowance")
	c.current_unit = c.player_units[0]
	check(EnemyIntentPresentation.movement(c, u) == start, "next turn restores walking allowance")
	move.stand_after = true
	move.opening_limit = 1
	check(EnemyIntentPresentation.movement(c, u) == 1, "opening cap before standing still")
	plan.opening_movement_started = true
	check(EnemyIntentPresentation.movement(c, u) == 0, "cannot walk again after opening")
	move.stand_after = false
	var data := u.enemy_state.enemy_data
	data.voluntary_step_limit = 2
	u.voluntary_steps = 1
	check(EnemyIntentPresentation.movement(c, u) == 2, "step limit resets next turn")
	c.current_unit = u
	check(EnemyIntentPresentation.movement(c, u) == 1 and u.permits_steps(1) and not u.permits_steps(2), "live step limit matches movement rules")
	check(c.rng.state == rng_state, "movement preview leaves random state unchanged")
	RangerRootedStatus.apply(c, u)
	check(EnemyIntentPresentation.movement(c, u) == 0, "rooted unit has no walking allowance")

	var other := EnemyReworkFixture.create([&"bandit_blade"])
	var bandit := other.current_unit
	other.current_unit = other.player_units[0]
	bandit.enemy_state.intent_plan = EnemyMovePlanner.commit(other, bandit, preload("res://resources/enemy_moves/blade_charge.tres"), 1)
	check(BattleThreat.new(other, bandit).steps[0].motion == &"charge", "dynamic charge is marked")
	var pursuit := EnemyMovePlanner.commit(other, bandit, preload("res://resources/enemy_moves/blade_pursuit.tres"), 1)
	bandit.enemy_state.intent_plan = pursuit
	var walking := BattleThreat.new(other, bandit)
	check(walking.steps[0].motion == &"", "optional sprint stays hidden until declared")
	pursuit.sprint_followup = true
	var running := BattleThreat.new(other, bandit)
	check(running.movement == walking.movement + bandit.dash_gain(other.config, true) and running.steps[0].motion == &"path",
		"declared sprint extends walking and marks the attack")


func _test_live_panel() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	add_child(viewport)
	var battle := (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate() as BattleScene
	var s := (load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario).duplicate(true) as BattleScenario
	s.scene_prototype = null
	s.enemies = [ChapterTwoEnemyCatalog.create_enemy(&"gray_bastion_paladin", 99)]
	battle.scenario = s
	viewport.add_child(battle)
	await get_tree().process_frame
	await get_tree().process_frame
	var c := battle.controller
	var u: BattleUnitState = c.enemy_units[0]
	var panel := battle.battle_hud_root.detail_panel as BattleDetailPanel
	check(panel != null, "real battle has detail panel")
	if panel == null:
		return
	panel.preview_unit(u)
	panel.lock_current()
	u.current_ap = 1
	c.state_changed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	check(panel.get_display_body().contains("AP：1 /"), "real battle state signal refreshes pinned enemy")
	ChapterTwoEnemyRules.on_battle_started(c)
	c.push_action_frame(BattleActionFrame.create(Callable(BattleDeathService, "request_execution"), [c, c.player_units[0], u]))
	var remains: BattleUnitState = c.enemy_units.back()
	c.state_changed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	check(panel.get_display_title() == "军神圣骸", "second phase refreshes title")
	check(remains != u and panel.art_rect.texture == remains.enemy_state.enemy_data.portrait, "second phase refreshes art")
	viewport.queue_free()
	await get_tree().process_frame
