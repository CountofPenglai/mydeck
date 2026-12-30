extends Node
var failures := 0
var OUTPUT := DiagnosticArtifacts.path("screenshots/hex-overworld")

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUTPUT)
	var session := AdventureSessionService.new()
	session.save_store = DiagnosticArtifacts.chapter_store("hex_diagnostic_visual")
	session.start_new_demo(20260921)
	var packed := load("res://scenes/adventure_map_scene.tscn") as PackedScene
	var scene := packed.instantiate() as AdventureMapScene
	scene.session = session
	add_child(scene)
	scene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _capture("map_1280.png", Vector2i(1280, 720), scene)
	# Actual independent nodes, including six-corner hit testing.
	_check(scene.map_view.room_nodes.size() == 48, "48 tile nodes rendered")
	var first := session.current_run.floor_state.get_current_room()
	var tile := scene.map_view.room_nodes[first.room_id] as AdventureHexTile
	_check(not tile._has_point(Vector2.ZERO), "transparent corner rejects mouse")
	_check(tile._has_point(tile.size * 0.5), "tile center accepts mouse")
	var hidden: AdventureRoomState
	for room in session.current_run.floor_state.rooms:
		if room.back_type == AdventureEnums.BackType.MYSTERY and room.room_type == AdventureEnums.RoomType.SHOP:
			hidden = room
			break
	scene.selected_room_id = hidden.room_id
	scene._refresh()
	var unknown := scene.detail_body.text
	_check(scene.detail_title.text == "?" and unknown.contains("概率 10%"), "initial odds")
	# 保持位置和路线不动，排除行程提示对文字的影响。
	hidden.room_type = AdventureEnums.RoomType.MYSTERY
	hidden.content_id = "mystery"
	scene._refresh()
	_check(scene.detail_title.text == "?" and scene.detail_body.text == unknown, "hidden shop and mystery indistinguishable")
	for value in [3, 4, 6, 7]:
		session.current_run.corruption = value
		scene._refresh()
		var percent := 5 if value == 3 else (15 if value == 7 else 10)
		_check(scene.detail_body.text.contains("概率 %d%%" % percent), "corruption odds %d" % value)
	session.current_run.corruption = 5
	hidden.scouted = true
	hidden.content_revealed = true
	scene._refresh()
	_check(scene.detail_title.text == "已侦查的问号" and scene.detail_body.text.contains("跳过普通战斗判定"), "scouted without revealing an event")
	hidden.scouted = false
	hidden.content_revealed = false
	hidden.room_type = AdventureEnums.RoomType.SHOP
	hidden.content_id = "shop_hidden"
	scene._refresh()
	await _capture("map_narrow.png", Vector2i(900, 720), scene)
	session.current_run.floor_index = 1
	session.current_run.floor_state = AdventureMapGenerator.new().generate(777, 1)
	AdventureShopService.initialize_map(session.current_run)
	var floor := session.current_run.floor_state
	AdventureDangerService.advance(floor, session.current_run.random_streams.get_stream(&"enemies"), 12)
	for room in floor.rooms:
		if room.room_type == AdventureEnums.RoomType.CHEST:
			floor.current_room_id = floor.get_adjacent_rooms(room.room_id)[0].room_id
			scene.selected_room_id = room.room_id
			_check(AdventureRevealService.scout(session.current_run).has(room.room_id), "nearby chest")
			break
	scene._refresh()
	_check(scene.detail_title.text == "宝箱" and scene.detail_body.text.contains("20 金币"), "chest revealed with loot")
	await _capture("map_treasure.png", Vector2i(1280, 720), scene)
	AdventureDangerService.advance(floor, session.current_run.random_streams.get_stream(&"enemies"), 5)
	for room in floor.rooms:
		if room.room_type == AdventureEnums.RoomType.NORMAL_BATTLE:
			room.content_revealed = true
			scene.selected_room_id = room.room_id
			break
	scene._refresh()
	_check(scene.detail_title.text == "强敌拦截" and scene.detail_body.text.contains("预计危险 18") and scene.detail_body.text.contains("5 金币"), "interception forecast and reward")
	_check(scene.danger_label.text.contains("受咒 4"), "public curse count")
	_check(scene.detail_body.text.contains("本层受咒") and not scene.detail_body.text.contains("HP"), "no names before interception roll")
	await _capture("map_chapter2_scout.png", Vector2i(1280, 720), scene)
	_check(not scene.detail_body.text.contains("可选行动"), "normal battles have no event choices")
	floor.danger = 11
	floor.danger_curses.resize(2)
	for room in floor.rooms:
		if room.room_type == AdventureEnums.RoomType.NORMAL_BATTLE:
			scene.selected_room_id = room.room_id
			room.content_revealed = false
			scene._refresh()
			_check(scene.detail_body.text.contains("危险升至 12") and not scene.detail_body.text.contains("HP"), "unrevealed tile warns about threshold without revealing encounter")
			room.content_revealed = true
			break
	scene._refresh()
	_check(scene.detail_body.text.contains("HP") and scene.detail_body.text.contains("40%"), "scouted combat shows health and danger damage")
	await _capture("map_danger_preview.png", Vector2i(1280, 720), scene)
	var id := session.current_run.party[0].adventure_character_id
	scene._show_curse_zone(id)
	_check(scene.modal_layer.visible and scene.modal_footer_button.text == "关闭", "curse zone has local close")
	if scene.modal_footer_button.text == "关闭":
		scene.modal_footer_button.pressed.emit()
		_check(not scene.modal_layer.visible and scene.is_inside_tree(), "curse footer returns to map")
	scene._show_curse_zone(id)
	var cancel := InputEventAction.new()
	cancel.action = &"ui_cancel"
	cancel.pressed = true
	scene._input(cancel)
	_check(not scene.modal_layer.visible and scene.is_inside_tree(), "escape returns to map")
	scene.free()
	session.save_store.delete_save()
	session.free()
	print("HEX_VISUAL: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(0 if failures == 0 else 1)

func _capture(filename: String, window_size: Vector2i, scene: Control) -> void:
	if DisplayServer.get_name() == "headless":
		# 无渲染器时仍校验地图节点与详情文字。
		await get_tree().process_frame
		return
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
	_check(scene.detail_body.get_global_rect().end.x <= float(window_size.x), "detail pane fits " + filename)
	_check(scene.enemy_health_spin_box.get_global_rect().end.y <= float(window_size.y), "footer remains fully visible " + filename)

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("HEX_VISUAL: " + label)
