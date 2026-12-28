extends Node

## 两种边界交叠时保留实线和虚线，并验证界面读取不改变随机序列。
func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Requires a renderer")
		get_tree().quit(1)
		return
	var c := EnemyReworkFixture.create([&"phalanx", &"phalanx"])
	var a := c.enemy_units[0]
	var b := c.enemy_units[1]
	var t := c.player_units[0]
	c.units.assign([a, b, t])
	c.player_units.assign([t])
	b.set_hex_cell(Vector2i(7, 6), c.map_data)
	a.enemy_state.runtime_state.phalanx_next = 1
	b.enemy_state.runtime_state.phalanx_next = 3
	c._lock_all_enemy_intents()
	var before := c.rng.state
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1000, 650)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var view := BattleMapView.new()
	view.size = viewport.size
	viewport.add_child(view)
	view.setup(null, c)
	view.set_process(false)
	for i in 5:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	var path := DiagnosticArtifacts.path("screenshots/chapterone/enemy-warnings.png")
	var warnings := EnemyIntentPresentation.area_warnings(c)
	var ok := image.save_png(path) == OK and warnings.size() == 2 and c.rng.state == before
	ok = ok and a.enemy_state.last_move_id == &"phalanx_hammer" and b.enemy_state.last_move_id == &"phalanx_echo"
	ok = ok and warnings[0].tracking and not warnings[1].tracking and warnings[0].cells.has(t.cell) and warnings[1].cells.has(t.cell)
	ok = ok and not view._unit_label_text(a).contains("牌") and view._unit_label_text(t).contains("牌")
	ok = await _press_warning(view, viewport) and ok
	ok = await _ship_warnings(view, viewport) and ok
	ok = await _cathedral_warnings(view, viewport) and ok
	print("ENEMY_WARNING_VISUAL: %s" % ("PASS" if ok else "FAIL"))
	get_tree().quit(0 if ok else 1)


## 点名目标斜向移位后，从真实地图视图读取蓝格，再与实际突进落点、命中结果核对。
func _press_warning(view: BattleMapView, viewport: SubViewport) -> bool:
	var c := EnemyReworkFixture.create([&"phalanx"])
	var u := c.current_unit
	var t := c.player_units[0]
	c.units.assign([u, t])
	c.player_units.assign([t])
	c._lock_enemy_intent(u)
	view.setup(null, c)
	var before := view.warning_zones.tracking.amounts.duplicate()
	t.set_hex_cell(Vector2i(8, 2), c.map_data)
	view.invalidate_preview_cache()
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var blue := view.warning_zones.tracking.amounts.duplicate()
	var path := DiagnosticArtifacts.path("screenshots/press-map/phalanx-press.png")
	if viewport.get_texture().get_image().save_png(path) != OK or before == blue or not blue.has(t.cell):
		return false
	var action := TacticalEnemyBehavior.new().choose_action({"controller": c}, u)
	var actual := BattleHexLines.sector_toward(c.map_data, u.cell, t.cell, 3)
	return action.action_started and t.has_status("stun") and blue.keys() == actual


## 狂澜显示各段落点、转向与次序。另留一张固定锁区和中心伤害的对照图。
func _ship_warnings(view: BattleMapView, viewport: SubViewport) -> bool:
	var ok := true
	for key in [&"abyss_charge", &"abyss_charge_frenzy", &"abyss_sink"]:
		var move: StringName = &"abyss_charge" if key == &"abyss_charge_frenzy" else key
		var c := EnemyReworkFixture.create([&"abyss_scale"])
		var u := c.current_unit
		u.enemy_state.runtime_state.frenzy = key == &"abyss_charge_frenzy"
		var a := c.player_units[0]
		var b := c.player_units[1]
		b.is_deployed = true
		a.threat_level_modifier = 4
		b.set_hex_cell(Vector2i(8, 4), c.map_data)
		if move == &"abyss_sink":
			u.set_hex_cell(Vector2i(7, 4), c.map_data)
			a.set_hex_cell(Vector2i(2, 4), c.map_data)
			b.set_hex_cell(Vector2i(4, 4), c.map_data)
		c.units.assign([u, a, b])
		c.player_units.assign([a, b])
		u.enemy_state.enemy_data.move_weights = {move: 10}
		c._lock_enemy_intent(u)
		var before := c.rng.state
		view.setup(null, c)
		view.queue_redraw()
		for i in 4:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var path := DiagnosticArtifacts.path("screenshots/chapterone/%s.png" % key)
		var warnings := EnemyIntentPresentation.area_warnings(c)
		ok = viewport.get_texture().get_image().save_png(path) == OK and ok
		ok = ok and c.rng.state == before
		if move == &"abyss_charge":
			ok = ok and warnings.size() == (3 if u.enemy_state.runtime_state.frenzy else 2)
			for i in warnings.size():
				ok = ok and warnings[i].charge_index == i + 1 and warnings[i].tracking
				if i > 0:
					ok = ok and warnings[i].origin == warnings[i - 1].landing
		else:
			ok = ok and warnings.size() == 1 and warnings[0].direct_hit and warnings[0].center == a.cell
	return ok


## 同一座教堂内实际触发复起，再对比完好和破坏廊柱后的万军之剑。
func _cathedral_warnings(view: BattleMapView, viewport: SubViewport) -> bool:
	var run := AdventureRunLifecycle.build_run(1196, AdventureDefinition.new())
	var entry := EnemyReworkFixture.cathedral_entry(run)
	if not entry.ok:
		return false
	var c := BattleController.new()
	c.setup(AdventureBattleScenarioBuilder.build(run, entry.payload))
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	for i in c.player_units.size():
		var player := c.player_units[i]
		player.is_deployed = true
		player.set_hex_cell(Vector2i(4 + i, 9), c.map_data)
	var boss := c.enemy_units[0]
	c.current_unit = boss
	ChapterTwoEnemyRules.on_battle_started(c)
	var ok := true
	var full := 0
	for key in ["verdict", "blades", "broken"]:
		if key == "blades":
			c.push_action_frame(BattleActionFrame.create(Callable(BattleDeathService, "request_execution"), [c, c.player_units[0], boss]))
			boss = c.enemy_units.back()
			c.current_unit = boss
		if key == "broken":
			c.apply_object_damage(c.player_units[0], c.cathedral.pillars[0], 8)
		else:
			var id := &"paladin_verdict" if key == "verdict" else &"god_blades"
			for move in boss.enemy_state.enemy_data.moves:
				if move.move_id == id:
					boss.enemy_state.intent_plan = EnemyMovePlanner.commit(c, boss, move, 1)
		var before := c.rng.state
		view.setup(null, c)
		view.queue_redraw()
		for i in 4:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var path := DiagnosticArtifacts.path("screenshots/chaptertwo/cathedral-%s.png" % key)
		ok = viewport.get_texture().get_image().save_png(path) == OK and ok
		var warnings := EnemyIntentPresentation.area_warnings(c)
		if c.rng.state != before or warnings.is_empty():
			return false
		if key == "blades":
			full = warnings[0].cells.size()
		if key == "broken":
			ok = ok and warnings[0].cells.size() < full
	return ok
