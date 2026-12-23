extends Control
class_name BattleHudRoot

signal layout_changed(safe_rect: Rect2)
signal deployment_unit_selected(unit: BattleUnitState)
signal start_battle_pressed

const COMPACT_WIDTH := 1400.0
const WIDE_BOTTOM_MAX_WIDTH := 1560.0
const MAP_HORIZONTAL_INSET := 24.0
const MAP_VERTICAL_SHIFT_RATIO := 0.42

var battle_scene: BattleScene
var controller: BattleController
var _compact_mode := false
var _equipment_column_count := 2
var _equipment_actions: Array[Dictionary] = []
var _equipment_action_unit: BattleUnitState
var _message_serial := 0
var _card_hover_serial := 0

@onready var turn_order_bar: Control = %TurnOrderBar
@onready var deployment_panel: Control = %DeploymentPanel
@onready var detail_panel: BattleDetailPanel = %BattleDetailPanel
@onready var bottom_hud: Control = %BattleBottomHud
@onready var menu_button: Button = %MenuButton
@onready var equipment_region: Control = bottom_hud.get_node("%EquipmentRegion")
@onready var deploy_list: VBoxContainer = %DeployList
@onready var start_battle_button: Button = %StartBattleButton
@onready var equipment_popup: PopupPanel = %EquipmentActionsPopup
@onready var battle_message_panel: PanelContainer = %BattleMessagePanel
@onready var battle_message_label: Label = %BattleMessageLabel


func _ready() -> void:
	theme = BattleTheme.create()
	FolioTrim.frame(deployment_panel as PanelContainer)
	FolioTrim.emphasize(start_battle_button)
	menu_button.add_theme_font_override("font", MenuTheme.titles())
	menu_button.add_theme_color_override("font_color", MenuTheme.ACCENT)
	menu_button.add_theme_font_size_override("font_size", 18)
	menu_button.custom_minimum_size = Vector2(64, 64)
	menu_button.text = "战斗\n菜单"
	battle_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	battle_message_label.max_lines_visible = 3
	battle_message_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_apply_responsive_layout)
	start_battle_button.pressed.connect(func() -> void: start_battle_pressed.emit())
	call_deferred("_apply_responsive_layout")


func bind_battle(scene: BattleScene, battle_controller: BattleController) -> void:
	battle_scene = scene
	controller = battle_controller
	if not deployment_unit_selected.is_connected(scene._select_deploy_unit):
		deployment_unit_selected.connect(scene._select_deploy_unit)
	if not start_battle_pressed.is_connected(scene._on_start_pressed):
		start_battle_pressed.connect(scene._on_start_pressed)
	if not menu_button.pressed.is_connected(scene._open_battle_menu):
		menu_button.pressed.connect(scene._open_battle_menu)
	_connect_bottom_hud(scene)
	bottom_hud.movement_card.inspect_requested.connect(inspect_movement)
	bottom_hud.movement_card.preview_requested.connect(_preview_movement)
	bottom_hud.movement_card.preview_ended.connect(func() -> void: detail_panel.call("request_clear_preview"))
	_connect_turn_order()
	if not equipment_popup.is_connected("action_selected", _on_equipment_action_selected):
		equipment_popup.connect("action_selected", _on_equipment_action_selected)
	if not equipment_popup.is_connected("detail_selected", _on_equipment_detail_selected):
		equipment_popup.connect("detail_selected", _on_equipment_detail_selected)
	if not detail_panel.is_connected("lock_changed", _on_detail_lock_changed):
		detail_panel.connect("lock_changed", _on_detail_lock_changed)
	refresh_view()


func refresh_view() -> void:
	if not is_node_ready():
		return
	_refresh_deployment()
	_refresh_turn_order()
	_refresh_bottom_hud()
	_apply_responsive_layout()


func is_compact_mode() -> bool:
	return _compact_mode


func get_equipment_column_count() -> int:
	return _equipment_column_count


func focus_menu_button() -> void:
	menu_button.grab_focus()


func append_log_message(message: String) -> void:
	if message.is_empty():
		return
	_message_serial += 1
	var serial := _message_serial
	battle_message_label.text = message
	battle_message_panel.visible = true
	await get_tree().create_timer(3.0).timeout
	if is_inside_tree() and serial == _message_serial:
		battle_message_panel.visible = false


func get_battle_safe_rect() -> Rect2:
	if not is_node_ready():
		return Rect2(Vector2.ZERO, size)
	var left := MAP_HORIZONTAL_INSET
	var right := size.x - MAP_HORIZONTAL_INSET
	if deployment_panel.visible:
		left = maxf(left,deployment_panel.position.x + deployment_panel.size.x + 12.0)
	# 临时悬停面板不改变战场坐标，避免拿起手牌的瞬间目标跟着镜头移动。
	if detail_panel.visible and detail_panel.is_locked():
		right = minf(right,detail_panel.position.x - 12.0)
	return Rect2(Vector2(left,88),Vector2(maxf(1,right - left),maxf(1,bottom_hud.position.y - 96)))


func clear_detail_inspection() -> void:
	_card_hover_serial += 1
	equipment_popup.call("close")
	detail_panel.call("dismiss")
	_apply_responsive_layout()


func preview_unit(unit: BattleUnitState, lock: bool = false) -> void:
	if not lock and detail_panel.call("protects_card_reading"):
		return
	detail_panel.call("preview_unit", unit)
	if lock:
		detail_panel.call("lock_current")
	_apply_responsive_layout()


func preview_object(object_state: BattleObjectState, lock: bool = false) -> void:
	if not lock and detail_panel.call("protects_card_reading"):
		return
	detail_panel.call("preview_object", object_state)
	if lock:
		detail_panel.call("lock_current")
	_apply_responsive_layout()


func clear_detail_preview() -> void:
	if detail_panel.call("protects_card_reading"):
		return
	detail_panel.call("clear_preview")
	_apply_responsive_layout()


func _refresh_deployment() -> void:
	_clear_children(deploy_list)
	if controller == null:
		deployment_panel.visible = false
		return
	deployment_panel.visible = controller.phase == BattleController.Phase.DEPLOYMENT
	if not deployment_panel.visible:
		return
	var selected_unit: BattleUnitState = null
	if battle_scene != null:
		selected_unit = battle_scene.selected_deploy_unit
	for unit in controller.player_units:
		var button := Button.new()
		button.custom_minimum_size = Vector2(0.0, 34.0)
		button.icon = BattleTheme.portrait_crop(UnitPortraitToken.portrait_for(unit))
		button.expand_icon = true
		button.add_theme_constant_override("icon_max_width", 26)
		button.add_theme_font_size_override("font_size", 14)
		button.text = "%s  %s" % ["✓" if unit.is_deployed else "◇", unit.get_display_name()]
		button.clip_text = true
		button.tooltip_text = "%s  %s" % [unit.get_display_name(), "已部署" if unit.is_deployed else "待部署"]
		button.disabled = controller.is_resolving_actions()
		button.toggle_mode = true
		button.button_pressed = unit == selected_unit
		button.pressed.connect(func() -> void: deployment_unit_selected.emit(unit))
		deploy_list.add_child(button)
	start_battle_button.disabled = controller.is_resolving_actions() or not controller.can_start_battle()


func _refresh_turn_order() -> void:
	if controller == null:
		turn_order_bar.call("bind_round", [], -1, 0)
		return
	turn_order_bar.call("set_compact", _compact_mode)
	if controller.phase == BattleController.Phase.DEPLOYMENT:
		turn_order_bar.call("bind_deployment", controller.player_units)
	else:
		turn_order_bar.call("bind_round", controller.turn_order, controller.current_turn_index, controller.battle_round)


func _refresh_bottom_hud() -> void:
	if controller == null:
		bottom_hud.call("bind_unit", null, null, false)
		bottom_hud.call("bind_hand", [], [], false)
		return
	var display_unit := _get_display_unit()
	var interactive := controller.phase == BattleController.Phase.BATTLE \
		and controller.turn_flow_state == BattleController.TurnFlowState.ACTIVE \
		and display_unit != null \
		and display_unit == controller.current_unit \
		and display_unit.faction == BattleUnitState.Faction.PLAYER \
		and not controller.is_resolving_actions()
	bottom_hud.call("bind_unit", display_unit, controller, interactive)
	refresh_movement_action()
	detail_panel.call("refresh_movement_inspection", display_unit, controller)
	_refresh_equipment_actions(display_unit)
	var cards: Array[CardData] = []
	var costs: Array[int] = []
	if controller.phase == BattleController.Phase.BATTLE and display_unit != null and display_unit.faction == BattleUnitState.Faction.PLAYER:
		cards = display_unit.hand
		for card in cards:
			costs.append(controller.get_card_ap_cost(display_unit, card, {
				"controller": controller,
				"user": display_unit,
				"card": card,
			}))
	bottom_hud.call("bind_hand", cards, costs, interactive, battle_scene.pending_card if battle_scene != null else null)
	detail_panel.call("refresh_hand_inspection", display_unit, cards, _card_context)


func refresh_movement_action() -> void:
	if not is_node_ready(): return
	var unit := _get_display_unit()
	var interactive := controller != null and unit != null and unit == controller.current_unit \
		and unit.faction == BattleUnitState.Faction.PLAYER and controller.phase == BattleController.Phase.BATTLE \
		and controller.turn_flow_state == BattleController.TurnFlowState.ACTIVE and not controller.is_resolving_actions()
	bottom_hud.bind_dash(unit, controller, interactive)
	bottom_hud.movement_card.bind_action(unit,controller,interactive,
		battle_scene != null and battle_scene.input_mode == BattleScene.InputMode.MOVE)


func _get_display_unit() -> BattleUnitState:
	if controller == null:
		return null
	if controller.phase == BattleController.Phase.BATTLE and controller.current_unit != null:
		return controller.current_unit
	if battle_scene != null and battle_scene.selected_deploy_unit != null:
		return battle_scene.selected_deploy_unit
	if not controller.player_units.is_empty():
		return controller.player_units[0]
	return null


func _connect_bottom_hud(scene: BattleScene) -> void:
	var bindings := {
		"move_pressed": Callable(scene, "_on_move_pressed"),
		"dash_pressed": Callable(scene, "_on_dash_pressed"),
		"end_turn_pressed": Callable(scene, "_on_end_turn_pressed"),
		"deck_pressed": Callable(scene, "_on_deck_pressed"),
		"discard_pressed": Callable(scene, "_on_discard_pressed"),
		"curse_pressed": Callable(scene, "_show_curse_popup"),
		"enchant_pressed": Callable(scene, "_on_enchant_pressed"),
		"mana_pressed": Callable(scene, "_on_mana_pressed"),
	}
	for signal_name in bindings:
		var callable: Callable = bindings[signal_name]
		if not bottom_hud.is_connected(signal_name, callable):
			bottom_hud.connect(signal_name, callable)
	if not bottom_hud.is_connected("card_inspected", inspect_card):
		bottom_hud.connect("card_inspected", inspect_card)
	if not bottom_hud.is_connected("card_pressed", _on_card_pressed):
		bottom_hud.connect("card_pressed", _on_card_pressed)
	if not bottom_hud.is_connected("card_hovered", _on_card_hovered):
		bottom_hud.connect("card_hovered", _on_card_hovered)
	if not bottom_hud.is_connected("card_unhovered", _on_card_unhovered):
		bottom_hud.connect("card_unhovered", _on_card_unhovered)
	if not bottom_hud.is_connected("equipment_pressed", _on_equipment_pressed):
		bottom_hud.connect("equipment_pressed", _on_equipment_pressed)
	if not bottom_hud.is_connected("class_action_pressed", _on_class_action_pressed):
		bottom_hud.connect("class_action_pressed", _on_class_action_pressed)


func _connect_turn_order() -> void:
	if not turn_order_bar.is_connected("unit_hovered", _on_unit_hovered):
		turn_order_bar.connect("unit_hovered", _on_unit_hovered)
	if not turn_order_bar.is_connected("unit_unhovered", _on_unit_unhovered):
		turn_order_bar.connect("unit_unhovered", _on_unit_unhovered)
	if not turn_order_bar.is_connected("unit_pressed", _on_unit_pressed):
		turn_order_bar.connect("unit_pressed", _on_unit_pressed)


func _on_card_hovered(card: CardData) -> void:
	_card_hover_serial += 1
	var serial := _card_hover_serial
	await get_tree().create_timer(0.15).timeout
	if not is_inside_tree() or serial != _card_hover_serial:
		return
	var unit := _get_display_unit()
	if unit != null and unit.hand.has(card):
		var context := _card_context(card)
		bottom_hud.class_seal.preview(card, context)
		detail_panel.call("preview_card", card, context)
		_apply_responsive_layout()


func _on_card_unhovered(_card: CardData) -> void:
	bottom_hud.class_seal.preview(null)
	_card_hover_serial += 1
	detail_panel.call("request_clear_preview")


func _preview_movement() -> void:
	_card_hover_serial += 1
	if detail_panel.call("protects_card_reading"):
		return
	detail_panel.call("preview_movement", _get_display_unit(), controller)
	_apply_responsive_layout()

func inspect_movement() -> void:
	_card_hover_serial += 1
	# Explicit inspection replaces a prior pinned card just like inspect_card.
	detail_panel.call("dismiss")
	detail_panel.call("preview_movement", _get_display_unit(), controller)
	detail_panel.call("lock_current")
	_apply_responsive_layout()


func inspect_card(card: CardData) -> void:
	if card == null:
		return
	_card_hover_serial += 1
	detail_panel.call("inspect_card", card, _card_context(card))
	_apply_responsive_layout()


func dismiss_detail() -> bool:
	_card_hover_serial += 1
	if not detail_panel.visible:
		return false
	detail_panel.call("dismiss")
	return true


func _card_context(card: CardData) -> Dictionary:
	var unit := _get_display_unit()
	var context := {"user": unit, "controller": controller, "card": card, "hand_inspection": true}
	if unit != null and controller != null:
		context["effective_ap_cost"] = controller.get_card_ap_cost(unit, card, context)
		var playable := controller.can_play_card_with_mode(unit, card, CardEnums.CardPlayMode.NORMAL) \
			or controller.can_play_card_with_mode(unit, card, CardEnums.CardPlayMode.COMBO)
		context["playable"] = playable
		if not playable:
			context["unavailable_reason"] = "定身期间无法使用此牌" if card.is_movement_blocked_for(unit) else "当前条件不满足，无法打出"
	return context


func _on_card_pressed(card: CardData) -> void:
	inspect_card(card)
	if battle_scene != null:
		battle_scene._select_card(card)


func _on_unit_hovered(unit: BattleUnitState) -> void:
	preview_unit(unit)


func _on_unit_unhovered(_unit: BattleUnitState) -> void:
	clear_detail_preview()


func _on_unit_pressed(unit: BattleUnitState) -> void:
	equipment_popup.call("close")
	detail_panel.call("preview_unit", unit)
	detail_panel.call("lock_current")


func _refresh_equipment_actions(unit: BattleUnitState) -> void:
	if unit != _equipment_action_unit:
		equipment_popup.call("close")
	_equipment_action_unit = unit
	_equipment_actions.clear()
	if unit == null:
		bottom_hud.call("set_equipment_actions", 0)
		return
	var phase_name := "deployment" if controller.phase == BattleController.Phase.DEPLOYMENT else "battle"
	_equipment_actions = unit.get_equipment_actions({"controller": controller, "unit": unit, "phase": phase_name})
	if not _equipment_actions.is_empty() and _equipment_actions[0].has("destination"):
		# 同一武器有多个落点时只显示一个入口，点开后由棋盘选格。
		var representative := _equipment_actions[0]
		for candidate in _equipment_actions:
			if candidate.enabled:
				representative = candidate
				break
		_equipment_actions.assign([representative.merged({"label":str(representative.label).split(" · ")[0]}, true)])
	if _equipment_actions.size() == 1:
		var action := _equipment_actions[0]
		var effect := action.get("effect") as EquipmentEffect
		var action_id := str(action.get("action_id", "default"))
		bottom_hud.call(
			"set_equipment_actions",
			1,
			str(action.get("label", "装备动作")),
			controller.can_activate_equipment_action(unit, effect, action_id)
		)
	else:
		bottom_hud.call("set_equipment_actions", _equipment_actions.size())


func _on_equipment_pressed() -> void:
	if _equipment_action_unit == null:
		return
	if _equipment_action_unit.get_character_class() == CardEnums.CardClass.WARRIOR:
		if bool(equipment_popup.call("is_open")):
			equipment_popup.call("close")
			return
		equipment_popup.call(
			"set_actions",
			_equipment_action_unit,
			_equipment_actions,
			_can_activate_equipment_action,
			_compact_mode,
			true
		)
		equipment_popup.call("open_above", equipment_region)
		return
	if _equipment_actions.size() == 1:
		var action := _equipment_actions[0]
		_on_equipment_action_selected(
			_equipment_action_unit,
			action.get("effect") as EquipmentEffect,
			str(action.get("action_id", "default"))
		)
		return
	if _equipment_actions.size() > 1:
		if bool(equipment_popup.call("is_open")):
			equipment_popup.call("close")
			return
		equipment_popup.call("set_actions", _equipment_action_unit, _equipment_actions, _can_activate_equipment_action, _compact_mode)
		equipment_popup.call("open_above", equipment_region)
		return
	var equipment := _get_primary_equipment(_equipment_action_unit)
	if equipment != null:
		detail_panel.call("preview_equipment", equipment, _equipment_action_unit)
		detail_panel.call("lock_current")


func _can_activate_equipment_action(unit: BattleUnitState, effect: EquipmentEffect, action_id: String) -> bool:
	return controller != null and controller.can_activate_equipment_action(unit, effect, action_id)


func _on_equipment_action_selected(unit: BattleUnitState, effect: EquipmentEffect, action_id: String) -> void:
	equipment_popup.call("close")
	if battle_scene != null:
		battle_scene._on_equipment_action_pressed(unit, effect, action_id)


func _on_equipment_detail_selected(equipment: EquipmentData, unit: BattleUnitState) -> void:
	if equipment == null:
		return
	detail_panel.call("preview_equipment", equipment, unit)
	detail_panel.call("lock_current")


func _on_class_action_pressed(action_id: StringName, unit: BattleUnitState) -> void:
	if battle_scene == null:
		return
	if str(action_id).begins_with("consumable_"):
		battle_scene._on_consumable_pressed(unit, int(str(action_id).trim_prefix("consumable_")))
		return
	match action_id:
		&"endless_hunt":
			if not battle_scene._actions_locked() and RangerTalentRules.hunt(controller, unit):
				battle_scene._clear_input()
				battle_scene._refresh()
		&"druid_transform":
			battle_scene._on_druid_prepare_transform_pressed(unit)
		&"druid_untransform":
			battle_scene._on_druid_prepare_untransform_pressed(unit)


func _on_detail_lock_changed(_locked: bool) -> void:
	equipment_popup.call("close")
	layout_changed.emit(get_battle_safe_rect())


func _get_primary_equipment(unit: BattleUnitState) -> EquipmentData:
	if unit.character_state != null:
		return unit.character_state.weapon_equipment
	if unit.enemy_state != null:
		return unit.enemy_state.get_active_weapon()
	return null


func _apply_responsive_layout() -> void:
	if not is_node_ready() or size.x <= 0.0 or size.y <= 0.0:
		return
	_compact_mode = size.x < COMPACT_WIDTH
	_equipment_column_count = 1 if _compact_mode else 2
	turn_order_bar.call("set_compact", _compact_mode)
	bottom_hud.call("set_compact", _compact_mode)

	var bottom_height := bottom_hud.custom_minimum_size.y
	var bottom_width := minf(WIDE_BOTTOM_MAX_WIDTH, size.x - 32.0)
	%BottomSurface.offset_top = -bottom_height
	bottom_hud.position = Vector2((size.x - bottom_width) * 0.5, size.y - bottom_height)
	bottom_hud.size = Vector2(bottom_width, bottom_height)

	menu_button.position = Vector2(14.0, 14.0)
	menu_button.size = Vector2(64.0, 64.0)
	deployment_panel.position = Vector2(14.0, 86.0)
	deployment_panel.size = Vector2(196.0 if not _compact_mode else 176.0, minf(226.0, bottom_hud.position.y - 102.0))

	var turn_width := minf(590.0, maxf(300.0, size.x * 0.42))
	turn_order_bar.position = Vector2((size.x - turn_width) * 0.5, 12.0)
	turn_order_bar.size = Vector2(turn_width, 68.0)

	# Leave the bottom row of tactical cells and cost contours unobstructed.
	var message_x := turn_order_bar.position.x + turn_order_bar.size.x + 14
	var message_width := minf(520, size.x - message_x - 14)
	battle_message_panel.position = Vector2(message_x, 14)
	battle_message_panel.size = Vector2(message_width, 64)

	var detail_width := BattleTheme.DETAIL_WIDTH
	detail_panel.size = Vector2(detail_width, minf(680.0, floorf(bottom_hud.position.y - 108.0)))
	detail_panel.position = Vector2(size.x - detail_width - 16.0, 96.0)
	detail_panel.z_index = 30

	layout_changed.emit(get_battle_safe_rect())


func _clear_children(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()
