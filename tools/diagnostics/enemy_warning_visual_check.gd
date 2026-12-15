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
	var path := DiagnosticArtifacts.path("screenshots/2026-12-16-two-chapter/enemy-warnings.png")
	var ok := image.save_png(path) == OK and EnemyIntentPresentation.area_warnings(c).size() == 2 and c.rng.state == before
	ok = ok and not view._unit_label_text(a).contains("牌") and view._unit_label_text(t).contains("牌")
	print("ENEMY_WARNING_VISUAL: %s" % ("PASS" if ok else "FAIL"))
	get_tree().quit(0 if ok else 1)
