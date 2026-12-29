extends Node
var failures := 0
var OUTPUT := DiagnosticArtifacts.path("screenshots/hex-overworld")

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUTPUT)
	var session := AdventureSessionService.new()
	session.save_store = DiagnosticArtifacts.chapter_store("talent_tree_visual")
	session.start_new_demo(20260921)
	var packed := load("res://scenes/adventure_map_scene.tscn") as PackedScene
	var scene := packed.instantiate() as AdventureMapScene
	scene.session = session
	add_child(scene)
	scene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var hero := session.current_run.party[0]
	hero.gain_talent_progress("curse")
	hero.gain_talent_progress("blessing")
	scene._show_talents(hero.adventure_character_id)
	var panel := scene.modal_body.get_child(0) as AdventureTalentPanel
	var key := panel.selected
	_check(panel.find_children("*", "Button", true, false).size() == 19, "18 talents and one locked route")
	_check(panel.get_child(0).text.contains("待选 2 层") and panel.get_child(0).text.contains("第 2 层进度"), "next goal separate from pending")
	panel._select("protection")
	_check(panel.get_child(-1).text.contains("请先完成第 0 层"), "later choice locked until previous one")
	panel._select("swap")
	_check(panel.get_child(-1).text.contains("另一条路线"), "opposite branch unavailable")
	panel._select(key)
	if DisplayServer.get_name() != "headless":
		await _capture("talents.png", Vector2i(1280, 720), scene)
	panel._confirm("curse", 0, key)
	_check(hero.learned_talents.size() == 1 and panel.tier == 1 and TalentCatalog.ready(hero, "blessing"), "learn and stay")
	scene._hide_modal()
	scene._show_talents(hero.adventure_character_id)
	panel = scene.modal_body.get_child(0)
	_check(panel.tier == 1 and TalentCatalog.ready(hero, "blessing") and hero.curse_progress == 0, "reopen")
	panel._select(TalentCatalog.tree(hero)[1][2])
	panel._confirm("blessing", 1, panel.selected)
	_check(panel.tier == 2 and hero.pending_talent_routes.is_empty() and hero.learned_talents[1] == "protection", "second choice after reopen")
	if DisplayServer.get_name() != "headless":
		await _capture("talents_narrow.png", Vector2i(900, 720), scene)
		_check(panel.size.x <= 852, "narrow tree fits")
	scene.free()
	session.save_store.delete_save()
	session.free()
	print("TALENT_TREE_UI: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(0 if failures == 0 else 1)

func _capture(filename: String, window_size: Vector2i, scene: Control) -> void:
	# 桌面保存的全屏设置可能在场景启动后才生效。只对诊断窗口切回窗口模式并等待实际尺寸稳定。
	get_window().content_scale_size = window_size
	var stable_frames := 0
	for attempt in range(150):
		if get_window().mode != Window.MODE_WINDOWED:
			get_window().mode = Window.MODE_WINDOWED
		if get_window().size != window_size:
			get_window().size = window_size
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		# 窗口设置和实际绘制的纹理可能相差数帧，桌面切换全屏也会重设尺寸。
		if get_window().mode == Window.MODE_WINDOWED and get_window().size == window_size and Vector2i(get_viewport().get_texture().get_size()) == window_size:
			stable_frames += 1
			if stable_frames >= 10:
				break
		else:
			stable_frames = 0
	var image := get_viewport().get_texture().get_image()
	_check(image.get_size() == window_size, "actual resolution " + filename + str(image.get_size()))
	var error := image.save_png(OUTPUT.path_join(filename))
	_check(error == OK, "screenshot saved: " + filename)
	_check(scene.map_view.size.x > 0 and scene.map_view.size.y > 0, "map retains usable region")
	_check(scene.detail_body.get_global_rect().end.x <= float(window_size.x), "detail pane fits window")
	_check(scene.enemy_health_spin_box.get_global_rect().end.y <= float(window_size.y), "footer remains fully visible " + filename)

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("TALENT_TREE_UI: " + label)
