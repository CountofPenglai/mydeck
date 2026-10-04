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
	var p := u.enemy_state.intent_plan
	p.call("configure_scheme", PackedInt32Array([2, 1]), PackedInt32Array([3, 1]), 2, 1, &"heavy_guard")
	p.reduce_public_intent_budget(0, false, 1, 4)
	var m: Dictionary = model.build(u, c)
	check(m.intent_rows.size() == 3, "all main and fallback rows")
	check(not m.intent_rows[0].allocated and m.intent_rows[0].cap == 2, "unallocated cap reflects theft")
	p.prepare_execution(4)
	m = model.build(u, c)
	check(m.intent_rows[0].remaining == 2 and m.intent_rows[1].remaining == 1, "actual 2+1 budget displayed")
	var rng_state := c.rng.state
	var hand := u.hand.duplicate()
	var ap := u.current_ap
	for i in range(100):
		model.build(u, c)
	check(c.rng.state == rng_state and u.hand == hand and u.current_ap == ap, "inspection is pure")
	check(not m.style_text.is_empty() and m.stats.size() >= 6, "readable stats and style")
	u.enemy_state.runtime_state["base_damage_override"] = 77
	u.enemy_state.enemy_data.permanent_distortion_fields = PackedStringArray(["rock_scale"])
	p.planned_manifest_fields = PackedStringArray(["岩鳞"])
	p.expected_decay_life = 2
	m = model.build(u, c)
	check(m.stats[4].value.begins_with("77 /"), "phase damage override displayed")
	check(m.traits_text.contains("永久畸变") and m.traits_text.contains("显化") and m.traits_text.contains("衰退"), "folded details preserve tactical rules")

func _test_live_panel() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	add_child(viewport)
	var battle := (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate() as BattleScene
	var s := (load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario).duplicate(true) as BattleScenario
	s.scene_prototype = null
	s.enemies = [ChapterTwoEnemyCatalog.create_enemy(&"gray_bastion_paladin", 99), ChapterTwoEnemyCatalog.create_enemy(&"triumph_statue", 100)]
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
	ChapterTwoEnemyRules.resolve_paladin_merge(c, u)
	c.state_changed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	check(panel.get_display_title() == "军神圣骸", "in-place transformation refreshes title")
	check(panel.art_rect.texture == u.enemy_state.enemy_data.portrait, "in-place transformation refreshes art")
	viewport.queue_free()
	await get_tree().process_frame
