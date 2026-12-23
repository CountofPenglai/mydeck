extends Node

var exit_code := 0


func _ready() -> void:
	var scene := load("res://scenes/adventure_map_scene.tscn") as PackedScene
	if scene == null:
		_fail("INVENTORY_UI_DIAG: adventure map scene missing")
		get_tree().quit(exit_code)
		return
	var map_scene := scene.instantiate() as AdventureMapScene
	var diagnostic_session := AdventureSessionService.new()
	diagnostic_session.save_store = AdventureSaveStore.new("hex_diagnostic_inventory_ui")
	diagnostic_session.start_new_demo(20260921)
	map_scene.session = diagnostic_session
	add_child(map_scene)
	await get_tree().process_frame
	if map_scene.run_state == null or map_scene.run_state.party.is_empty():
		_fail("INVENTORY_UI_DIAG: adventure party missing")
		get_tree().quit(exit_code)
		return
	var hero := map_scene.run_state.party[0]
	map_scene._show_inventory(hero.adventure_character_id)
	await get_tree().process_frame
	if not map_scene.modal_layer.visible:
		_fail("INVENTORY_UI_DIAG: inventory modal did not open")
	if map_scene.modal_title.text.find("装备与背包") < 0:
		_fail("INVENTORY_UI_DIAG: inventory modal title missing")
	if map_scene.modal_body.find_child("SharedBagScroll", true, false) == null or map_scene.modal_body.find_child("WornEquipmentScroll", true, false) == null:
		_fail("INVENTORY_UI_DIAG: inventory modal content incomplete")
	var detail_button := _find_button(map_scene.modal_body, "详情")
	if detail_button == null:
		_fail("INVENTORY_UI_DIAG: equipment detail button missing")
	else:
		detail_button.pressed.emit()
		await get_tree().process_frame
		if map_scene.modal_title.text != hero.weapon_equipment.item_name \
				or not _labels_contain(map_scene.modal_body, "基础伤害"):
			_fail("INVENTORY_UI_DIAG: equipment detail view omitted combat fields")
	await _test_warrior_reserve_inventory_ui(map_scene)
	if not map_scene._camp_activity_description("brew").contains("共享背包"):
		_fail("INVENTORY_UI_DIAG: camp activity description is incomplete")
	await _test_repeatable_infusion_ui(map_scene)
	if map_scene.enemy_health_spin_box == null:
		_fail("INVENTORY_UI_DIAG: enemy health test control missing")
	elif int(map_scene.enemy_health_spin_box.value) != map_scene.run_state.enemy_health_percent \
			or int(map_scene.enemy_health_spin_box.min_value) != 1 \
			or int(map_scene.enemy_health_spin_box.max_value) != 1000:
		_fail("INVENTORY_UI_DIAG: enemy health test control is out of sync")
	print("INVENTORY_UI_DIAG: completed")
	map_scene.free()
	diagnostic_session.save_store.delete_save()
	diagnostic_session.free()
	get_tree().quit(exit_code)


func _test_repeatable_infusion_ui(map_scene: AdventureMapScene) -> void:
	var shelter: AdventureRoomState
	for room in map_scene.run_state.floor_state.rooms:
		if room != null and room.room_type == AdventureEnums.RoomType.SHELTER:
			shelter = room
			break
	var druid: CharacterState
	var first_target: CharacterState
	var second_target: CharacterState
	for hero in map_scene.run_state.party:
		if hero == null or hero.character_data == null:
			continue
		if hero.character_data.character_class == CardEnums.CardClass.DRUID:
			druid = hero
		elif first_target == null:
			first_target = hero
		else:
			second_target = hero
	if shelter == null or druid == null or first_target == null or second_target == null:
		_fail("INVENTORY_UI_DIAG: infusion UI setup is incomplete")
		return
	map_scene.run_state.floor_state.current_room_id = shelter.room_id
	map_scene.run_state.camp_points = 10
	var first_stack := first_target.deck[0]
	var second_stack := second_target.deck[0]
	map_scene._show_infusion_cards()
	await get_tree().process_frame
	if not map_scene.modal_layer.visible or _find_button(map_scene.modal_body, first_stack.card_data.card_name) == null:
		_fail("INVENTORY_UI_DIAG: first infusion chooser did not expose a valid card")
	map_scene._apply_infusion(
		druid.adventure_character_id,
		first_target.adventure_character_id,
		first_stack.stack_id,
		BattleSurfaceState.Element.FIRE
	)
	await get_tree().process_frame
	map_scene._show_infusion_cards()
	await get_tree().process_frame
	if not map_scene.modal_layer.visible or _find_button(map_scene.modal_body, second_stack.card_data.card_name) == null:
		_fail("INVENTORY_UI_DIAG: infusion chooser became unusable after a successful infusion")
	map_scene._hide_modal()


func _test_warrior_reserve_inventory_ui(map_scene: AdventureMapScene) -> void:
	var warrior: CharacterState
	var ranger: CharacterState
	for party_hero in map_scene.run_state.party:
		if party_hero == null or party_hero.character_data == null:
			continue
		match party_hero.character_data.character_class:
			CardEnums.CardClass.WARRIOR:
				warrior = party_hero
			CardEnums.CardClass.RANGER:
				ranger = party_hero
	if warrior == null or ranger == null:
		_fail("INVENTORY_UI_DIAG: warrior/ranger inventory fixtures are missing")
		return

	var warrior_weapon := load("res://resources/items/heavy_greatsword.tres") as EquipmentData
	var ranger_weapon := load("res://resources/items/training_bow.tres") as EquipmentData
	if warrior_weapon == null or ranger_weapon == null:
		_fail("INVENTORY_UI_DIAG: reserve-slot weapon fixtures are missing")
		return
	_add_inventory_fixture(warrior, warrior_weapon, "inventory_ui_warrior_weapon")
	map_scene._show_inventory(warrior.adventure_character_id)
	await get_tree().process_frame
	var warrior_row := _find_item_row(map_scene.modal_body, warrior_weapon.item_name)
	if not _labels_contain(map_scene.modal_body, "备战武器"):
		_fail("INVENTORY_UI_DIAG: warrior reserve weapon row missing")
	if warrior_row == null \
			or _find_button_exact(warrior_row, "装备为当前") == null \
			or _find_button_exact(warrior_row, "装备为备战") == null:
		_fail("INVENTORY_UI_DIAG: warrior backpack weapon does not expose both equip destinations")

	_add_inventory_fixture(ranger, ranger_weapon, "inventory_ui_ranger_weapon")
	map_scene._show_inventory(ranger.adventure_character_id)
	await get_tree().process_frame
	var ranger_row := _find_item_row(map_scene.modal_body, ranger_weapon.item_name)
	if _labels_contain(map_scene.modal_body, "备战武器"):
		_fail("INVENTORY_UI_DIAG: non-warrior can see reserve weapon row")
	if ranger_row == null or _find_button_exact(ranger_row, "装备") == null:
		_fail("INVENTORY_UI_DIAG: non-warrior lost the single equip command")
	elif _find_button_exact(ranger_row, "装备为当前") != null \
			or _find_button_exact(ranger_row, "装备为备战") != null:
		_fail("INVENTORY_UI_DIAG: non-warrior can access reserve weapon commands")


func _add_inventory_fixture(hero: CharacterState, equipment: EquipmentData, stack_id: String) -> void:
	var stack := InventoryStack.new()
	stack.item_data = equipment
	stack.count = 1
	stack.stack_id = stack_id
	hero.inventory.append(stack)


func _fail(message: String) -> void:
	exit_code = 1
	push_error(message)
	print("ERROR: " + message)


func _find_button(root: Node, fragment: String) -> Button:
	if root is Button and (root.text.contains(fragment) or root.accessibility_name.contains(fragment)):
		return root as Button
	for child in root.get_children():
		var result := _find_button(child, fragment)
		if result != null:
			return result
	return null


func _find_button_exact(root: Node, button_text: String) -> Button:
	if root is Button and (root as Button).text == button_text:
		return root as Button
	for child in root.get_children():
		var result := _find_button_exact(child, button_text)
		if result != null:
			return result
	return null


func _find_item_row(root: Node, item_name: String) -> Control:
	if root is Label and (root as Label).text.contains(item_name):
		return root.get_parent() as Control
	for child in root.get_children():
		var result := _find_item_row(child, item_name)
		if result != null:
			return result
	return null


func _labels_contain(root: Node, fragment: String) -> bool:
	if root is Label and (root as Label).text.contains(fragment):
		return true
	for child in root.get_children():
		if _labels_contain(child, fragment):
			return true
	return false
