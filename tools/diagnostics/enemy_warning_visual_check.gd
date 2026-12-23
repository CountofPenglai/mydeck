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
	a.enemy_state.enemy_data.move_weights = {&"phalanx_hammer": 10}
	b.enemy_state.enemy_data.move_weights = {&"phalanx_echo": 10}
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
	var path := DiagnosticArtifacts.path("screenshots/enemy-moves-rework-1217/enemy-warnings.png")
	var ok := image.save_png(path) == OK and EnemyIntentPresentation.area_warnings(c).size() == 2 and c.rng.state == before
	ok = ok and not view._unit_label_text(a).contains("牌") and view._unit_label_text(t).contains("牌")
	ok = await _ship_warnings(view, viewport) and ok
	print("ENEMY_WARNING_VISUAL: %s" % ("PASS" if ok else "FAIL"))
	get_tree().quit(0 if ok else 1)


## 同一路线来回时仍要能区分两段次序。另留一张锁区与中心伤害的对照图。
func _ship_warnings(view: BattleMapView, viewport: SubViewport) -> bool:
	var ok := true
	for move in [&"abyss_charge", &"abyss_sink"]:
		var c := EnemyReworkFixture.create([&"abyss_scale"])
		var u := c.current_unit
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
		var path := DiagnosticArtifacts.path("screenshots/enemy-moves-rework-1217/%s.png" % move)
		var warnings := EnemyIntentPresentation.area_warnings(c)
		ok = viewport.get_texture().get_image().save_png(path) == OK and ok
		ok = ok and c.rng.state == before and warnings.size() == (2 if move == &"abyss_charge" else 1)
	return ok
