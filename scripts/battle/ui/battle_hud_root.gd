extends Control
class_name BattleHudRoot

signal layout_changed(camera_rect: Rect2, label_rect: Rect2)
signal deployment_unit_selected(unit: BattleUnitState)
signal start_battle_pressed

const COMPACT_WIDTH := 1400.0
const WIDE_BOTTOM_MAX_WIDTH := 1560.0
const MAP_HORIZONTAL_INSET := 24.0
const MAP_VERTICAL_SHIFT_RATIO := 0.42

var battle_scene: BattleScene
var controller: BattleController
var warning_picker := BattleWarningPicker.new()
var _compact_mode := false
var _equipment_column_count := 2
var _equipment_actions: Array[Dictionary] = []
var _equipment_action_unit: BattleUnitState
var battle_log := preload("res://scripts/battle/ui/battle_log.gd").new()
var _message_serial := 0
var _card_hover_serial := 0

@onready var turn_order_bar: Control = %TurnOrderBar
@onready var detail_panel: BattleDetailPanel = %BattleDetailPanel
@onready var bottom_hud: Control = %BattleBottomHud
@onready var menu_button: Button = %MenuButton
@onready var equipment_region: Control = bottom_hud.get_node("%EquipmentRegion")
@onready var deployment_strip = bottom_hud.get_node("%DeploymentStrip")
@onready var start_battle_button: Button = bottom_hud.get_node("%StartBattleButton")
@onready var equipment_popup: PopupPanel = %EquipmentActionsPopup
@onready var battle_message_panel: PanelContainer = %BattleMessagePanel
@onready var battle_message_label: Label = %BattleMessageLabel


func _ready() -> void:
	theme = BattleTheme.create()
	deployment_strip.unit_selected.connect(deployment_unit_selected.emit)
	start_battle_button.add_theme_font_override("font", MenuTheme.titles())
	menu_button.add_theme_font_override("font", MenuTheme.titles())
	menu_button.add_theme_color_override("font_color", MenuTheme.ACCENT)
	menu_button.add_theme_font_size_override("font_size", 18)
	menu_button.custom_minimum_size = Vector2(94, 40)
	menu_button.text = "☰  菜单"
	menu_button.add_theme_stylebox_override("normal", BattleTheme.panel(Color("142428ee"), BattleMapMarks.GOLD))
	var veil := BattleTheme.panel(Color("101f24df"), Color("bb9456b0"))
	veil.content_margin_left = 10
	veil.content_margin_right = 10
	veil.content_margin_top = 6
	veil.content_margin_bottom = 6
	battle_message_panel.add_theme_stylebox_override("panel", veil)
	battle_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	battle_message_label.max_lines_visible = 3
	battle_message_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_apply_responsive_layout)
	start_battle_button.pressed.connect(func() -> void: start_battle_pressed.emit())
	call_deferred("_apply_responsive_layout")


func bind_battle(scene: BattleScene, battle_controller: BattleController) -> void:
	battle_scene = scene
	controller = battle_controller
	add_child(battle_log)
	battle_log.setup(controller)
	battle_log.expanded_changed.connect(_on_log_expanded)
	add_child(warning_picker)
	warning_picker.setup(scene.map_view)
	warning_picker.category_pressed.connect(_on_warning_category)
	if not deployment_unit_selected.is_connected(scene._select_deploy_unit):
		deployment_unit_selected.connect(scene._select_deploy_unit)
	if not start_battle_pressed.is_connected(scene._on_start_pressed):
		start_battle_pressed.connect(scene._on_start_pressed)
	if not menu_button.pressed.is_connected(scene._open_battle_menu):
		menu_button.pressed.connect(scene._open_battle_menu)
	_connect_bottom_hud(scene)
	bottom_hud.movement_card.inspect_requested.connect(inspect_movement)
	bottom_hud.movement_card.dash_requested.connect(scene._on_dash_pressed)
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
	if controller != null:
		battle_log.refresh()
	deployment_strip.refresh(controller, battle_scene.selected_deploy_unit if battle_scene != null else null)
	_refresh_turn_order()
	_refresh_bottom_hud()
	_apply_responsive_layout()


func is_compact_mode() -> bool:
	return _compact_mode


func get_equipment_column_count() -> int:
	return _equipment_column_count


func focus_menu_button() -> void:
	menu_button.grab_focus()


func _on_log_expanded(expanded: bool) -> void:
	if expanded:
		dismiss_detail()
		battle_message_panel.hide()
	_emit_layout()


## 瞄准等临时操作说明只随输入显示，不记入战斗历史。
func show_action_hint(message: String) -> void:
	if message.is_empty():
		return
	_message_serial += 1
	var serial := _message_serial
	battle_message_label.text = message
	battle_message_panel.visible = true
	_place_message()
	await get_tree().create_timer(3.0).timeout
	if is_inside_tree() and serial == _message_serial:
		battle_message_panel.visible = false


func get_battle_safe_rect() -> Rect2:
	if not is_node_ready():
		return Rect2(Vector2.ZERO, size)
	return Rect2(MAP_HORIZONTAL_INSET, 88, maxf(1, size.x - MAP_HORIZONTAL_INSET * 2), maxf(1, bottom_hud.position.y - 96))


func _emit_layout() -> void:
	# 取景只避开常驻栏。固定详情时，只有血条、意图和移动标注需要让出右侧。
	var camera := get_battle_safe_rect()
	var labels := camera
	if battle_log.is_inside_tree() and battle_log.page.visible:
		labels.end.x = minf(labels.end.x, battle_log.page.position.x - 12.0)
	elif detail_panel.visible and detail_panel.is_locked():
		labels.end.x = minf(labels.end.x, detail_panel.position.x - 12.0)
	layout_changed.emit(camera, labels)


func clear_detail_inspection() -> void:
	_card_hover_serial += 1
	equipment_popup.call("close")
	detail_panel.call("dismiss")
	_apply_responsive_layout()


func preview_unit(unit: BattleUnitState, lock: bool = false) -> void:
	if not lock and (battle_log.page.visible or detail_panel.call("protects_card_reading")):
		return
	detail_panel.call("preview_unit", unit)
	if lock:
		detail_panel.call("lock_current")
	_apply_responsive_layout()


func preview_object(object_state: BattleObjectState, lock: bool = false) -> void:
	if not lock and (battle_log.page.visible or detail_panel.call("protects_card_reading")):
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


func _refresh_turn_order() -> void:
	if controller == null:
		turn_order_bar.call("bind_round", [], -1, 0)
		return
	turn_order_bar.call("set_compact", _compact_mode)
	if controller.phase == BattleController.Phase.DEPLOYMENT:
		turn_order_bar.call("bind_deployment", battle_scene.selected_deploy_unit if battle_scene != null else null, controller.can_start_battle())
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
		"card_pressed": Callable(scene, "_select_card"),
		"move_pressed": Callable(scene, "_on_move_pressed"),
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
	if not turn_order_bar.is_connected("unit_pressed", inspect_unit):
		turn_order_bar.connect("unit_pressed", inspect_unit)


func _on_card_hovered(card: CardData) -> void:
	_card_hover_serial += 1
	var serial := _card_hover_serial
	await get_tree().create_timer(0.15).timeout
	if not is_inside_tree() or serial != _card_hover_serial or battle_log.page.visible:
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
	if battle_log.page.visible or detail_panel.call("protects_card_reading"):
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
		var playable := controller.can_play_card_with_mode(unit, card, CardEnums.CardPlayMode.NORMAL)
		context["playable"] = playable
		if not playable:
			context["unavailable_reason"] = "定身期间无法使用此牌" if card.is_movement_blocked_for(unit) else "当前条件不满足，无法打出"
	return context


func _on_unit_hovered(unit: BattleUnitState) -> void:
	preview_unit(unit)


func _on_unit_unhovered(_unit: BattleUnitState) -> void:
	clear_detail_preview()


func inspect_unit(unit: BattleUnitState, status_key := "") -> void:
	if unit != detail_panel.locked_enemy():
		preview_unit(unit, true)
	elif status_key.is_empty():
		clear_detail_inspection()
	if not status_key.is_empty():
		detail_panel.select_enemy_status(status_key)


func _on_warning_category(mode: BattleWarningZones.Filter) -> void:
	if detail_panel.locked_enemy() != null:
		detail_panel.dismiss()
	battle_scene.map_view.warning_zones.select(mode)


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
	if str(action_id) in TalentCatalog.TACTICS:
		battle_scene._on_tactic_pressed(unit, str(action_id))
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


func _on_detail_lock_changed(locked: bool) -> void:
	if locked:
		battle_log.dismiss()
	equipment_popup.call("close")
	var zones := battle_scene.map_view.warning_zones
	var enemy := detail_panel.locked_enemy()
	if controller.phase == BattleController.Phase.BATTLE and enemy != zones.selected_owner:
		zones.select(BattleWarningZones.Filter.ALL, enemy)
	_emit_layout()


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
	menu_button.size = Vector2(94, 40)
	var turn_width := minf(590.0, maxf(300.0, size.x * 0.42))
	turn_order_bar.position = Vector2((size.x - turn_width) * 0.5, 12.0)
	turn_order_bar.size = Vector2(turn_width, 68.0)
	warning_picker.position = Vector2(119, 12)
	warning_picker.size = Vector2(clampf(turn_order_bar.position.x - 130, 0, 238), 54)

	battle_log.place(size, bottom_hud.position.y)
	_place_message()

	var detail_width := BattleTheme.DETAIL_WIDTH
	detail_panel.size = Vector2(detail_width, minf(564.0, floorf(bottom_hud.position.y - 108.0)))
	detail_panel.position = Vector2(size.x - detail_width - 16.0, 96.0)
	detail_panel.z_index = 30

	_emit_layout()


func _place_message() -> void:
	var label := battle_message_label
	var font := label.get_theme_font("font")
	var height := label.get_theme_font_size("font_size")
	var maximum := minf(480, size.x - 40)
	var width := clampf(ceilf(font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, height).x) + 26, 108, maxf(108, maximum))
	battle_message_panel.size = Vector2(width, 38)
	battle_message_panel.position = Vector2(roundf((size.x - width) * 0.5), bottom_hud.position.y - battle_message_panel.size.y - 10)
