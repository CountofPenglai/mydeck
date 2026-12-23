extends Node

# Drive the normal battle HUD with real, independent card instances. The party and
# actions are from the sample encounter; only the crowded review states are staged.
const SIZES := [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1080)]
const DRUID_HAND := [&"druid_009", &"druid_016", &"druid_017", &"druid_013", &"druid_008", &"druid_019", &"druid_012"]
const RANGER_HAND := [&"ranger_007", &"ranger_015", &"ranger_024", &"ranger_018", &"ranger_014", &"ranger_003"]
const WARRIOR_HAND := [&"warrior_006", &"warrior_004", &"warrior_009", &"warrior_010"]
var failures := PackedStringArray()


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		print("BATTLE_HUD_VISUAL_CHECK: SKIP screenshots require a graphics renderer")
		get_tree().quit()
		return
	var viewport := SubViewport.new()
	viewport.size = SIZES[0]
	viewport.gui_embed_subwindows = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.size_2d_override_stretch = true
	add_child(viewport)
	var battle := (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate() as BattleScene
	viewport.add_child(battle)
	await _settle()
	var controller := battle.controller
	var positions := [Vector2i(2, 3), Vector2i(1, 6), Vector2i(3, 8)]
	for index in range(controller.player_units.size()):
		var unit := controller.player_units[index]
		if not controller.deploy_player_unit_at_cell(unit, positions[index]):
			for cell in controller.map_data.get_all_cells():
				if controller.deploy_player_unit_at_cell(unit, cell):
					break
		_prepare_character(unit, controller)
	controller.phase = BattleController.Phase.BATTLE
	controller.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	controller.battle_round = 1
	controller._rebuild_turn_order()
	controller._lock_all_enemy_intents()
	battle.battle_hud_root.battle_message_panel.hide()
	for target: Vector2i in SIZES:
		viewport.size = target
		# Match the project's 1280x720 canvas_items / expand scaling at each physical size.
		var scale_factor := minf(target.x / 1280.0, target.y / 720.0)
		viewport.size_2d_override = Vector2i((Vector2(target) / scale_factor).round())
		for unit in controller.player_units:
			controller.current_unit = unit
			controller.current_turn_index = controller.turn_order.find(unit)
			battle._refresh()
			var bottom := battle.battle_hud_root.bottom_hud as BattleBottomHud
			var scroll := bottom.get_node("%HandFrame") as ScrollContainer
			scroll.scroll_horizontal = 0
			await _settle()
			var name_hint := "druid" if unit.is_druid() else ("ranger" if unit.is_ranger() else "warrior")
			_check_state(bottom, unit, target)
			await _capture(viewport, target, name_hint)
			if unit.is_ranger() and target == SIZES[0]:
				var full_health := unit.get_current_health()
				var full_ap := unit.current_ap
				unit.set_current_health(maxi(1, full_health / 3))
				unit.current_ap = 2
				battle._refresh()
				await _settle()
				if bottom.health_bar.value != unit.get_current_health() or bottom.ap_orb_layer.get_child(2).get_meta("ap_state") != "empty":
					failures.append("wounded ranger health or spent AP mismatches the model")
				await _capture(viewport, target, "ranger-wounded")
				unit.set_current_health(full_health)
				unit.current_ap = full_ap
				battle._refresh()
				# Twelve now overlap without scrolling. Force overflow and verify the last physical slot.
				for i in 8:
					unit.hand.append(CardRegistry.get_card(RANGER_HAND[i % RANGER_HAND.size()]))
				battle._refresh()
				await _settle()
				var fixed := bottom.movement_card.get_global_rect()
				scroll.scroll_horizontal = int(scroll.get_h_scroll_bar().max_value)
				await _settle()
				var last := bottom.hand_list.get_child(-1) as Control
				if scroll.scroll_horizontal == 0 or bottom.movement_card.get_global_rect() != fixed or not scroll.get_global_rect().encloses(last.get_global_rect()):
					failures.append("last card unreachable or movement card shifted")
				await _capture(viewport, target, "ranger-last-card")
	viewport.queue_free()
	await _settle()
	for failure in failures:
		push_error("BATTLE_HUD_VISUAL_CHECK: " + failure)
	print("BATTLE_HUD_VISUAL_CHECK: ", "PASS" if failures.is_empty() else "FAIL")
	get_tree().quit(0 if failures.is_empty() else 1)


func _prepare_character(unit: BattleUnitState, controller: BattleController) -> void:
	var context := {"controller": controller, "unit": unit}
	unit.current_ap = unit.get_max_ap(controller.config)
	unit.hand.clear()
	if unit.is_druid() or unit.is_ranger():
		unit.character_state.consumable_slots[0] = AdventurePotionService.find_recipe(&"stone")
	var cards := WARRIOR_HAND
	var count := 7
	if unit.is_druid():
		cards = DRUID_HAND
		unit.add_card_to_mana_zone(CardRegistry.get_card(&"druid_021"), context)
		unit.gain_mana(3, context)
		unit.add_status(DruidCanopyShelterStatus.new())
	elif unit.is_ranger():
		cards = RANGER_HAND
		count = 12
		for element in BattleSurfaceState.BASE_ELEMENTS:
			unit.ranger_state.add_element(element)
		unit.ranger_state.combo_points = 3
		unit.add_card_to_enchant_zone(CardRegistry.get_card(&"ranger_004"), context)
		unit.add_card_to_enchant_zone(CardRegistry.get_card(&"ranger_011"), context)
		var curse := CurseInstance.new()
		curse.definition = preload("res://resources/curses/unrest.tres")
		curse.transform_to_report()
		unit.add_curse_to_zone(curse, context)
		unit.gain_curse_wave(2, context)
		unit.add_status(NextMoveApDiscountStatus.new())
	else:
		unit.character_state.weapon_equipment = preload("res://resources/items/mountain_cleaver.tres")
		unit.character_state.reserve_weapon_equipment = preload("res://resources/items/iron_rock_pair.tres")
	for i in range(count):
		unit.hand.append(CardRegistry.get_card(cards[i % cards.size()]))
	unit.gain_armor(3, context)


func _check_state(bottom: BattleBottomHud, unit: BattleUnitState, target: Vector2i) -> void:
	var dossier := bottom.get_node("%Dossier") as Control
	var actions := bottom.resource_action_list
	if bottom.bound_unit != unit or bottom.hand_list.get_child_count() != unit.hand.size():
		failures.append("HUD shows the wrong unit or hand at %s" % target)
	for item in [bottom.attributes_label, bottom.character_resource_label, actions]:
		if not dossier.get_global_rect().encloses(item.get_global_rect()):
			failures.append("character information exceeds dossier at %s" % target)
	for item in actions.get_children():
		if not dossier.get_global_rect().encloses(item.get_global_rect()):
			failures.append("class action exceeds dossier at %s" % target)
	if unit.is_druid() and actions.get_child_count() < 2:
		failures.append("missing potion or transformation button")
	if unit.is_ranger() and (actions.get_child_count() == 0 or not bottom.enchant_label.text.contains("+1") or not bottom.curse_label.text.contains("不休") or not bottom.status_label.text.contains("+1")):
		failures.append("missing ranger field or class action")


func _capture(viewport: SubViewport, dimensions: Vector2i, state: String) -> void:
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	var path := DiagnosticArtifacts.path("screenshots/folio-detail/%s-%dx%d.png" % [state, dimensions.x, dimensions.y])
	if image == null or image.get_size() != dimensions or image.save_png(path) != OK:
		failures.append("could not save " + path)


func _settle() -> void:
	for i in range(5):
		await get_tree().process_frame
