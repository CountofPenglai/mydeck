extends Node
const TARGET_SIZES := [Vector2i(1280,720),Vector2i(1600,900),Vector2i(1920,1080),Vector2i(2560,1080)]
var _exit_code := 0
func _ready() -> void:
	for target in TARGET_SIZES: await _check_size(target)
	if _exit_code == 0: print("BATTLE_HUD_LAYOUT_CHECK: PASS")
	get_tree().quit(_exit_code)
func _check_size(target: Vector2i) -> void:
	var viewport := SubViewport.new()
	viewport.size = target
	viewport.gui_embed_subwindows = true
	add_child(viewport)
	var battle := (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate() as BattleScene
	viewport.add_child(battle)
	await _settle()
	var hud := battle.get_node("%BattleHudRoot") as BattleHudRoot
	var bottom := hud.get_node("%BattleBottomHud") as BattleBottomHud
	var strip := bottom.get_node("%DeploymentStrip") as HBoxContainer
	_expect(strip.visible and strip.get_child_count() == battle.controller.player_units.size(), "formation lacks party choices")
	_expect(hud.start_battle_button.is_visible_in_tree() and hud.start_battle_button.disabled, "formation allows incomplete party")
	_expect(not bottom.movement_card.is_visible_in_tree() and not bottom.end_turn_button.is_visible_in_tree(), "battle commands active in deployment")
	var first := strip.get_child(0) as Button
	first.pressed.emit()
	_expect(battle.selected_deploy_unit == first.get_meta("unit"), "formation selects wrong hero")
	_expect(strip.get_global_rect().encloses(first.get_global_rect()), "formation exceeds hand bounds")
	var safe_before := hud.get_battle_safe_rect()
	battle.controller.phase = BattleController.Phase.BATTLE
	battle._refresh()
	await _settle()
	_expect(safe_before == hud.get_battle_safe_rect(), "deployment must not shift the camera at battle start")
	_expect(not strip.visible and bottom.movement_card.is_visible_in_tree(), "deployment strip still visible in battle")
	_expect(hud.mouse_filter == Control.MOUSE_FILTER_IGNORE,"HUD root blocks map input")
	for legacy in ["HudMoveButton","BottomArtwork","TurnRailArtwork","DetailArtwork","CurrentUnitRing"]:
		_expect(hud.find_child(legacy,true,false) == null,"legacy decoration remains: " + legacy)
	_expect(bottom.size.y == 196 and bottom.get_global_rect().end.y <= target.y,"bottom HUD leaves supported viewport")
	var surface := hud.get_node("%BottomSurface") as Control
	_expect(surface.size.x == target.x and surface.global_position.y == bottom.global_position.y, "folio backing must span the viewport")
	var bounds := Rect2(Vector2.ZERO,target)
	var status := bottom.get_node("%StatusRow") as Control
	var hand := bottom.get_node("%HandFrame") as ScrollContainer
	var hand_row := bottom.get_node("%HandRow") as Control
	var dossier := bottom.get_node("%Dossier") as Control
	var commands := bottom.get_node("%CommandRegion") as Control
	_expect(dossier.size.x == 252 and commands.size.x == 160, "outer column widths changed")
	_expect(status.size.y == 40 and status.size.x == hand_row.size.x and status.global_position.x == hand_row.global_position.x, "strip and hand are misaligned")
	_expect(status.global_position.x == dossier.get_global_rect().end.x + 8, "missing left gutter")
	_expect(commands.global_position.x == status.get_global_rect().end.x + 8, "missing right gutter")
	_expect(status.get_child(0).name == &"EquipmentRegion" and status.get_child(1).name == &"CurseRegion" and status.get_child(2).name == &"EnchantRegion" and status.get_child(3).name == &"StatusRegion", "strip order changed")
	if target.x == 1280:
		_expect(hand_row.size.x == 820, "central column misses 720p width budget")
	_expect(not status.get_global_rect().intersects(hand.get_global_rect()),"status overlaps hand")
	var regions: Array[Control] = []
	for name in ["VitalsRegion","EquipmentRegion","EnchantRegion","CurseRegion","CharacterResourceRegion","StatusRegion","CommandRegion"]:
		var region := bottom.get_node("%" + name) as Control
		_expect(bounds.encloses(region.get_global_rect()), name + " leaves viewport")
		_expect(not region.get_global_rect().intersects(hand.get_global_rect()),name + " overlaps hand")
		for other in regions: _expect(not region.get_global_rect().intersects(other.get_global_rect()),name + " overlaps " + other.name)
		regions.append(region)
	_expect(bottom.movement_card.size == Vector2(84,112),"movement action not stable 84x112")
	_expect(not bottom.movement_card.get_global_rect().intersects(hand.get_global_rect()),"movement action overlaps hand scroll")
	_expect(bottom.get_node("%HudEndTurnButton").text == "结束回合","end turn lacks readable label")
	var map := battle.get_node("%MapView") as BattleMapView
	var covered := BattleMapView.TerrainRenderer.projected_map_bounds(battle.controller.map_data).size * map.view_zoom
	var map_space := hud.get_battle_safe_rect().size
	_expect(is_equal_approx(maxf(covered.x / map_space.x, covered.y / map_space.y), 0.95),"default battlefield must use requested 95% cover scale")
	var safe := hud.get_battle_safe_rect()
	_expect(safe.position.y >= 80 and safe.end.y <= bottom.position.y,"navigation safe rect includes persistent HUD")
	var detail := hud.get_node("%BattleDetailPanel") as BattleDetailPanel
	var unit := battle.controller.player_units[0]
	var card := load("res://resources/cards/battle_slam.tres") as CardData
	hud.inspect_card(card)
	await _settle()
	_expect(detail.position == Vector2(target.x - detail.size.x - 16,96),"detail placement incorrect")
	_expect(detail.get_global_rect().end.y + 12 <= bottom.get_global_rect().position.y,"detail overlaps HUD")
	_expect(detail.card_content.scroll.size.y >= 144,"detail rules viewport smaller than 144")
	detail.dismiss()
	await _test_warrior_equipment_summary(battle.controller,hud,bottom,target)
	for player in battle.controller.player_units:
		if player.is_druid():
			player.hand.assign([load("res://resources/cards/druid_spirit_whisper.tres") as CardData])
		battle.controller.current_unit = player
		bottom.bind_unit(player,battle.controller,true)
		await _settle()
		var region := bottom.get_node("%CharacterResourceRegion") as Control
		_expect(dossier.get_global_rect().encloses(region.get_global_rect()) and not region.get_global_rect().intersects(hand.get_global_rect()),player.get_display_name() + " resource region grows into hand")
		for label in [bottom.get_node("%CharacterResourceLabel"),bottom.get_node("%ResourceActionList")]:
			_expect(region.get_global_rect().encloses(label.get_global_rect()),"class resource/actions overflow region")
	bottom.bind_unit(unit,battle.controller,false)
	var slots := bottom.get_node("%APOrbLayer")
	_expect(slots.get_child_count() == 8,"AP display does not retain eight explicit states")
	viewport.queue_free()
	await _settle()
func _settle() -> void:
	for i in range(4): await get_tree().process_frame
func _expect(ok: bool, message: String) -> void:
	if not ok: _fail("BATTLE_HUD_LAYOUT_CHECK: " + message)
func _fail(message: String) -> void:
	push_error(message)
	_exit_code = 1

func _test_warrior_equipment_summary(
	controller: BattleController,
	hud_root: Control,
	bottom_hud: Control,
	target_size: Vector2i
) -> void:
	var warrior: BattleUnitState
	for unit in controller.player_units:
		if unit != null and unit.get_character_class() == CardEnums.CardClass.WARRIOR:
			warrior = unit
			break
	if warrior == null or warrior.character_state == null:
		_fail("BATTLE_HUD_LAYOUT_CHECK: warrior equipment fixture missing at %s" % target_size)
		return

	var active_weapon := load("res://resources/items/mountain_cleaver.tres") as EquipmentData
	var reserve_weapon := load("res://resources/items/iron_rock_pair.tres") as EquipmentData
	if active_weapon == null or reserve_weapon == null:
		_fail("BATTLE_HUD_LAYOUT_CHECK: warrior weapon resources missing at %s" % target_size)
		return
	warrior.character_state.weapon_equipment = active_weapon
	warrior.character_state.weapon_face = 0
	warrior.character_state.reserve_weapon_equipment = reserve_weapon
	warrior.character_state.reserve_weapon_face = 0
	warrior.equipment_runtime_states.clear()
	var action_context := {"controller": controller, "unit": warrior, "phase": "battle"}
	var current_actions := warrior.get_equipment_actions(action_context)

	warrior.character_state.weapon_equipment = reserve_weapon
	warrior.character_state.weapon_face = warrior.character_state.reserve_weapon_face
	warrior.equipment_runtime_states.clear()
	var reserve_actions := warrior.get_equipment_actions(action_context)
	warrior.character_state.weapon_equipment = active_weapon
	warrior.character_state.weapon_face = 0
	warrior.equipment_runtime_states.clear()
	if current_actions.is_empty() or reserve_actions.is_empty():
		_fail("BATTLE_HUD_LAYOUT_CHECK: action-isolation fixtures have no activated actions at %s" % target_size)
		return

	controller.phase = BattleController.Phase.BATTLE
	controller.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	controller.current_unit = warrior
	hud_root.call("refresh_view")
	await get_tree().process_frame
	var equipment_label := bottom_hud.get_node_or_null("%EquipmentLabel") as Label
	var expected_summary := "当前：%s\n备战：%s" % [active_weapon.item_name, reserve_weapon.item_name]
	if equipment_label == null or equipment_label.text != expected_summary:
		_fail("BATTLE_HUD_LAYOUT_CHECK: warrior current/reserve summary mismatch at %s" % target_size)
	elif equipment_label.text.split("\n").size() != 2:
		_fail("BATTLE_HUD_LAYOUT_CHECK: warrior equipment summary is not exactly two lines at %s" % target_size)
	elif equipment_label.autowrap_mode == TextServer.AUTOWRAP_OFF:
		_fail("BATTLE_HUD_LAYOUT_CHECK: warrior equipment summary cannot wrap at %s" % target_size)
	var hud_actions: Array = hud_root.get("_equipment_actions")
	if hud_actions.size() != current_actions.size():
		_fail("BATTLE_HUD_LAYOUT_CHECK: HUD equipment actions do not match the current weapon at %s" % target_size)
	elif hud_actions.size() >= current_actions.size() + reserve_actions.size():
		_fail("BATTLE_HUD_LAYOUT_CHECK: reserve weapon activated actions leaked into HUD at %s" % target_size)
	bottom_hud.get_node("%EquipmentButton").pressed.emit()
	await get_tree().process_frame
	var equipment_popup := hud_root.get_node_or_null("%EquipmentActionsPopup")
	if equipment_popup == null \
			or not bool(equipment_popup.call("is_open")) \
			or int(equipment_popup.call("get_detail_entry_count")) != 2:
		_fail("BATTLE_HUD_LAYOUT_CHECK: warrior current/reserve detail commands are missing at %s" % target_size)
	elif int(equipment_popup.call("get_action_count")) != current_actions.size():
		_fail("BATTLE_HUD_LAYOUT_CHECK: opening weapon details changed the current action list at %s" % target_size)
	equipment_popup.call("close")
