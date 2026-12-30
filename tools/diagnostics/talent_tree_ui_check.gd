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
	scene._refresh()
	var entry := scene.party_list.get_child(0).find_child("TalentButton", true, false) as Button
	_check(entry != null and entry.tooltip_text.contains("待选天赋 2 层"), "hero seal shows the pending count")
	entry.pressed.emit()
	var panel := scene.modal_body.get_child(0) as AdventureTalentPanel
	var key := panel.selected
	_check(panel.branches.buttons.size() == 18 and panel.find_child("ConfirmTalent", true, false) != null, "18 talents and one confirmation")
	_check(panel.progress.get_node("Learned").text.contains("待选 2 层") and panel.progress.get_node("NextGoal").text.contains("第 2 层进度"), "next goal separate from pending")
	panel.branches.buttons["protection"].pressed.emit()
	_check(panel.status.text.contains("请先完成第 0 层") and panel.find_child("ConfirmTalent", true, false) == null, "later choice locked until previous one")
	panel.branches.buttons["swap"].pressed.emit()
	_check(panel.status.text.contains("本层可选诅咒或通用") and panel.find_child("ConfirmTalent", true, false) == null, "opposite branch unavailable")
	_check(hero.learned_talents.is_empty() and hero.pending_talent_routes.size() == 2, "preview preserves progress")
	panel.branches.buttons[key].pressed.emit()
	if DisplayServer.get_name() != "headless":
		await _capture("talents.png", Vector2i(1280, 720), scene)
	panel.find_child("ConfirmTalent", true, false).pressed.emit()
	_check(hero.learned_talents.size() == 1 and panel.tier == 1 and TalentCatalog.ready(hero, "blessing"), "learn and stay")
	scene._hide_modal()
	scene._show_talents(hero.adventure_character_id)
	panel = scene.modal_body.get_child(0)
	_check(panel.tier == 1 and TalentCatalog.ready(hero, "blessing") and hero.curse_progress == 0, "reopen")
	panel._select(TalentCatalog.tree(hero)[1][2])
	panel.find_child("ConfirmTalent", true, false).pressed.emit()
	_check(panel.tier == 2 and hero.pending_talent_routes.is_empty() and hero.learned_talents[1] == "protection", "second choice after reopen")
	if DisplayServer.get_name() != "headless":
		await _capture("talents_narrow.png", Vector2i(900, 720), scene)
		_check(panel.size.x <= 852, "narrow tree fits")
	_check(panel.find_child("ConfirmTalent", true, false) == null, "locked tree has no confirmation")
	for member in session.current_run.party:
		scene._show_talents(member.adventure_character_id)
		panel = scene.modal_body.get_child(0)
		for row in TalentCatalog.tree(member):
			for talent in row:
				_check(panel.branches.buttons.has(talent) and panel.branches.GLYPHS.has(talent), "node and glyph " + talent)
	hero.gain_talent_progress("curse", 4)
	scene._show_talents(hero.adventure_character_id)
	panel = scene.modal_body.get_child(0)
	panel.find_child("ConfirmTalent", true, false).pressed.emit()
	panel._select("forbidden_copy")
	var learn := panel.find_child("ConfirmTalent", true, false) as Button
	_check(learn != null and learn.disabled and panel.choices.size() == 3, "copy requires source and target")
	panel.choices[0].select(1)
	panel.choices[0].item_selected.emit(1)
	_check(panel.choices[1].is_item_disabled(1) and learn.disabled, "source cannot also be target")
	panel.choices[1].select(2)
	panel.choices[1].item_selected.emit(2)
	_check(not learn.disabled and panel.choices[2].is_item_disabled(2), "optional second target cannot repeat first")
	scene._member_tabs.get_child(0).pressed.emit()
	_check(scene.modal_body.get_child(0) == panel and not learn.disabled, "reselecting current member reset card picks")
	panel._select("forge")
	_check(panel.branches.buttons.forge.button_pressed and not panel.branches.buttons.forbidden_copy.button_pressed, "multiple talents selected")
	_check(panel.choices.size() == 2 and panel.find_child("ConfirmTalent", true, false).disabled, "changing talent clears picks")
	scene._close_browser()
	_check(hero.learned_talents.size() == 3 and hero.pending_talent_routes.size() == 1, "closing keeps pending tier")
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
