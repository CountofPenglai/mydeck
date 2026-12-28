extends Node

var failures: Array[String] = []
var session: AdventureSessionService

func _ready() -> void:
	session = AdventureSessionService.new()
	session.save_store = AdventureSaveStore.new("reward_ui_diagnostic")
	session.start_new_demo(20261004)
	if not session.has_method("claim_reward_resource"):
		_check(false, "resource reward claim entry point missing")
	else:
		_test_resources()
	if OS.get_cmdline_user_args().has("--fullscreen-reward"):
		await _test_fullscreen()
	else:
		await _test_ui()
	_finish()

func _test_resources() -> void:
	var run := session.current_run
	var room: AdventureRoomState
	for candidate in run.floor_state.rooms:
		if candidate.room_type == AdventureEnums.RoomType.NORMAL_BATTLE:
			room = candidate
			break
	var payload := AdventureBattleSetupService.create_payload(run, room, AdventureEnums.EncounterTier.WEAK)
	run.begin_transaction(AdventureEnums.TransactionType.BATTLE, payload.battle_id, payload)
	var gold_before := run.gold
	var result := BattleResult.new()
	result.victory = true
	result.battle_id = payload.battle_id
	result.battle_rng_after = payload.battle_rng_start
	_check(session.resolve_pending_battle_result(result), "battle reward creation failed")
	_check(run.gold == gold_before, "resource reward credited before being clicked")
	var reward := run.adventure_flags.pending_reward as Dictionary
	_check(int(reward.gold) > 0, "gold missing from reward list")
	reward.camp_supplies = 3
	_check(session.call("claim_reward_resource", "gold"), "gold cannot be claimed")
	_check(run.gold == gold_before + int(reward.gold), "wrong gold grant")
	_check(not session.call("claim_reward_resource", "gold"), "double click duplicates gold")
	_check(not session.call("claim_reward_resource", "unknown"), "unknown resource accepted")
	var restored := session.save_store.load_run()
	_check(restored != null, "partial reward cannot reload")
	if restored != null:
		session.current_run = restored
		_check(not session.call("claim_reward_resource", "gold"), "reload duplicates claimed gold")
		_check(not session.call("claim_reward_resource", "ritual_points"), "retired ritual points")
		var supplies_before := restored.camp_supplies
		session.settle_pending_reward()
		_check(restored.camp_supplies == supplies_before, "skipped supplies were granted")
		_check(not session.call("claim_reward_resource", "camp_supplies"), "settled reward remains claimable")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

func _finish() -> void:
	session.save_store.delete_save()
	session.free()
	for failure in failures:
		push_error("ADVENTURE_REWARD_UI_CHECK: " + failure)
	if failures.is_empty():
		print("ADVENTURE_REWARD_UI_CHECK: PASS")
	get_tree().quit(0 if failures.is_empty() else 1)


func _make_reward() -> Dictionary:
	session.start_new_demo(20261004)
	var room: AdventureRoomState
	for candidate in session.current_run.floor_state.rooms:
		if candidate.room_type == AdventureEnums.RoomType.ELITE_BATTLE:
			room = candidate
			break
	var reward := session.reward_service.create_battle_reward(session.current_run, room, AdventureEnums.EncounterTier.STRONG)
	reward.gold = 42
	reward.camp_supplies = 2
	_check(not reward.has("gospel_offer"), "archived gospel must not be offered")
	reward.equipment = []
	for item in ["lion_greatsword", "sealed_reliquary", "arcane_pendant"]:
		var path := "res://resources/items/%s.tres" % item
		var equipment := load(path) as EquipmentData
		reward.equipment.append({"id": item, "path": path, "name": equipment.item_name})
	session.current_run.adventure_flags.pending_reward = reward
	return reward


func _test_ui() -> void:
	var reward := _make_reward()
	var scene := (load("res://scenes/adventure_map_scene.tscn") as PackedScene).instantiate() as AdventureMapScene
	scene.session = session
	add_child(scene)
	await _settle()
	var screen := scene.reward_screen
	_check(screen != null and screen.visible and screen.view == "overview", "map did not open reward overview")
	if screen == null:
		scene.free()
		return
	_check_layout(screen, Vector2i(get_viewport().get_visible_rect().size))
	for target in [Vector2i(1280,720), Vector2i(1920,1080), Vector2i(2560,1080)]:
		get_window().size = target
		get_window().content_scale_size = target
		await _settle()
		screen.open(session)
		await _settle()
		_check(screen.resource_buttons.size() == 2 and screen.resource_buttons.has("camp_supplies"), "overview omits actual resource rewards")
		_check(screen.continue_button.text.contains("放弃"), "unclaimed rewards have no explicit skip warning")
		_check_layout(screen, target)
		await _capture("overview_%d" % target.x)
		var before := session.get_pending_reward()
		screen.show_cards()
		await _settle()
		_check(screen.candidate_buttons.size() == (reward.cards as Array).size(), "card faces do not match candidates")
		_check(screen.detail is CardInspectionContent, "card choices lack real card details")
		_check_layout(screen, target)
		await _capture("cards_%d" % target.x)
		var footer_rect := screen.back_button.get_global_rect()
		screen.candidate_scroll.scroll_vertical = 99999
		await _settle()
		_check(screen.back_button.get_global_rect() == footer_rect, "scrolling candidates moves footer")
		var cancel := InputEventAction.new()
		cancel.action = "ui_cancel"
		cancel.pressed = true
		get_viewport().push_input(cancel)
		_check(screen.visible and screen.view == "overview" and session.get_pending_reward() == before, "Esc changes reward state or exits mandatory reward flow")
		screen.show_equipment()
		await _settle()
		_check_layout(screen, target)
		for key in screen._category_faces:
			var face := screen._category_faces[key] as EquipmentCardFace
			_check(is_equal_approx(face.size.x / face.size.y, 0.75), "equipment face is not 3:4")
			_check(face.artwork.texture is AtlasTexture and face.artwork.texture.get_size().x > 100, "missing equipment art")
			for label in [face.name_label, face.range_label, face.category_label]:
				_check(face.safe_area.get_global_rect().encloses(label.get_global_rect()), "equipment text exceeds safe area")
		_check(screen._category_faces.sealed_reliquary.range_label.text == "全职业", "non-weapon shows false attack range")
		await _capture("equipment_%d" % target.x)
		screen._show_special("sealed_reliquary")
		await _settle()
		_check_layout(screen, target)
	# Long titles/rules must stay inside fixed reading and card-face bounds.
	get_window().size = Vector2i(1280,720)
	get_window().content_scale_size = Vector2i(1280,720)
	screen.show_cards()
	await _settle()
	var long_card := CardRegistry.get_card(StringName(reward.cards[0].card_id))
	long_card.card_name = "用以验证完整名称的漫长史诗卡牌".repeat(4)
	long_card.card_text = "你对目标进行一次武器打击。\n".repeat(30) + "末尾规则"
	screen.detail.configure(long_card, {}, false)
	await _settle()
	var inspector := screen.detail as CardInspectionContent
	_check_layout(screen, Vector2i(1280,720))
	_check(inspector.full_title.visible and inspector.scroll.size.y >= 144, "long card title consumes rule reading area")
	inspector.scroll.scroll_vertical = 99999
	await _settle()
	_check(inspector.scroll.scroll_vertical > 0 and inspector.main_rules.text.ends_with("末尾规则"), "long card rules cannot reach end")
	await _capture("long_rules_1280")
	screen.show_equipment()
	await _settle()
	var equipment_face := screen._category_faces.lion_greatsword as EquipmentCardFace
	var long_equipment := (load("res://resources/items/lion_greatsword.tres") as EquipmentData).duplicate(true) as EquipmentData
	long_equipment.item_name = "特别长的装备名称用于测试".repeat(4)
	equipment_face.bind_equipment(long_equipment)
	screen._equipment = long_equipment
	screen._refresh_equipment_detail()
	screen._equipment_rules.text = "装备效果与触发条件。\n".repeat(30) + "装备末尾规则"
	await _settle()
	_check(equipment_face.safe_area.get_global_rect().encloses(equipment_face.name_label.get_global_rect()), "long equipment name expands past card")
	_check(equipment_face.name_label.get_global_rect().end.y <= equipment_face.range_label.get_global_rect().position.y, "equipment name overlaps facts")
	var equipment_scroll := screen._equipment_rules.get_parent() as ScrollContainer
	equipment_scroll.scroll_vertical = 99999
	await _settle()
	_check(equipment_scroll.scroll_vertical > 0, "long equipment rules cannot scroll")
	_check_layout(screen, Vector2i(1280,720))
	await _capture("long_equipment_1280")
	# UI clicks grant exactly once; previews and Back have not mutated anything.
	get_window().size = Vector2i(1280,720)
	get_window().content_scale_size = Vector2i(1280,720)
	screen.show_overview()
	var gold_before := session.current_run.gold
	await _click(screen.resource_buttons.gold)
	_check(session.current_run.gold == gold_before + 42 and screen.resource_buttons.gold.disabled, "gold row does not claim and disable")
	screen.resource_buttons.gold.pressed.emit()
	_check(session.current_run.gold == gold_before + 42, "gold row double click grants twice")
	var supplies_before := session.current_run.camp_supplies
	screen.resource_buttons.camp_supplies.pressed.emit()
	_check(session.current_run.camp_supplies == supplies_before + 2, "camp supply click does not grant")
	var entry: Dictionary = reward.cards[0]
	var hero_id := str(entry.hero_id)
	var hero: CharacterState
	for member in session.current_run.party:
		if member.adventure_character_id == hero_id:
			hero = member
	var deck_before := hero.get_deck_card_count()
	_check(reward.cards.size() == 9, "three choices for each hero")
	screen.show_cards(hero_id)
	_check(screen.candidate_buttons.size() == 3, "separate three-card offer")
	await _click(screen.candidate_buttons[str(entry.id)])
	_check(screen.view == "overview" and hero.get_deck_card_count() == deck_before + 1, "chosen card joins its owner")
	_check(not session.claim_reward_candidate(str(entry.id)), "card can be claimed twice")
	_check(not session.claim_reward_candidate(str(reward.cards[1].id)), "cannot take two from one offer")
	for i in [3, 6]:
		entry = reward.cards[i]
		screen.show_cards(str(entry.hero_id))
		screen.candidate_buttons[str(entry.id)].pressed.emit()
	_check((session.get_pending_reward().claimed_cards as Array).size() == 3, "one pick per party member")
	# 背包已满时所有队员共享限制。腾出一格后才允许领取。
	var full_hero := session.current_run.party[0]
	full_hero.inventory.clear()
	for index in range(full_hero.inventory_capacity):
		var item := load("res://resources/items/heavy_greatsword.tres") as EquipmentData
		_check(CharacterEquipmentModel.add_inventory_item(full_hero, item), "could not populate shared inventory")
	screen.show_equipment()
	await _settle()
	_check(screen.receiver_buttons.is_empty() and screen.take_equipment.disabled, "full backpack can receive equipment")
	_check(not session.claim_reward_candidate("lion_greatsword"), "service accepted a full backpack")
	var receiver := session.current_run.party[1]
	_check(not screen.open_bag.disabled and screen.open_bag.visible, "no way to manage a full bag")
	await _click(screen.candidate_buttons.arcane_pendant)
	await _click(screen.open_bag)
	_check(not screen.visible and scene.modal_panel.is_visible_in_tree(), "bag did not open from equipment choice")
	var discard: Button
	for button in scene.modal_body.find_children("*", "Button", true, false):
		if button.text == "丢弃 1 件":
			discard = button
			break
	_check(discard != null, "no discard action")
	if discard != null:
		await _click(discard)
		_check(not session.has_bag_space() and discard.text == "确认丢弃", "discard needs explicit confirmation")
		await _click(discard)
		_check(session.has_bag_space(), "could not free a slot during reward")
	await _click(scene.modal_footer_button)
	await _settle()
	_check(screen.visible and screen.view == "equipment" and screen._selected.get("id") == "arcane_pendant", "lost equipment choice when returning from bag")
	var inventory_before := receiver.get_inventory_item_count()
	_check(not screen.take_equipment.disabled, "empty space did not enable claim")
	await _click(screen.take_equipment)
	_check(screen.view == "overview" and receiver.get_inventory_item_count() == inventory_before + 1, "equipment did not enter the shared bag and return")
	_check(not session.claim_reward_candidate("lion_greatsword"), "equipment choice limit bypassed")
	await _test_events(screen)
	scene.free()


func _test_events(screen: AdventureRewardScreen) -> void:
	var reward := _make_reward()
	session.current_run.adventure_flags.erase("pending_reward")
	var hero := session.current_run.party[0]
	var candidate: Dictionary = reward.cards[0]
	var pending := {"kind": "single_card", "title": "职业牌奖励", "room_id": reward.room_id, "cards": [candidate], "claimed_cards": {}, "required_card_hero_ids": [candidate.hero_id], "required_equipment": 0, "complete_room": false}
	session.current_run.adventure_flags.pending_event_reward = pending
	screen.open(session, true)
	_check(screen.continue_button.disabled, "mandatory event can be skipped")
	screen._continue()
	_check(session.has_pending_event_reward(), "mandatory event bypassed by continue")
	screen.show_cards(str(candidate.hero_id))
	await _settle()
	await _capture("event_cards_1280")
	screen.candidate_buttons[str(candidate.id)].pressed.emit()
	_check(screen.view == "overview" and not screen.continue_button.disabled, "event card does not unlock Continue")
	var restored := session.save_store.load_run()
	_check(restored != null and (restored.adventure_flags.pending_event_reward.claimed_cards as Dictionary).has(str(candidate.hero_id)), "event claim lost on save")
	screen._continue()
	_check(not session.has_pending_event_reward(), "event completion not settled")
	# Mixed event choices require both equipment and every hero's card.
	pending = {"kind": "chaos", "title": "混乱之门", "room_id": reward.room_id, "equipment": reward.equipment, "claimed_equipment": "", "required_equipment": 1, "cards": [candidate], "claimed_cards": {}, "required_card_hero_ids": [candidate.hero_id], "starts_battle": true}
	session.current_run.adventure_flags.pending_event_reward = pending
	screen.open(session, true)
	screen.show_equipment()
	_check(screen.receiver_buttons.is_empty(), "equipment still asks for recipient")
	screen.take_equipment.pressed.emit()
	_check(screen.continue_button.disabled, "mixed event skips required card after equipment")
	screen.show_cards(str(candidate.hero_id))
	screen.candidate_buttons[str(candidate.id)].pressed.emit()
	_check(not screen.continue_button.disabled and screen.continue_button.text.contains("战斗"), "mixed event never becomes ready for forced battle")
	for kind in ["sealed_reliquary", "arcanist"]:
		session.current_run.adventure_flags.pending_event_reward = {"kind": kind, "title": kind, "room_id": reward.room_id, "complete_room": false, "instructions": "选择一名冒险者。"}
		screen.open(session, true)
		_check(screen.continue_button.disabled, "special event can be skipped: " + kind)
		screen._continue()
		_check(session.has_pending_event_reward(), "special event skipped: " + kind)
		var action: String = "arcanist_pendant" if kind == "arcanist" else kind
		screen._show_special(action)
		await _settle()
		_check_layout(screen, Vector2i(1280,720))
		await _capture(kind + "_1280")
		_check(screen.receiver_buttons.is_empty() and screen.take_equipment != null, "no direct shared item claim")
		screen.take_equipment.pressed.emit()
		_check(not session.has_pending_event_reward(), "special event did not complete: " + kind)
	var floor := session.current_run.floor_state
	var outpost := floor.rooms.filter(func(r): return r.room_type == AdventureEnums.RoomType.SHELTER)[0] as AdventureRoomState
	floor.current_room_id = outpost.room_id
	outpost.shelter_type = AdventureEnums.ShelterType.OUTPOST
	outpost.visited = true
	outpost.content_revealed = true
	var bag := session.shared_bag()
	var id := bag.allocate_instance_id()
	bag.inventory.append(session.reward_service.create_item_stack("res://tools/diagnostics/fixtures/delivery_item.tres", id))
	var begin := session.begin_item_delivery(id)
	_check(begin.ok, "item delivery opens an equipment choice")
	if begin.ok:
		screen.open(session, true)
		screen.show_equipment()
		_check(screen.take_equipment.text == "交付道具并领取" and not screen.take_equipment.disabled, "delivery confirmation")
		screen.take_equipment.pressed.emit()
		_check(not screen.continue_button.disabled and session.get_pending_event_reward().claimed_equipment != "", "delivery unlocks continue")
		screen._continue()
		_check(not session.has_pending_event_reward(), "delivery settled")


func _check_layout(screen: AdventureRewardScreen, target: Vector2i) -> void:
	var viewport_rect := Rect2(Vector2.ZERO, target)
	_check(viewport_rect.encloses(screen.panel.get_global_rect()), "reward panel exceeds %s viewport in %s" % [target, screen.view])
	for button in [screen.back_button, screen.continue_button, screen.save_button]:
		if button.visible:
			_check(viewport_rect.encloses(button.get_global_rect()), "footer offscreen in " + screen.view)
			_check(screen.panel.get_global_rect().encloses(button.get_global_rect()), "footer outside panel in " + screen.view)
			_check(screen.body.get_global_rect().end.y <= button.get_global_rect().position.y, "body overlaps fixed footer")
	if screen.detail != null:
		_check(is_equal_approx(screen.detail.size.x, BattleTheme.DETAIL_WIDTH), "detail width changes in " + screen.view)
		_check(screen.body.get_global_rect().encloses(screen.detail.get_global_rect()), "detail is clipped in " + screen.view)
	if screen.detail is EquipmentInspection:
		var equipment := screen.detail as EquipmentInspection
		var dock := equipment.footer.get_global_rect()
		_check(equipment.scroll.get_global_rect().end.y <= dock.position.y, "equipment rules cover the action buttons")
		_check(equipment.get_global_rect().grow(-9).encloses(dock), "equipment actions touch the binding")
		_check(equipment.title.get_rect().end.y <= equipment._art.position.y, "equipment heading crosses illustration")
	if screen.candidate_grid != null:
		_check(screen.candidate_grid.size.x <= screen.candidate_scroll.size.x, "candidate grid clips horizontally")


func _settle() -> void:
	for frame in range(6):
		await get_tree().process_frame


func _capture(state: String) -> void:
	if DisplayServer.get_name() == "headless" or not OS.get_cmdline_user_args().has("--capture"):
		return
	await RenderingServer.frame_post_draw
	var directory := DiagnosticArtifacts.path("screenshots/reward_ui")
	DirAccess.make_dir_recursive_absolute(directory)
	_check(get_viewport().get_texture().get_image().save_png(directory.path_join(state + ".png")) == OK, "capture failed")


func _click(control: Control) -> void:
	await _settle()
	var location := control.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = location
	get_viewport().push_input(motion, true)
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = location
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		get_viewport().push_input(click, true)
	await _settle()


func _test_fullscreen() -> void:
	# Use the real display backend and project scaling, not a 1:1 test viewport.
	var backend := DisplaySettingsBackend.new()
	backend.apply({"fullscreen": true, "resolution": Vector2i(1280, 720)})
	await get_tree().create_timer(1.0).timeout
	_make_reward()
	var scene := (load("res://scenes/adventure_map_scene.tscn") as PackedScene).instantiate() as AdventureMapScene
	scene.session = session
	add_child(scene)
	await _settle()
	var screen := scene.reward_screen
	var target := Vector2i(get_viewport().get_visible_rect().size)
	print("FULLSCREEN_REWARD initial physical=", get_window().size, " viewport=", target, " screen=", screen.size, " panel=", screen.panel.get_global_rect(), " minimum=", screen.panel.get_combined_minimum_size(), " footer=", screen.continue_button.get_global_rect())
	_check_layout(screen, target)
	await _capture("fullscreen_initial")
	screen.show_cards()
	await _settle()
	_check_layout(screen, target)
	await _capture("fullscreen_cards")
	screen.show_overview()
	await _settle()
	print("FULLSCREEN_REWARD return panel=", screen.panel.get_global_rect(), " minimum=", screen.panel.get_combined_minimum_size(), " footer=", screen.continue_button.get_global_rect())
	_check_layout(screen, target)
	await _capture("fullscreen_return")
	# Change modes while the reward screen is already open.
	backend.apply({"fullscreen": false, "resolution": Vector2i(1280, 720)})
	await get_tree().create_timer(1.0).timeout
	_check_layout(screen, Vector2i(get_viewport().get_visible_rect().size))
	backend.apply({"fullscreen": true, "resolution": Vector2i(1280, 720)})
	await get_tree().create_timer(1.0).timeout
	target = Vector2i(get_viewport().get_visible_rect().size)
	_check_layout(screen, target)
	screen.show_equipment()
	await _settle()
	_check_layout(screen, target)
	await _capture("fullscreen_equipment")
	screen.show_overview()
	await _settle()
	await _click(screen.continue_button)
	_check(not session.has_pending_reward() and not screen.visible, "fullscreen confirmation button cannot be clicked")
	scene.free()
	backend.apply({"fullscreen": false, "resolution": Vector2i(1280, 720)})
