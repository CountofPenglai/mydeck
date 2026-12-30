extends Node

var failures := 0

func _ready() -> void:
	var session := AdventureSessionService.new()
	session.save_store = DiagnosticArtifacts.chapter_store("card_id_menu_test", "card_id_menu_legacy_test")
	session.save_store.delete_save()
	var file := FileAccess.open(session.save_store.save_path, FileAccess.WRITE)
	file.store_string('{"version":7}')
	file.close()
	session.current_run = session.save_store.load_run()
	var menu := MainMenuScene.new()
	menu.session = session
	add_child(menu)
	for i in range(5): await get_tree().process_frame
	_check(FileAccess.file_exists(session.save_store.save_path), "opening menu never deletes old progress")
	_check(not menu.start_button.disabled and menu.continue_button.disabled, "old save blocks only continue")
	# A failed preservation assertion must not accidentally navigate away from this diagnostic.
	if session.get_menu_state().requires_confirmation:
		menu._request_start()
	_check(menu.new_game_confirmation.visible, "start displays overwrite warning")
	if OS.get_cmdline_user_args().has("--capture-card-ui") and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(DiagnosticArtifacts.path("screenshots/card_identity/new-run-confirmation.png"))
	menu.new_game_confirmation.hide()
	_check(FileAccess.file_exists(session.save_store.save_path), "cancel preserves old progress")
	menu.queue_free()
	await get_tree().process_frame
	var page := CardEncyclopedia.new()
	add_child(page)
	var card := CardRegistry.get_card(CardIds.DRUID_SPIRIT_RESERVE)
	page.show_card(card, false)
	_check(page.selected_card == card and page.detail_title.text.contains("蓄灵"), "ID object appears in real encyclopedia")
	page.show_card(card, true)
	_check(page.detail_title.text.contains("唤流"), "same ID supports reverse face")
	page.queue_free()
	await get_tree().process_frame
	await _test_loaded_adventure_ui(session)
	session.save_store.delete_save()
	session.free()
	if failures == 0: print("CARD_IDENTITY_UI: PASS")
	get_tree().quit(failures)

func _test_loaded_adventure_ui(session: AdventureSessionService) -> void:
	_check(session.start_new_game(5312, true).ok, "confirmed new adventure replaces retained old UI fixture")
	var run := session.current_run
	var shop: AdventureRoomState
	for room in run.floor_state.rooms:
		if room.room_type == AdventureEnums.RoomType.SHOP and not room.is_black_market():
			shop = room
			break
	run.floor_state.current_room_id = shop.room_id
	shop.visited = true
	shop.shop_initialized = true
	var card := CardRegistry.get_card(CardIds.WARRIOR_UNFINISHED_GUARD)
	_check(card.resource_path.is_empty(), "UI input is an independent pathless card")
	shop.shop_stock.assign([{"kind": "card", "card_id": str(card.card_id), "name": card.card_name, "hero_id": run.party[0].adventure_character_id, "price": 9, "sold": false}])
	_check(session.save_store.save_run(run) == OK, "UI fixture persists")
	session.current_run = session.save_store.load_run()
	_check(session.current_run != null and session.get_menu_state().can_continue, "new save enables continue")
	if session.current_run == null: return
	var scene := (load("res://scenes/adventure_map_scene.tscn") as PackedScene).instantiate() as AdventureMapScene
	scene.session = session
	add_child(scene)
	await get_tree().process_frame
	_check(_find_card_button(scene.action_list, card.card_name) == null, "no repeated stock rows on the map")
	scene._open_market(0)
	var shelf := scene.market
	shelf._buttons[0].hover.emit(false)
	shelf._read_hover()
	var preview := shelf._sheet.reading.get_child(0) as CardInspectionContent
	_check(shelf._buttons[0].accessibility_name.contains(card.card_name) and preview._card.card_id == card.card_id, "loaded ID stock has a named tile and preview")
	scene._hide_modal()
	session.current_run.adventure_flags["pending_reward"] = {"cards": [{"id": "ui_candidate", "card_id": str(card.card_id), "name": card.card_name, "hero_id": session.current_run.party[0].adventure_character_id}], "equipment": [], "claimed_cards": [], "max_cards": 1, "max_equipment": 0, "settled": false}
	_check(session.save_store.save_run(session.current_run) == OK, "reward UI fixture persists")
	session.current_run = session.save_store.load_run()
	scene.run_state = session.current_run
	scene._show_reward_modal()
	await get_tree().process_frame
	# Rewards use the two-level selection screen; the old modal body stays hidden.
	scene.reward_screen.show_cards()
	await get_tree().process_frame
	var detail := scene.reward_screen.detail as CardInspectionContent
	_check(detail != null and detail._card.card_id == card.card_id and detail.title.text == card.card_name
		and detail.main_rules.text == RulesTextFormatter.card_sections(card).body,
		"loaded ID reward shows name and full rules without resource path")
	if OS.get_cmdline_user_args().has("--capture-card-ui") and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(DiagnosticArtifacts.path("screenshots/card_identity/reward.png"))
	scene.queue_free()
	await get_tree().process_frame

func _find_card_button(parent: Node, card_name: String) -> Button:
	for child in parent.get_children():
		if child is Button and child.text.contains(card_name): return child
	return null

func _check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		printerr("CARD_IDENTITY_UI: FAIL " + message)
