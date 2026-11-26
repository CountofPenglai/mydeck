extends Node

const STEAM := BattleSurfaceState.Element.STEAM
const FIRE := BattleSurfaceState.Element.FIRE
const WATER := BattleSurfaceState.Element.WATER

var _exit_code := 0


func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	var packed := load("res://scenes/battle_scene.tscn") as PackedScene
	if packed == null:
		_fail("RANGER_BLEND_UI: battle scene failed to load")
		_finish()
		return
	var battle_scene := packed.instantiate() as BattleScene
	add_child(battle_scene)
	await get_tree().process_frame
	await get_tree().process_frame

	var ranger := _prepare_active_ranger(battle_scene)
	if ranger != null:
		if _blend_action(battle_scene) != null:
			_fail("旧战斗调配按钮仍可见")
		var slot := AdventurePotionService.find_recipe(&"stone")
		ranger.character_state.consumable_slots[0] = slot
		battle_scene._refresh()
		await get_tree().process_frame
		var buttons := battle_scene.find_children("*", "Button", true, false)
		var seen := false
		for node in buttons:
			if (node as Button).text == slot.item_name:
				seen = true
		if not seen:
			_fail("游侠装备的药剂未出现在战斗界面")

	battle_scene.queue_free()
	await get_tree().process_frame
	_finish()


func _prepare_active_ranger(battle_scene: BattleScene) -> BattleUnitState:
	var controller := battle_scene.controller as BattleController
	var ranger := _find_ranger(controller)
	if ranger == null:
		_fail("RANGER_BLEND_UI: sample battle has no ranger")
		return null
	for unit in controller.player_units:
		unit.is_deployed = true
	ranger.is_deployed = true
	ranger.turn_serial = 1
	ranger.leave_stealth()
	ranger.ranger_state.element_inventory.clear()
	ranger.ranger_state.add_element(FIRE)
	ranger.ranger_state.add_element(WATER)
	controller.phase = BattleController.Phase.BATTLE
	controller.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	controller.current_unit = ranger
	battle_scene._refresh()
	return ranger


func _blend_action(battle_scene: BattleScene) -> Button:
	var hud_root := battle_scene.get_node_or_null("%BattleHudRoot") as Control
	var bottom_hud := hud_root.get_node_or_null("%BattleBottomHud") as Control if hud_root != null else null
	var action_list := bottom_hud.get_node_or_null("%ResourceActionList") as Container if bottom_hud != null else null
	if action_list == null:
		_fail("RANGER_BLEND_UI: bottom HUD class action list is missing")
		return null
	for child in action_list.get_children():
		if child is Button and (child as Button).text == "特调":
			return child as Button
	return null


func _find_blend_button(battle_scene: BattleScene, blend: int, slot: String) -> Button:
	var list := battle_scene.get("_ranger_blend_list") as VBoxContainer
	if list == null:
		return null
	for row in list.get_children():
		if not (row is HBoxContainer):
			continue
		var label := row.get_child(0) as Label
		if label == null or label.text != BattleSurfaceState.label(blend):
			continue
		for child in row.get_children():
			if child is Button and (child as Button).text == ("近战" if slot == "weapon" else "远程"):
				return child as Button
	return null


func _find_ranger(controller: BattleController) -> BattleUnitState:
	for unit in controller.player_units:
		if unit != null and unit.is_ranger():
			return unit
	return null


func _finish() -> void:
	if _exit_code == 0:
		print("RANGER_BLEND_UI: PASS")
	get_tree().quit(_exit_code)


func _fail(message: String) -> void:
	_exit_code = 1
	push_error(message)
	print("ERROR: " + message)
