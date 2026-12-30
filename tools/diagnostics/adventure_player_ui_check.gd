extends Node

var failures: Array[String] = []
const SIZES := [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1080)]


func _ready() -> void:
	var session := AdventureSessionService.new()
	session.save_store = AdventureSaveStore.new("adventure_player_ui_diagnostic")
	session.start_new_demo(20260921)
	var scene := (load("res://scenes/adventure_map_scene.tscn") as PackedScene).instantiate() as AdventureMapScene
	scene.session = session
	add_child(scene)
	await _settle()
	var hero := scene.run_state.party[0]
	hero.inventory.clear()
	session.status_message.emit("常规行动")
	_check(not scene._notice.visible, "routine actions should stay silent")
	session.report_failure("保存失败")
	_check(scene._notice.visible and scene._notice.text == "保存失败", "failed actions must remain visible")
	scene._notice.hide()
	scene._show_inventory(hero.adventure_character_id)
	_check(scene.modal_body.find_child("EmptyBag", true, false) != null, "empty shared bag lacks its illustration")
	scene._close_browser()
	hero.gain_talent_progress("curse")
	var items := ["heavy_greatsword", "arcane_pendant", "ranger_dagger_crossbow", "druid_star_firefly", "potion_haste", "sealed_reliquary"]
	for index in range(hero.inventory_capacity):
		var item := InventoryStack.new()
		item.item_data = load("res://resources/items/%s.tres" % items[index % items.size()])
		item.stack_id = "full_inventory_%d" % index
		hero.inventory.append(item)
	var card_stack := CardStack.new()
	card_stack.card_data = load("res://resources/cards/battle_slam.tres")
	card_stack.stack_id = "player_ui_card"
	card_stack.count = 3
	hero.deck.assign([card_stack])
	hero.card_adventure_modifiers[card_stack.stack_id] = {"element": BattleSurfaceState.Element.FIRE}
	var druid := scene.run_state.party[2]
	var moonlight := CardStack.new()
	moonlight.card_data = load("res://resources/cards/druid_moonlit_mend.tres")
	druid.deck.assign([moonlight])
	scene._refresh()
	for target in SIZES:
		get_window().size = target
		get_window().content_scale_size = target
		await _settle()
		_check_strip(scene.party_list)
		await _capture("map_%d" % target.x)
		scene._show_inventory(hero.adventure_character_id)
		await _settle()
		var close := _find_button(scene.modal_layer, "关闭")
		_check(close != null, "inventory has no close control")
		if close != null:
			_check(_outside_scroll(close), "inventory close is inside the overflowing item list")
			_check(Rect2(Vector2.ZERO, target).encloses(close.get_global_rect()), "inventory close leaves supported viewport")
			_check(scene.modal_scroll.get_global_rect().end.y <= close.get_global_rect().position.y, "inventory footer overlaps the visible item list")
			var close_position := close.get_global_rect()
			var bag := scene.modal_body.find_child("SharedBagScroll", true, false) as ScrollContainer
			var gear := scene.modal_body.find_child("WornEquipmentScroll", true, false) as ScrollContainer
			_check(scene.modal_scroll.get_global_rect().encloses(bag.get_global_rect()) and gear.get_global_rect().end.x < bag.get_global_rect().position.x, "bag and equipment should fit side by side")
			await _capture("inventory_%d" % target.x)
			bag.scroll_vertical = 300
			await _settle()
			var offset := bag.scroll_vertical
			_check(offset > 0 and close.get_global_rect() == close_position and gear.scroll_vertical == 0, "bag should scroll alone")
			_find_button(gear, "详情").pressed.emit()
			await _settle()
			_find_button(scene.modal_body, "返回").pressed.emit()
			await _settle()
			bag = scene.modal_body.find_child("SharedBagScroll", true, false) as ScrollContainer
			_check(bag.scroll_vertical == offset, "equipment details lost bag position")
			_find_button(scene.modal_body, druid.get_character_name()).pressed.emit()
			await _settle()
			bag = scene.modal_body.find_child("SharedBagScroll", true, false) as ScrollContainer
			_check(bag.scroll_vertical == offset and scene.inventory_hero_id == druid.adventure_character_id, "wearer switch lost shared bag position")
			bag.scroll_vertical = int(bag.get_v_scroll_bar().max_value)
			await _settle()
			_check(bag.scroll_vertical > offset, "cannot reach last shared item")
			var consumables := scene.modal_body.find_child("Consumables", true, false) as Button
			consumables.button_pressed = true
			consumables.pressed.emit()
			await _settle()
			var count := hero.inventory.filter(func(stack: InventoryStack) -> bool: return stack.item_data is ConsumableData).size()
			_check(bag.scroll_vertical == 0 and bag.get_child(0).get_child_count() == count, "consumable filter kept stale rows or offset")
			_find_button(scene.modal_body, hero.get_character_name()).pressed.emit()
			await _settle()
			consumables = scene.modal_body.find_child("Consumables", true, false) as Button
			_check(consumables.button_pressed, "wearer switch lost bag filter")
		if close != null:
			close.pressed.emit()
			_check(not scene.modal_layer.visible and scene.is_inside_tree(), "close did not return to the map")
		var deck_button := scene.party_list.get_child(0).find_child("DeckButton", true, false) as Button
		_check(deck_button != null, "party member has no deck entry")
		if deck_button == null:
			continue
		var before := [hero.deck.duplicate(), card_stack.count, hero.card_adventure_modifiers.duplicate(true), scene.run_state.random_streams.get_stream(&"shop").state, scene.run_state.gold]
		deck_button.pressed.emit()
		await _settle()
		var deck := scene.modal_body.find_child("AdventureDeckView", true, false)
		_check(deck != null and scene.modal_layer.visible, "deck entry did not open a deck browser")
		if deck == null:
			continue
		var list := deck.get("card_list") as ItemList
		var detail := deck.get("detail") as CardInspectionContent
		_check(detail.size.x == BattleTheme.DETAIL_WIDTH, "deck detail must share the fixed inspection width")
		_check(list.item_count == 1 and list.get_item_text(0).contains("×3"), "deck browser lost stack quantities")
		_check(detail.title.text == card_stack.card_data.card_name and not detail.main_rules.text.is_empty(), "card selection did not show its rules")
		_check(detail.runtime.text.contains("火"), "deck detail omitted the adventure infusion")
		_check(Rect2(Vector2.ZERO, target).encloses(detail.get_global_rect()) and detail.scroll.size.y >= 144, "deck detail lacks visible reading space")
		_check(scene.modal_scroll.get_global_rect().encloses(detail.get_global_rect()), "deck detail is clipped by the modal")
		await _capture("deck_%d" % target.x)
		var druid_button := _find_button(scene.modal_panel, druid.get_character_name())
		_check(druid_button != null, "deck browser cannot switch heroes")
		if druid_button != null:
			druid_button.pressed.emit()
			await _settle()
			_check(scene.modal_title.text.contains(druid.get_character_name()), "hero switch kept the previous deck")
			var druid_view := scene.modal_body.find_child("AdventureDeckView", true, false)
			var druid_detail := druid_view.get("detail") as CardInspectionContent
			_check(druid_detail.size.x == BattleTheme.DETAIL_WIDTH, "hero switching changes deck detail width")
			_check_moonlight_face(druid_detail, moonlight.card_data, CardEnums.DruidOrientation.UPRIGHT)
			druid_detail.face_button.pressed.emit()
			_check_moonlight_face(druid_detail, moonlight.card_data, CardEnums.DruidOrientation.INVERTED)
			druid_detail.face_button.pressed.emit()
			_check_moonlight_face(druid_detail, moonlight.card_data, CardEnums.DruidOrientation.UPRIGHT)
		_check(before == [hero.deck, card_stack.count, hero.card_adventure_modifiers, scene.run_state.random_streams.get_stream(&"shop").state, scene.run_state.gold], "deck inspection changed run data")
		_find_button(scene.modal_layer, "关闭").pressed.emit()
		_check(not scene.modal_layer.visible, "deck close did not return to map")
	# Large decks and long rules scroll independently; selection and empty states stay readable.
	get_window().size = SIZES[0]
	get_window().content_scale_size = SIZES[0]
	hero.deck.clear()
	for index in range(50):
		var entry := CardStack.new()
		entry.card_data = card_stack.card_data.duplicate()
		entry.card_data.card_name = "卡组测试 %02d" % index
		entry.card_data.card_text = "你对敌人进行一次武器打击。\n".repeat(30) + "最后一行"
		hero.deck.append(entry)
	scene._show_deck(hero.adventure_character_id)
	await _settle()
	var large_view := scene.modal_body.find_child("AdventureDeckView", true, false)
	var large_list := large_view.get("card_list") as ItemList
	var large_detail := large_view.get("detail") as CardInspectionContent
	_check(large_list.item_count == 50 and large_list.get_v_scroll_bar().max_value > large_list.get_v_scroll_bar().page, "large deck cannot scroll to every card")
	large_list.select(49)
	large_list.ensure_current_is_visible()
	large_list.item_selected.emit(49)
	await _settle()
	_check(large_detail.title.text == "卡组测试 49", "last deck entry selects the wrong card")
	large_detail.scroll.scroll_vertical = int(large_detail.scroll.get_v_scroll_bar().max_value)
	await _settle()
	_check(large_detail.scroll.scroll_vertical > 0 and large_detail.main_rules.text.ends_with("最后一行"), "long rules cannot reach their end")
	await _capture("large_deck_bottom_1280")
	hero.deck.clear()
	scene._show_deck(hero.adventure_character_id)
	await _settle()
	var empty_view := scene.modal_body.find_child("AdventureDeckView", true, false)
	_check((empty_view.get("card_list") as ItemList).item_count == 0 and (empty_view.get("empty_label") as Label).visible and not (empty_view.get("detail") as Control).visible, "empty deck leaves stale card details")
	var cancel := InputEventKey.new()
	cancel.keycode = KEY_ESCAPE
	cancel.pressed = true
	get_viewport().push_input(cancel)
	await _settle()
	_check(not scene.modal_layer.visible, "Esc does not close the deck browser")
	# Mandatory recovery dialogs retain their existing return-to-menu escape.
	scene._show_simple_modal("战斗待处理", "测试已锁定的战斗", "进入战斗", func(): pass)
	_check(_find_button(scene.modal_layer, "保存并回到主菜单") != null, "read-only modal changed the recovery dialog footer")
	scene.free()
	session.save_store.delete_save()
	session.free()
	if failures.is_empty():
		print("ADVENTURE_PLAYER_UI_CHECK: PASS")
	else:
		for failure in failures:
			push_error("ADVENTURE_PLAYER_UI_CHECK: " + failure)
	get_tree().quit(0 if failures.is_empty() else 1)


func _check_strip(strip: Control) -> void:
	var width: float = strip.get_child(0).size.x
	var labels := {"BagButton": "背包", "DeckButton": "卡组", "CurseButton": "诅咒"}
	for panel in strip.get_children():
		_check(absf(panel.size.x - width) <= 1, "pending talent changes relative party widths")
		for key in labels:
			var button := panel.find_child(key, true, false) as Button
			_check(button != null and button.text == labels[key] and button.icon != null and button.vertical_icon_alignment == VERTICAL_ALIGNMENT_TOP, "expected icon above caption for " + key)


func _check_moonlight_face(detail: CardInspectionContent, card: CardData, orientation: CardEnums.DruidOrientation) -> void:
	var context := {"druid_orientation": orientation}
	var title := card.get_display_name_for_context(context)
	var rules := card.get_description_for_context(context).strip_edges()
	_check(detail.title.text == title, "deck shows the wrong face for " + title)
	_check(not rules.is_empty() and detail.main_rules.text == rules, "deck shows the wrong rules for " + title)
	_check(card.artwork != null and detail.face.artwork.texture == card.artwork, "deck shows the wrong artwork for " + title)


func _find_button(root: Node, label: String) -> Button:
	if root is Button and root.text == label:
		return root
	for child in root.get_children():
		var result := _find_button(child, label)
		if result != null:
			return result
	return null


func _outside_scroll(node: Node) -> bool:
	while node != null:
		if node is ScrollContainer:
			return false
		node = node.get_parent()
	return true


func _settle() -> void:
	for frame in range(5):
		await get_tree().process_frame


func _capture(state: String) -> void:
	if DisplayServer.get_name() == "headless" or not OS.get_cmdline_user_args().has("--capture"):
		return
	await RenderingServer.frame_post_draw
	var directory := DiagnosticArtifacts.path("screenshots/adventure_player_ui")
	DirAccess.make_dir_recursive_absolute(directory)
	_check(get_viewport().get_texture().get_image().save_png(directory.path_join(state + ".png")) == OK, "capture failed")


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
