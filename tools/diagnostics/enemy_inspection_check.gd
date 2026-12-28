extends Node

var failures := 0

func _ready() -> void:
	var path := "res://scripts/battle/ui/enemy_inspection_model.gd"
	if not ResourceLoader.exists(path):
		check(false, "read-only inspection model missing")
	else:
		_test_model(load(path))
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
