extends Control
class_name BattleScene

const DEFAULT_SCENARIO := preload("res://resources/battle/sample_battle_scenario.tres")
const ZONE_CARD_PICKER := preload("res://scripts/battle/ui/battle_zone_card_picker.gd")
const UNIT_TARGET_PICKER := preload("res://scripts/battle/ui/battle_unit_target_picker.gd")
const PREPLAY_PANEL := preload("res://scripts/battle/ui/battle_preplay_panel.gd")

enum InputMode {
	NONE,
	MOVE,
	BASIC_ATTACK_TARGET,
	CARD_TARGET,
	CARD_LANDING,
	CURSE_TARGET,
	CURSE_CELL,
	CONSUMABLE_CELL,
	EQUIPMENT_CELL,
	TACTIC_CELL,
	SURFACE_DIRECTION,
}

@export var scenario: BattleScenario
@export var animate_effects := true
var effect_player: BattleEffectPlayer

var controller := BattleController.new()
var selected_deploy_unit: BattleUnitState
var input_mode: int = InputMode.NONE
var pending_equipment_choices := {}
var tactic_targets := {}
var pending_tactic := ""
var pending_consumable_slot := -1
var pending_card: CardData
var pending_play_mode: int = CardEnums.CardPlayMode.NORMAL
var pending_equipment_slot: String = ""
var pending_extra_context: Dictionary = {}
var pending_surface_targets: Array = []
var pending_unit_target: BattleUnitState
var _weapon_choice_popup: PopupPanel
var _weapon_choice_list: VBoxContainer
var _weapon_choice_next_mode: int = InputMode.NONE
var _weapon_choice_card: CardData
var _weapon_choice_play_mode: int = CardEnums.CardPlayMode.NORMAL
var _weapon_choice_extra_context: Dictionary = {}
var _play_choice_popup: PopupPanel
var _play_choice_list: VBoxContainer
var _play_choice_card: CardData
var _card_choice_popup: PopupPanel
var _card_choice_list: VBoxContainer
var _card_choice_card: CardData
var _card_choice_play_mode: int = CardEnums.CardPlayMode.NORMAL
var _card_choice_extra_context: Dictionary = {}
var _preplay_panel: BattlePreplayPanel
var _preplay_card: CardData
var _preplay_play_mode: int = CardEnums.CardPlayMode.NORMAL
var _preplay_extra_context: Dictionary = {}
var _preplay_targets: Array = []
var _hand_card_choice_popup: PopupPanel
const HAND_GALLERY := preload("res://scripts/battle/ui/battle_selection_view.gd")
var _hand_gallery: HAND_GALLERY
var _hand_card_choice_selected: Array[CardData] = []
var _zone_card_picker
var _unit_target_picker
const PILE_BROWSER := preload("res://scripts/battle/ui/battle_pile_browser.gd")
var _discard_popup: PILE_BROWSER
var _draw_choice_popup: PopupPanel
var _draw_choice_list: VBoxContainer
var _draw_choice_card: CardData
var _draw_choice_play_mode: int = CardEnums.CardPlayMode.NORMAL
var _ordered_discard_popup: PopupPanel
var _ordered_discard_list: VBoxContainer
var _ordered_discard_selected_label: Label
var _ordered_discard_card: CardData
var _ordered_discard_play_mode: int = CardEnums.CardPlayMode.NORMAL
var _ordered_discard_extra_context: Dictionary = {}
var _ordered_discard_selected_cards: Array[CardData] = []
var _ordered_discard_max_count: int = 0
var _ordered_discard_min_count: int = 0
var _ordered_discard_confirm_button: Button
var _ordered_discard_is_ranger_debt: bool = false
var _ordered_discard_is_discard_activation: bool = false
var _ordered_discard_is_pending_ranger: bool = false
var _ranger_blend_popup: PopupPanel
var _ranger_blend_list: VBoxContainer
var _ranger_recipe_card: CardData
var _ranger_recipe_play_mode: int = CardEnums.CardPlayMode.NORMAL
var _ranger_enemy_hand_target: BattleUnitState
var _druid_prepare_hand_choice_active: bool = false
var _curse_popup: PopupPanel
var _curse_list: VBoxContainer
var _curse_choice_popup: PopupPanel
var _curse_choice_list: VBoxContainer
var _curse_choice_card: CardData
var _curse_choice_play_mode: int = CardEnums.CardPlayMode.NORMAL
var _curse_choice_extra_context: Dictionary = {}
var _intent_choice_popup: PopupPanel
var _intent_choice_list: VBoxContainer
var _intent_choice_card: CardData
var _intent_choice_play_mode: int = CardEnums.CardPlayMode.NORMAL
var _intent_choice_extra_context: Dictionary = {}
var _manifest_popup: PopupPanel
var _manifest_view: HAND_GALLERY
var _manifest_selected: Array[CardData] = []
var _pending_curse: CurseInstance
var _pending_curse_action_id: String = ""
var _adventure_result: BattleResult
var _return_to_map_button: Button
var _refresh_scheduled := false
var _menu_return: BattleReturnMenu
var _adventure_battle_bound := false

@onready var map_view: BattleMapView = %MapView
var _movement_action_unit: BattleUnitState
var hand_input: BattleHandInput

@onready var battle_hud_root: Control = %BattleHudRoot
@onready var battle_menu: Control = %BattleMenu
@onready var resume_battle_button: Button = %ResumeBattleButton
@onready var restart_battle_button: Button = %RestartBattleButton
@onready var restart_confirmation: ConfirmationDialog = %RestartConfirmation
@onready var defeat_all_enemies_button: Button = %DefeatAllEnemiesButton
@onready var defeat_all_enemies_confirmation: ConfirmationDialog = %DefeatAllEnemiesConfirmation


func _ready() -> void:
	theme = BattleTheme.create()
	var backdrop := ColorRect.new()
	backdrop.color = Color("1d262a")
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	move_child(backdrop,0)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for panel in battle_menu.find_children("*", "PanelContainer", true, false):
		FolioTrim.frame(panel as PanelContainer)
	FolioTrim.emphasize(%ResumeBattleButton)
	controller.state_changed.connect(_schedule_refresh)
	controller.battle_finished.connect(_on_battle_finished)
	map_view.setup(self, controller)
	battle_hud_root.layout_changed.connect(map_view.set_layout_rects)
	hand_input = BattleHandInput.new()
	add_child(hand_input)
	hand_input.setup(self, battle_hud_root.bottom_hud)
	battle_hud_root.bind_battle(self, controller)
	resume_battle_button.pressed.connect(_close_battle_menu)
	restart_battle_button.pressed.connect(_request_battle_restart)
	restart_confirmation.confirmed.connect(_restart_current_battle)
	defeat_all_enemies_button.pressed.connect(_request_defeat_all_enemies)
	defeat_all_enemies_confirmation.confirmed.connect(_defeat_all_enemies_for_test)
	_create_weapon_choice_popup()
	_create_play_choice_popup()
	_create_card_choice_popup()
	_create_preplay_popup()
	_create_hand_card_choice_popup()
	_unit_target_picker = UNIT_TARGET_PICKER.new()
	_unit_target_picker.target_submitted.connect(_submit_unit_target_choice)
	_unit_target_picker.selection_cancelled.connect(_cancel_unit_target_choice)
	add_child(_unit_target_picker)
	_zone_card_picker = ZONE_CARD_PICKER.new()
	_zone_card_picker.selection_submitted.connect(_on_zone_card_picker_submitted)
	_zone_card_picker.selection_cancelled.connect(_on_zone_card_picker_cancelled)
	_zone_card_picker.zone_browsed.connect(_on_zone_card_picker_zone_browsed)
	add_child(_zone_card_picker)
	controller.resolution_runner.unit_target_choice_requested.connect(_on_unit_target_choice_requested)
	controller.resolution_runner.unit_target_choice_cleared.connect(_schedule_refresh)
	_create_discard_popup()
	_create_draw_choice_popup()
	_create_ordered_discard_choice_popup()
	_create_ranger_blend_popup()
	_create_curse_popup()
	_create_curse_choice_popup()
	_create_intent_choice_popup()
	_create_manifest_popup()
	_create_return_to_map_button()
	var startup_scenario := scenario
	var adventure_session := get_node_or_null("/root/AdventureSession")
	if adventure_session != null and adventure_session.has_method("consume_pending_battle_scenario"):
		var pending_scenario = adventure_session.call("consume_pending_battle_scenario")
		if pending_scenario is BattleScenario:
			startup_scenario = pending_scenario as BattleScenario
			_adventure_battle_bound = true
	if startup_scenario == null:
		startup_scenario = DEFAULT_SCENARIO
	if startup_scenario == DEFAULT_SCENARIO:
		startup_scenario = DEFAULT_SCENARIO.duplicate(true) as BattleScenario
		startup_scenario.enemies.clear()
		startup_scenario.enemies.append(ChapterOneEnemyCatalog.create_enemy(&"hungry_fish", 1001))
		startup_scenario.enemies.append(ChapterOneEnemyCatalog.create_enemy(&"harpoon_fish", 1002))
	controller.setup(startup_scenario)
	var sounds := BattleSounds.new()
	add_child(sounds)
	controller.effect_presented.connect(sounds.receive)
	if animate_effects:
		effect_player = BattleEffectPlayer.new()
		add_child(effect_player)
		effect_player.bind(controller, map_view)
	selected_deploy_unit = controller.get_first_undeployed_player()
	_menu_return = preload("res://scenes/ui/battle_return_menu.tscn").instantiate() as BattleReturnMenu
	_menu_return.safety_probe = get_menu_return_state
	resume_battle_button.get_parent().add_child(_menu_return)
	_refresh()


func get_menu_return_state() -> Dictionary:
	if _adventure_result != null and _adventure_battle_bound:
		return {"ok": false, "message": "请先通过战斗结果按钮结算本场战斗，再从地图返回。"}
	var choosing := false
	for popup in [_hand_card_choice_popup, _zone_card_picker, _unit_target_picker, _ordered_discard_popup, _draw_choice_popup, _manifest_popup]:
		if popup != null and popup.visible:
			choosing = true
	var state := BattleNavigationGuard.check(controller, choosing)
	state["standalone"] = not _adventure_battle_bound
	return state


func _exit_tree() -> void:
	if controller != null and controller.resolution_runner != null:
		controller.resolution_runner.close_scene()
		controller.action_resolution_active = false
		controller.cards_in_flight.clear()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	if _menu_return != null and _menu_return.confirmation.visible:
		_menu_return.confirmation.hide()
	elif defeat_all_enemies_confirmation.visible:
		defeat_all_enemies_confirmation.hide()
	elif restart_confirmation.visible:
		restart_confirmation.hide()
	elif not battle_menu.visible and battle_hud_root.battle_log.dismiss():
		pass
	elif not battle_menu.visible and battle_hud_root.call("dismiss_detail"):
		pass
	elif not battle_menu.visible and input_mode != InputMode.NONE:
		_clear_input()
		_refresh()
	else:
		_set_battle_menu_visible(not battle_menu.visible)
	get_viewport().set_input_as_handled()


func _open_battle_menu() -> void:
	_set_battle_menu_visible(true)


func _close_battle_menu() -> void:
	_set_battle_menu_visible(false)


func _set_battle_menu_visible(value: bool) -> void:
	if value:
		hand_input.cancel_drag()
	battle_menu.visible = value
	controller.resolution_runner.timing.paused = value
	if value:
		resume_battle_button.grab_focus()
	else:
		battle_hud_root.call("focus_menu_button")


func _request_battle_restart() -> void:
	restart_confirmation.popup_centered(Vector2i(420, 180))


func _restart_current_battle() -> void:
	restart_battle_button.disabled = true
	resume_battle_button.disabled = true
	var adventure_session := get_node_or_null("/root/AdventureSession")
	if adventure_session != null and adventure_session.has_method("restart_pending_battle"):
		var restarted := bool(adventure_session.call("restart_pending_battle"))
		if restarted:
			return
	get_tree().reload_current_scene()


func _request_defeat_all_enemies() -> void:
	defeat_all_enemies_confirmation.popup_centered(Vector2i(460, 190))


func _defeat_all_enemies_for_test() -> void:
	if controller == null or controller.phase == BattleController.Phase.ENDED:
		return
	_close_battle_menu()
	for enemy in controller.enemy_units.duplicate():
		if enemy == null:
			continue
		var attempts := 0
		while enemy.is_alive() and attempts < 8:
			attempts += 1
			controller.apply_damage(null, enemy, enemy.get_max_health() + 999, "测试击败", {
				"fixed_damage": true,
				"test_action": true,
			})
	controller._check_battle_end()


func _schedule_refresh() -> void:
	if _refresh_scheduled:
		return
	_refresh_scheduled = true
	call_deferred("_run_scheduled_refresh")


func _on_unit_target_choice_requested(_choice) -> void:
	_schedule_refresh()


func _run_scheduled_refresh() -> void:
	if not _refresh_scheduled:
		return
	_refresh_scheduled = false
	_refresh()


func _create_return_to_map_button() -> void:
	_return_to_map_button = Button.new()
	_return_to_map_button.text = "选择战斗奖励"
	_return_to_map_button.tooltip_text = "结算战斗并进入卡牌奖励选择"
	_return_to_map_button.visible = false
	_return_to_map_button.set_anchors_preset(Control.PRESET_CENTER)
	_return_to_map_button.offset_left = -120.0
	_return_to_map_button.offset_top = -26.0
	_return_to_map_button.offset_right = 120.0
	_return_to_map_button.offset_bottom = 26.0
	_return_to_map_button.pressed.connect(_on_return_to_map_pressed)
	add_child(_return_to_map_button)


func _on_battle_finished(result: BattleResult) -> void:
	battle_hud_root.battle_message_panel.hide()
	_adventure_result = result
	var adventure_session := get_node_or_null("/root/AdventureSession")
	var has_pending_battle := adventure_session != null and adventure_session.has_method("has_pending_battle") \
		and bool(adventure_session.call("has_pending_battle"))
	_return_to_map_button.visible = has_pending_battle
	_return_to_map_button.disabled = controller.is_resolving_actions()
	var grants_reward := result.victory and adventure_session != null \
		and adventure_session.has_method("pending_battle_grants_reward") \
		and bool(adventure_session.call("pending_battle_grants_reward"))
	_return_to_map_button.text = "选择战斗奖励" if grants_reward else "返回大地图"
	_return_to_map_button.tooltip_text = "结算战斗并进入卡牌奖励选择" if grants_reward else "提交战斗结果并返回冒险地图"


func _on_return_to_map_pressed() -> void:
	if _adventure_result == null or controller.is_resolving_actions():
		return
	var adventure_session := get_node_or_null("/root/AdventureSession")
	if adventure_session == null or not adventure_session.has_method("complete_pending_battle"):
		return
	_return_to_map_button.disabled = true
	adventure_session.call("complete_pending_battle", _adventure_result)


func handle_map_click(position: Vector2, cancel_on_rejection := false) -> void:
	if _actions_locked():
		return
	var cell := controller.map_data.map_to_cell(position)

	if controller.phase == BattleController.Phase.DEPLOYMENT:
		_handle_deployment_click(cell)
		return

	if controller.phase != BattleController.Phase.BATTLE:
		return
	var clicked_unit := controller.get_unit_at_cell(cell)
	var clicked_object := controller.get_battle_object_at_cell(cell)
	if input_mode == InputMode.NONE:
		if clicked_unit != null and clicked_unit.faction == BattleUnitState.Faction.ENEMY:
			battle_hud_root.inspect_unit(clicked_unit)
			_refresh()
			return
		if clicked_unit == null and clicked_object == null:
			battle_hud_root.call("clear_detail_inspection")
			_refresh()
			return
	if controller.current_unit == null or controller.current_unit.faction != BattleUnitState.Faction.PLAYER:
		return
	match input_mode:
		InputMode.TACTIC_CELL:
			if tactic_targets.has(cell) and BattleTactics.perform(controller, controller.current_unit, pending_tactic, tactic_targets[cell]):
				_clear_input()
		InputMode.EQUIPMENT_CELL:
			if pending_equipment_choices.has(cell):
				var action: Dictionary = pending_equipment_choices[cell]
				if controller.activate_equipment_action(controller.current_unit, action.effect, action.action_id):
					_clear_input()
		InputMode.BASIC_ATTACK_TARGET:
			_handle_basic_attack_target(clicked_unit, clicked_object)
		InputMode.CARD_TARGET:
			if not _handle_card_target(cell, clicked_unit, clicked_object) and cancel_on_rejection and input_mode != InputMode.SURFACE_DIRECTION:
				_clear_input()
		InputMode.CARD_LANDING:
			if not _handle_card_landing(cell) and cancel_on_rejection and input_mode != InputMode.SURFACE_DIRECTION:
				_clear_input()
		InputMode.SURFACE_DIRECTION:
			var user := controller.current_unit
			if controller.map_data.is_valid_cell(cell) and cell != user.cell:
				var heading := BattleHexGrid.direction_index(user.cell, cell)
				var options := pending_extra_context.merged({"surface_direction": heading}, true)
				if _submit_card(user, pending_card, pending_surface_targets.duplicate(), options, pending_play_mode):
					_clear_input()
					_hide_discard_popup()
		InputMode.MOVE:
			var moved := controller.move_current_unit_to_cell(cell)
			if moved or cancel_on_rejection:
				_clear_input()
		InputMode.CURSE_TARGET:
			_resolve_pending_curse_action({"target": clicked_unit})
		InputMode.CURSE_CELL:
			_resolve_pending_curse_action({"target_cell": cell})
		InputMode.CONSUMABLE_CELL:
			if ConsumableBattleService.use(controller, controller.current_unit, pending_consumable_slot, cell):
				_clear_input()
		_:
			_show_action_hint("请选择移动、攻击或一张手牌。")
	_refresh()


func get_map_preview_context() -> Dictionary:
	return {
		"input_mode": input_mode,
		"selected_deploy_unit": selected_deploy_unit,
		"pending_card": pending_card,
		"pending_play_mode": pending_play_mode,
		"pending_equipment_slot": pending_equipment_slot,
		"pending_extra_context": pending_extra_context.duplicate(),
		"pending_unit_target": pending_unit_target,
		"pending_target_type": _get_pending_card_target_type(),
		"tactic_cells":tactic_targets.keys(),
		"equipment_cells":pending_equipment_choices.keys(),
	}


func _handle_deployment_click(cell: Vector2i) -> void:
	if selected_deploy_unit == null:
		selected_deploy_unit = controller.get_first_undeployed_player()
	if selected_deploy_unit != null and controller.deploy_player_unit_at_cell(selected_deploy_unit, cell):
		selected_deploy_unit = controller.get_first_undeployed_player()
	_refresh()


func _handle_basic_attack_target(
	clicked_unit: BattleUnitState,
	clicked_object: BattleObjectState = null
) -> void:
	if clicked_unit != null and clicked_unit.faction == BattleUnitState.Faction.ENEMY:
		controller.basic_attack(controller.current_unit, clicked_unit, pending_equipment_slot)
		_clear_input()
	elif clicked_object != null and clicked_object.is_targetable():
		controller.basic_attack_object(controller.current_unit, clicked_object, pending_equipment_slot)
		_clear_input()
	else:
		_show_action_hint("请选择一个敌方目标或可破坏对象进行普通攻击。")


# 只在控制器接受并支付后开始出牌动画，不改变行动帧、选择暂停或效果计时。
func _submit_card(user: BattleUnitState, card: CardData, targets: Array, context: Dictionary, mode: int) -> bool:
	if not context.has("surface_direction") and BattleSurfaceService.preview_card(controller, user, card, targets, context).choose_direction:
		if not controller.can_preview_card_targets(user, card, targets, context.get("equipment_slot", ""), mode, context):
			return false
		pending_card = card
		pending_play_mode = mode
		pending_extra_context = context.duplicate()
		pending_surface_targets = targets.duplicate()
		input_mode = InputMode.SURFACE_DIRECTION
		_show_action_hint("脚下触发烈焰。指向任意一格预览扩散范围，点击确认方向。")
		_refresh()
		return false
	var accepted := controller.play_card(user, card, targets, context, mode)
	if accepted and hand_input != null:
		hand_input.played(card)
	return accepted


# 接受一个合法步骤（包括等待下一次选择）即返回 true。拒绝时拖放归位，点击仍允许重新选点。
func _handle_card_target(
	cell: Vector2i,
	clicked_unit: BattleUnitState,
	clicked_object: BattleObjectState = null
) -> bool:
	if pending_card == null:
		_clear_input()
		return false

	var played := false
	var target_type := _get_pending_card_target_type()
	var play_context := pending_extra_context.duplicate()
	play_context["equipment_slot"] = pending_equipment_slot
	play_context["play_mode"] = pending_play_mode
	if bool(play_context.get("preplay_cell_pending", false)):
		play_context.erase("preplay_cell_pending")
		if pending_card.effect is DruidElementInvocationCardEffect:
			var ctx := _build_card_choice_context(pending_card, pending_play_mode, play_context)
			if not pending_card.effect.get_area_target_cells(ctx).has(cell):
				return false
			if not play_context.has("selected_cell"):
				pending_extra_context["selected_cell"] = cell
				_show_action_hint("再选择另一格元素地表。" if int(ctx.druid_orientation) == 1 else "选择第2格，或再次点击第1格只铺设1格。")
				_refresh()
				return true
			if int(ctx.druid_orientation) == 0:
				play_context["surface_cells"] = [ctx.selected_cell] if cell == ctx.selected_cell else [ctx.selected_cell, cell]
				if pending_card.effect.requires_weapon_choice(ctx):
					_continue_card_with_extra_context(pending_card, pending_play_mode, play_context)
					return true
			played = _submit_card(controller.current_unit, pending_card, [cell], play_context, pending_play_mode)
			if played:
				_clear_input()
			return played
		play_context["selected_cell"] = cell
		if pending_card.effect is RangerWaitingPreyCardEffect:
			var first_context := play_context.duplicate()
			first_context.erase("selected_cell")
			first_context["controller"] = controller
			first_context["user"] = controller.current_unit
			if not pending_card.effect.get_area_target_cells(first_context).has(cell):
				return false
			_continue_card_with_extra_context(pending_card, pending_play_mode, play_context)
			return true
		if _get_card_target_type(pending_card, pending_play_mode, play_context) == CardEnums.TargetType.AREA:
			played = _submit_card(controller.current_unit, pending_card, [cell], play_context, pending_play_mode)
			if played:
				_clear_input()
			return played
		_continue_card_with_extra_context(pending_card, pending_play_mode, play_context)
		return true
	if target_type == CardEnums.TargetType.AREA:
		played = _submit_card(controller.current_unit, pending_card, [cell], play_context, pending_play_mode)
	elif clicked_unit != null:
		# 两阶段选点按效果能力接入，不逐一枚举卡牌类型。
		if pending_card.effect != null and pending_card.effect.requires_landing_choice(play_context) and not play_context.has("landing_cell"):
			if not controller.can_preview_card_targets(controller.current_unit, pending_card, [clicked_unit], pending_equipment_slot, pending_play_mode, play_context):
				return false
			pending_unit_target = clicked_unit
			input_mode = InputMode.CARD_LANDING
			_show_action_hint("选择合法落点。")
			_refresh()
			return true
		if pending_card.effect is RangerStealPlanCardEffect and not play_context.has("selected_enemy_card") and not clicked_unit.hand.is_empty():
			_show_ranger_enemy_hand_choice(clicked_unit)
			return true
		var selected_targets: Array = [clicked_unit]
		if _needs_posttarget_configuration(pending_card, pending_play_mode, play_context, selected_targets):
			_show_posttarget_configuration(pending_card, pending_play_mode, play_context, selected_targets)
			_refresh()
			return true
		played = _submit_card(controller.current_unit, pending_card, selected_targets, play_context, pending_play_mode)
	elif clicked_object != null and pending_card.can_target_objects():
		played = _submit_card(
			controller.current_unit,
			pending_card,
			[clicked_object],
			play_context,
			pending_play_mode
		)
	else:
		_show_action_hint("请选择一个合法单位或战场对象打出卡牌。")

	if played:
		_clear_input()
		_hide_discard_popup()
	return played


func _handle_card_landing(cell: Vector2i) -> bool:
	if pending_card == null or pending_unit_target == null:
		_clear_input()
		return false
	var play_context := pending_extra_context.duplicate()
	play_context["equipment_slot"] = pending_equipment_slot
	play_context["play_mode"] = pending_play_mode
	play_context["landing_cell"] = cell
	var played := _submit_card(controller.current_unit, pending_card, [pending_unit_target], play_context, pending_play_mode)
	if played:
		_clear_input()
		_hide_discard_popup()
	return played


func _on_start_pressed() -> void:
	if _actions_locked():
		return
	controller.start_battle()
	_refresh()


func _on_dash_pressed() -> void:
	var unit := controller.current_unit
	if _actions_locked() or not MovementActionCard.offers_dash(unit, controller) or not controller.can_dash(unit):
		return
	_clear_input()
	if controller.dash(unit) and controller.current_unit == unit and unit.dash_distance > 0:
		_on_move_pressed()
	_refresh()


func _on_move_pressed() -> void:
	var unit := controller.current_unit
	if _actions_locked() or MovementActionCard.offers_dash(unit, controller) \
			or MovementActionCard.unavailable_reason(unit, controller, true) != "":
		return
	_clear_input()
	battle_hud_root.dismiss_detail()
	input_mode = InputMode.MOVE
	_movement_action_unit = controller.current_unit
	battle_hud_root.refresh_view()
	_show_action_hint("请选择移动位置。")
	map_view.invalidate_preview_cache()
	map_view.queue_redraw()


func _on_attack_pressed() -> void:
	if _actions_locked():
		return
	_clear_input()
	if _needs_weapon_choice(controller.current_unit):
		_show_weapon_choice(InputMode.BASIC_ATTACK_TARGET)
	else:
		input_mode = InputMode.BASIC_ATTACK_TARGET
		_show_action_hint("请选择普通攻击目标。")
	_refresh()


func _on_deck_pressed() -> void:
	_discard_popup.open(self, "draw")


func _on_discard_pressed() -> void:
	_discard_popup.open(self, "discard")


func _on_enchant_pressed() -> void:
	_discard_popup.open(self, "enchant")


func _on_mana_pressed() -> void:
	_discard_popup.open(self, "mana")


func _on_end_turn_pressed() -> void:
	if _actions_locked():
		return
	_clear_input()
	var unit := controller.current_unit
	if unit != null and unit.is_ranger() and unit.ranger_state.discard_debt > 0 and not unit.hand.is_empty():
		_show_ranger_discard_debt(unit)
		return
	controller.end_current_turn()
	_refresh()


func _select_deploy_unit(unit: BattleUnitState) -> void:
	if _actions_locked():
		return
	selected_deploy_unit = unit
	_refresh()


func _on_tactic_pressed(unit: BattleUnitState, key: String) -> void:
	if _actions_locked() or not BattleTactics.ready(controller, unit, key):
		return
	_clear_input()
	if key == "taunt":
		BattleTactics.perform(controller, unit, key)
	else:
		pending_tactic = key
		tactic_targets = BattleTactics.targets(controller, unit, key)
		input_mode = InputMode.TACTIC_CELL
		_show_action_hint(str(TalentCatalog.DETAILS[key].effect))
	_refresh()


func _on_equipment_action_pressed(unit: BattleUnitState, effect: EquipmentEffect, action_id: String = "default") -> void:
	if _actions_locked():
		return
	_clear_input()
	for action in unit.get_equipment_actions({"controller":controller}):
		if action.effect == effect and action.has("destination") and action.enabled:
			pending_equipment_choices[action.destination] = action
	if not pending_equipment_choices.is_empty():
		input_mode = InputMode.EQUIPMENT_CELL
		_show_action_hint("选择高亮的目标格。")
	else:
		controller.activate_equipment_action(unit, effect, action_id)
	_refresh()


func _on_druid_prepare_transform_pressed(unit: BattleUnitState) -> void:
	if _actions_locked():
		return

	_clear_input()
	if unit == null or unit != controller.current_unit:
		return
	if not controller.can_use_druid_prepare_transform(unit):
		return
	_druid_prepare_hand_choice_active = true
	_show_action_hint("选择一张手牌逆置置入法力区。")
	_refresh()


func _on_druid_prepare_untransform_pressed(unit: BattleUnitState) -> void:
	if _actions_locked():
		return

	_clear_input()
	controller.use_druid_prepare_untransform(unit)
	_refresh()


func _select_discard_card(card: CardData) -> void:
	if _actions_locked():
		return

	_clear_input()
	_hide_discard_popup()
	if card == null:
		return

	var play_mode := CardEnums.CardPlayMode.MOMENTUM
	if _needs_draw_pile_choice(card, play_mode):
		_show_draw_pile_choice(card, play_mode)
		_refresh()
		return
	var discard_choice_context := _build_card_choice_context(card, play_mode)
	if card.requires_curse_choice(discard_choice_context):
		_show_curse_choice(card, play_mode, {})
		_refresh()
		return
	if _needs_ordered_discard_choice(card, play_mode):
		_show_ordered_discard_choice(card, play_mode)
		_refresh()
		return
	if _needs_inventory_weapon_choice(card, play_mode):
		_show_inventory_weapon_choice(card, play_mode)
		_refresh()
		return

	_continue_card_with_extra_context(card, play_mode)


func _activate_discard_action(card: CardData) -> void:
	if _actions_locked() or controller.current_unit == null or card == null:
		return
	var context := {
		"controller": controller,
		"user": controller.current_unit,
		"card": card,
		"ranger_discard_activation": true,
	}
	_hide_discard_popup()
	if card.requires_ordered_discard_choice(context):
		_ordered_discard_is_discard_activation = true
		_show_ordered_discard_choice(card, CardEnums.CardPlayMode.NORMAL, context)
		return
	controller.activate_discard_card(controller.current_unit, card, context)
	_refresh()


# 拖出时只准备棋盘预览。付款、选项和直接结算均等到松手才进入原点击流程。
func begin_hand_drag(card: CardData) -> bool:
	if _actions_locked():
		return false
	if card == null:
		if MovementActionCard.offers_dash(controller.current_unit, controller) \
				or MovementActionCard.unavailable_reason(controller.current_unit, controller, true) != "":
			return false
		_clear_input()
		input_mode = InputMode.MOVE
		_movement_action_unit = controller.current_unit
		return true
	if _druid_prepare_hand_choice_active:
		return true
	if pending_card == card and input_mode in [InputMode.CARD_TARGET, InputMode.CARD_LANDING]:
		return true
	var modes := _available_hand_play_modes(card)
	if modes.is_empty():
		return false
	_clear_input()
	if _needs_mode_choice(card, modes) or _card_prompt(card, modes[0], {}, true).is_valid():
		return true
	var mode := modes[0]
	var choice_context := _build_card_choice_context(card, mode)
	var first_cell := card.requires_preplay_cell(choice_context)
	if first_cell or not _is_direct_card_target(card, mode):
		pending_card = card
		pending_play_mode = mode
		pending_equipment_slot = str(choice_context.get("equipment_slot", ""))
		input_mode = InputMode.CARD_TARGET
		if first_cell:
			pending_extra_context["preplay_cell_pending"] = true
	return true


func _needs_mode_choice(card: CardData, modes: Array[int]) -> bool:
	var unit := controller.current_unit
	return modes.size() > 1 or (BattleTalentRules.has(unit, "blood_throne") and controller.get_card_ap_cost(unit, card) > unit.current_ap)


func _select_card(card: CardData) -> void:
	if _actions_locked():
		return
	# 与拖牌一致，选目标前让出整个战场。不可用的牌仍可点开看原因。
	battle_hud_root.dismiss_detail()
	if _druid_prepare_hand_choice_active:
		_select_druid_prepare_card(card)
		return
	_clear_input()
	var play_modes := _available_hand_play_modes(card)
	if play_modes.is_empty():
		battle_hud_root.inspect_card(card)
		_show_action_hint("%s 当前无法打出。" % card.card_name)
		_refresh()
		return
	if _needs_mode_choice(card, play_modes):
		_show_play_choice(card, play_modes)
		_refresh()
		return
	_select_card_with_mode(card, play_modes[0])


func _select_card_with_mode(card: CardData, play_mode: int) -> void:
	if _actions_locked():
		return
	_clear_input()
	_continue_card_with_extra_context(card, play_mode, {}, true)


func _begin_card_targeting(card: CardData, play_mode: int = CardEnums.CardPlayMode.NORMAL) -> void:
	pending_card = card
	pending_play_mode = play_mode
	input_mode = InputMode.CARD_TARGET
	var target_type := _get_pending_card_target_type()
	_show_action_hint("选择%s：%s，请点击%s。" % [CardEnums.play_mode_label(play_mode), card.card_name, "位置" if target_type == CardEnums.TargetType.AREA else "目标"])
	if (card.effect is RangerExoticSamplingCardEffect or card.effect is RangerWaitingPreyCardEffect or card.effect is RangerHuntingGroundLockdownCardEffect) and controller.current_unit != null \
			and controller.get_active_trap_count(controller.current_unit) >= controller.get_trap_limit(controller.current_unit):
		_show_action_hint("超限：放置后爆炸")


func _on_consumable_pressed(unit: BattleUnitState, slot: int) -> void:
	if not ConsumableBattleService.can_use(controller, unit, slot):
		return
	_clear_input()
	if unit.character_state.consumable_slots[slot].is_thrown():
		pending_consumable_slot = slot
		input_mode = InputMode.CONSUMABLE_CELL
		_show_action_hint("爆裂瓶：选择范围3内的位置，对周围一圈所有角色造成6点固定伤害。")
	else:
		ConsumableBattleService.use(controller, unit, slot)
	_refresh()


func _clear_input() -> void:
	tactic_targets.clear()
	pending_tactic = ""
	pending_equipment_choices.clear()
	input_mode = InputMode.NONE
	pending_consumable_slot = -1
	_movement_action_unit = null
	pending_card = null
	pending_play_mode = CardEnums.CardPlayMode.NORMAL
	pending_equipment_slot = ""
	pending_extra_context.clear()
	pending_surface_targets.clear()
	pending_unit_target = null
	_druid_prepare_hand_choice_active = false
	_pending_curse = null
	_pending_curse_action_id = ""
	if is_instance_valid(battle_hud_root):
		battle_hud_root.battle_message_panel.hide()
		battle_hud_root.call("refresh_movement_action")


func _select_druid_prepare_card(card: CardData) -> void:
	var unit := controller.current_unit
	if unit == null or card == null:
		_clear_input()
		_refresh()
		return
	if not controller.use_druid_prepare_transform(unit, card):
		_show_action_hint("%s 无法作为准备动作置入法力区。" % card.card_name)
		return

	_clear_input()
	_refresh()


func _actions_locked() -> bool:
	return controller != null and controller.is_resolving_actions()


func _hide_action_popups() -> void:
	if _weapon_choice_popup != null:
		_weapon_choice_popup.hide()
	if _play_choice_popup != null:
		_play_choice_popup.hide()
	if _card_choice_popup != null:
		_card_choice_popup.hide()
	if _draw_choice_popup != null:
		_draw_choice_popup.hide()
	if _ordered_discard_popup != null:
		_ordered_discard_popup.hide()
	if _curse_choice_popup != null:
		_curse_choice_popup.hide()
	if _intent_choice_popup != null:
		_intent_choice_popup.hide()


func _refresh() -> void:
	_refresh_scheduled = false
	if not is_inside_tree():
		return
	if _return_to_map_button != null and _adventure_result != null:
		_return_to_map_button.disabled = controller.is_resolving_actions()
	if input_mode == InputMode.MOVE and (controller.current_unit != _movement_action_unit \
		or controller.phase != BattleController.Phase.BATTLE \
		or controller.turn_flow_state != BattleController.TurnFlowState.ACTIVE):
		_clear_input()
	if _actions_locked():
		_hide_action_popups()
	_refresh_hand_card_choice_popup()
	_refresh_unit_target_choice_popup()
	battle_hud_root.refresh_view()
	_refresh_discard_popup()
	battle_hud_root.detail_panel.refresh_unit_inspection(controller)
	_refresh_curse_popup()
	_refresh_manifest_popup()
	map_view.invalidate_preview_cache()
	map_view.queue_redraw()
	hand_input.refresh()
	var current := controller.current_unit
	if not _actions_locked() and current != null and current.is_ranger() \
			and current.ranger_state.pending_hand_discard_count > 0 \
			and (_ordered_discard_popup == null or not _ordered_discard_popup.visible):
		_show_ranger_pending_hand_discard(current)


func _refresh_discard_popup() -> void:
	_discard_popup.refresh()


func _discard_card_button_text(card: CardData) -> String:
	var text := "%s | %s" % [card.card_name, card.get_card_type_label()]
	if card.has_momentum:
		var unit := controller.current_unit
		var mode := CardEnums.CardPlayMode.MOMENTUM
		text += "\n余势：%s" % card.get_special_condition_text(mode)
		if WarriorTalentRules.veteran(unit, mode):
			text += "  ·  百战武艺免 AP，结算后回手"
		elif BattleTalentRules.has(unit, "blood_throne"):
			for condition in card.get_special_conditions(mode):
				if condition is PayAPCondition:
					var hp := WarriorTalentRules.life_cost(unit, condition.amount)
					if hp > 0:
						text += "  ·  血铸王座消耗 %d 生命" % hp
	return text


func _exiled_card_button_text(unit: BattleUnitState, card: CardData) -> String:
	var text := "%s | 放逐" % card.card_name
	var context := {
		"controller": controller,
		"user": unit,
		"card": card,
	}
	var action_label := card.get_exile_action_label(context)
	if not action_label.is_empty():
		text += "\n%s" % action_label
	return text


func _activate_exiled_card(card: CardData) -> void:
	if _actions_locked():
		return
	if controller.current_unit == null or card == null:
		return

	if controller.activate_exiled_card(controller.current_unit, card):
		_clear_input()
		_hide_discard_popup()
	_refresh()


func _enchant_card_button_text(unit: BattleUnitState, card: CardData) -> String:
	var text := "%s | 附魔" % card.card_name
	var context := {
		"controller": controller,
		"user": unit,
		"card": card,
		"zone_name": "enchant",
	}
	var action_label := card.get_enchant_action_label(context)
	if not action_label.is_empty():
		text += "\n%s" % action_label
	return text


func _activate_enchant_card(card: CardData) -> void:
	if _actions_locked():
		return
	if controller.current_unit == null or card == null:
		return
	if controller.activate_enchant_card(controller.current_unit, card):
		_clear_input()
		_hide_discard_popup()
	_refresh()


func _available_hand_play_modes(card: CardData) -> Array[int]:
	var result: Array[int] = []
	var unit := controller.current_unit
	if unit == null or card == null:
		return result

	if controller.can_play_card_with_mode(unit, card, CardEnums.CardPlayMode.NORMAL):
		result.append(CardEnums.CardPlayMode.NORMAL)
	if controller.can_play_card_with_mode(unit, card, CardEnums.CardPlayMode.COMBO):
		result.append(CardEnums.CardPlayMode.COMBO)

	return result


func _get_card_target_type(card: CardData, play_mode: int, extra_context: Dictionary = {}) -> int:
	if card == null:
		return CardEnums.TargetType.NONE

	var context := extra_context.duplicate()
	context.merge({
		"controller": controller,
		"user": controller.current_unit,
		"card": card,
		"equipment_slot": pending_equipment_slot,
		"play_mode": play_mode,
	}, true)
	if controller.current_unit != null and controller.current_unit.has_method("get_druid_card_orientation"):
		context["druid_orientation"] = context.get("druid_orientation", controller.current_unit.get_druid_card_orientation(card))
	return card.get_target_type_for_mode(play_mode, context)


func _get_pending_card_target_type() -> int:
	return _get_card_target_type(pending_card, pending_play_mode, pending_extra_context)


func _is_direct_card_target(card: CardData, play_mode: int, extra_context: Dictionary = {}) -> bool:
	# 同一张牌的不同选项可以分别为直接结算或先选格，预览和提交必须读同一次选择。
	var target_type := _get_card_target_type(card, play_mode, extra_context)
	return target_type == CardEnums.TargetType.NONE or target_type == CardEnums.TargetType.SELF or target_type == CardEnums.TargetType.ALL


func _needs_draw_pile_choice(card: CardData, play_mode: int) -> bool:
	if card == null:
		return false

	return card.requires_draw_pile_choice({
		"controller": controller,
		"user": controller.current_unit,
		"card": card,
		"equipment_slot": pending_equipment_slot,
		"play_mode": play_mode,
	})


func _needs_ordered_discard_choice(card: CardData, play_mode: int, extra_context: Dictionary = {}) -> bool:
	if card == null or extra_context.has("ordered_discard_cards"):
		return false

	var context := extra_context.duplicate()
	context["controller"] = controller
	context["user"] = controller.current_unit
	context["card"] = card
	context["equipment_slot"] = pending_equipment_slot
	context["play_mode"] = play_mode
	return card.requires_ordered_discard_choice(context)


func _needs_inventory_weapon_choice(card: CardData, play_mode: int, extra_context: Dictionary = {}) -> bool:
	if card == null or extra_context.has("selected_inventory_weapon"):
		return false
	return card.requires_inventory_weapon_choice(
		_build_card_choice_context(card, play_mode, extra_context)
	)


func _needs_card_choice(card: CardData, play_mode: int, extra_context: Dictionary = {}) -> bool:
	return card != null and not extra_context.has("card_choice") \
		and card.requires_card_choice(_build_card_choice_context(card, play_mode, extra_context))


func _needs_preplay_configuration(card: CardData, play_mode: int, extra_context: Dictionary = {}) -> bool:
	return card != null and not bool(extra_context.get("preplay_configured", false)) \
		and card.requires_preplay_configuration(_build_card_choice_context(card, play_mode, extra_context))


func _needs_posttarget_configuration(card: CardData, play_mode: int, extra_context: Dictionary, targets: Array) -> bool:
	return card != null and not bool(extra_context.get("posttarget_configured", false)) \
		and card.requires_posttarget_configuration(_build_card_choice_context(card, play_mode, extra_context), targets)


func _play_direct_card(card: CardData, play_mode: int, extra_context: Dictionary = {}) -> bool:
	if controller.current_unit == null or card == null:
		return false

	var targets := []
	if _get_card_target_type(card, play_mode, extra_context) == CardEnums.TargetType.SELF:
		targets.append(controller.current_unit)

	var play_context := extra_context.duplicate()
	play_context["equipment_slot"] = pending_equipment_slot
	play_context["play_mode"] = pending_play_mode
	var played := _submit_card(controller.current_unit, card, targets, play_context, play_mode)
	if played:
		_clear_input()
		_hide_discard_popup()
	return played


func _show_action_hint(message: String) -> void:
	battle_hud_root.show_action_hint(message)


func _build_card_tooltip(card: CardData) -> String:
	var parts := PackedStringArray()
	var context := {
		"controller": controller,
		"user": controller.current_unit,
		"card": card,
	}
	if controller.current_unit != null and controller.current_unit.has_method("get_druid_card_orientation"):
		context["druid_orientation"] = context.get("druid_orientation", controller.current_unit.get_druid_card_orientation(card))
	parts.append(card.get_display_name_for_context(context))
	if controller.current_unit != null:
		parts.append("%dAP" % controller.get_card_ap_cost(controller.current_unit, card, context))
	else:
		parts.append("%dAP" % card.ap_cost)
	if card.is_druid_dual_card:
		parts.append(card.get_druid_orientation_label(context))
	parts.append(card.get_card_type_label())
	parts.append(card.get_play_timing_label())
	if card.has_momentum:
		parts.append("余势：%s" % card.get_special_condition_text(CardEnums.CardPlayMode.MOMENTUM))
	if card.has_combo:
		parts.append("连击：%s" % card.get_special_condition_text(CardEnums.CardPlayMode.COMBO))
	parts.append("射程 %.0f" % card.get_effective_range(controller.current_unit, pending_equipment_slot))
	var description := card.get_description_for_context(context)
	if not description.is_empty():
		parts.append(description)
	if controller.current_unit != null and card.requires_weapon_choice(context):
		parts.append(_strike_preview_text(controller.current_unit))
	return " | ".join(parts)


func _strike_preview_text(unit: BattleUnitState) -> String:
	var profile := unit.build_strike_profile_object(pending_equipment_slot)
	var text := "主手：基础伤害 %d / 伤害加值 %d" % [
		profile.primary_base_damage,
		profile.primary_damage_bonus,
	]
	if profile.add_offhand:
		text += " / 副手：基础伤害 %d / 伤害加值 %d" % [profile.offhand_base_damage, profile.offhand_damage_bonus]
	return text


func _clear_children(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _needs_weapon_choice(unit: BattleUnitState) -> bool:
	return unit != null and unit.faction == BattleUnitState.Faction.PLAYER and unit.needs_weapon_choice()


func _create_weapon_choice_popup() -> void:
	_weapon_choice_popup = PopupPanel.new()
	_weapon_choice_popup.title = "选择武器"
	_weapon_choice_popup.exclusive = true
	add_child(_weapon_choice_popup)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	_weapon_choice_popup.add_child(margin)

	_weapon_choice_list = VBoxContainer.new()
	_weapon_choice_list.custom_minimum_size = Vector2(240, 0)
	margin.add_child(_weapon_choice_list)


func _create_play_choice_popup() -> void:
	_play_choice_popup = PopupPanel.new()
	_play_choice_popup.title = "选择打出方式"
	_play_choice_popup.exclusive = true
	add_child(_play_choice_popup)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	_play_choice_popup.add_child(margin)

	_play_choice_list = VBoxContainer.new()
	_play_choice_list.custom_minimum_size = Vector2(260, 0)
	margin.add_child(_play_choice_list)


func _create_card_choice_popup() -> void:
	_card_choice_popup = PopupPanel.new()
	_card_choice_popup.title = "选择卡牌效果"
	_card_choice_popup.exclusive = true
	_card_choice_popup.popup_hide.connect(_on_card_choice_popup_hidden)
	add_child(_card_choice_popup)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	_card_choice_popup.add_child(margin)
	_card_choice_list = VBoxContainer.new()
	_card_choice_list.custom_minimum_size = Vector2(320, 0)
	margin.add_child(_card_choice_list)


func _create_preplay_popup() -> void:
	_preplay_panel = PREPLAY_PANEL.new()
	_preplay_panel.configuration_confirmed.connect(_on_preplay_configuration_confirmed)
	_preplay_panel.configuration_cancelled.connect(_cancel_preplay_configuration)
	add_child(_preplay_panel)


func _show_preplay_configuration(card: CardData, play_mode: int, extra_context: Dictionary = {}) -> void:
	if card == null:
		return
	var context := _build_card_choice_context(card, play_mode, extra_context)
	var spec := card.get_preplay_configuration(context)
	var cost := int(spec.get("resonance_cost", 0))
	if cost > 0 and controller.current_unit.is_druid():
		spec = spec.duplicate()
		var excluded := context.get("burn_card") as CardData
		spec["payment_preview"] = DruidTurnRules.payment_preview(controller.current_unit, cost, excluded)
		spec["can_pay_resonance"] = controller.current_unit.can_pay_mana_excluding_card(cost, excluded)
	_preplay_card = card
	_preplay_play_mode = play_mode
	_preplay_extra_context = extra_context.duplicate()
	_preplay_targets.clear()
	_preplay_panel.show_configuration(spec)


func _show_posttarget_configuration(card: CardData, play_mode: int, extra_context: Dictionary, targets: Array) -> void:
	var context := _build_card_choice_context(card, play_mode, extra_context)
	var spec := card.get_posttarget_configuration(context, targets)
	_preplay_card = card
	_preplay_play_mode = play_mode
	_preplay_extra_context = extra_context.duplicate()
	_preplay_targets = targets.duplicate()
	_preplay_panel.show_configuration(spec)


func _on_preplay_configuration_confirmed(configuration: Dictionary) -> void:
	if _preplay_card == null:
		return
	var card := _preplay_card
	var play_mode := _preplay_play_mode
	var extra_context := _preplay_extra_context.duplicate()
	var targets := _preplay_targets.duplicate()
	extra_context.merge(configuration, true)
	if targets.is_empty():
		extra_context["preplay_configured"] = true
	else:
		extra_context["posttarget_configured"] = true
	_preplay_card = null
	_preplay_play_mode = CardEnums.CardPlayMode.NORMAL
	_preplay_extra_context.clear()
	_preplay_targets.clear()
	if not targets.is_empty():
		if _submit_card(controller.current_unit, card, targets, extra_context, play_mode):
			_clear_input()
			_hide_discard_popup()
		_refresh()
		return
	_continue_card_with_extra_context(card, play_mode, extra_context)


func _cancel_preplay_configuration() -> void:
	_preplay_card = null
	_preplay_extra_context.clear()
	if not _preplay_targets.is_empty():
		_clear_input()
		_schedule_refresh()
	_preplay_targets.clear()


func _create_hand_card_choice_popup() -> void:
	_hand_card_choice_popup = PopupPanel.new()
	_hand_card_choice_popup.title = "选择手牌"
	_hand_card_choice_popup.exclusive = true
	_hand_card_choice_popup.popup_hide.connect(_on_hand_card_choice_popup_hidden)
	add_child(_hand_card_choice_popup)
	_hand_gallery = HAND_GALLERY.new()
	_hand_gallery.attach(_hand_card_choice_popup)


func _create_discard_popup() -> void:
	_discard_popup = PILE_BROWSER.new()
	add_child(_discard_popup)


func _create_draw_choice_popup() -> void:
	_draw_choice_popup = PopupPanel.new()
	_draw_choice_popup.title = "选择牌库牌"
	_draw_choice_popup.exclusive = true
	add_child(_draw_choice_popup)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	_draw_choice_popup.add_child(margin)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(300, 260)
	margin.add_child(scroll)

	_draw_choice_list = VBoxContainer.new()
	_draw_choice_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_draw_choice_list)


func _create_ordered_discard_choice_popup() -> void:
	_ordered_discard_popup = PopupPanel.new()
	_ordered_discard_popup.title = "选择弃牌堆牌"
	_ordered_discard_popup.exclusive = true
	add_child(_ordered_discard_popup)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	_ordered_discard_popup.add_child(margin)

	var root := VBoxContainer.new()
	root.custom_minimum_size = Vector2(340, 300)
	root.add_theme_constant_override("separation", 8)
	margin.add_child(root)

	_ordered_discard_selected_label = Label.new()
	_ordered_discard_selected_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_ordered_discard_selected_label)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(320, 220)
	root.add_child(scroll)

	_ordered_discard_list = VBoxContainer.new()
	_ordered_discard_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_ordered_discard_list)

	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 8)
	root.add_child(controls)

	var clear_button := Button.new()
	clear_button.text = "清空"
	clear_button.pressed.connect(_clear_ordered_discard_selection)
	controls.add_child(clear_button)

	var cancel_button := Button.new()
	cancel_button.text = "取消"
	cancel_button.pressed.connect(_cancel_ordered_discard_choice)
	controls.add_child(cancel_button)

	_ordered_discard_confirm_button = Button.new()
	_ordered_discard_confirm_button.text = "确认"
	_ordered_discard_confirm_button.pressed.connect(_confirm_ordered_discard_choice)
	controls.add_child(_ordered_discard_confirm_button)


func _create_ranger_blend_popup() -> void:
	_ranger_blend_popup = PopupPanel.new()
	_ranger_blend_popup.title = "选择元素"
	_ranger_blend_popup.exclusive = true
	_ranger_blend_popup.close_requested.connect(_cancel_ranger_recipe_choice)
	_ranger_blend_popup.popup_hide.connect(_on_ranger_blend_popup_hidden)
	add_child(_ranger_blend_popup)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	_ranger_blend_popup.add_child(margin)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(380, 360)
	margin.add_child(scroll)
	_ranger_blend_list = VBoxContainer.new()
	_ranger_blend_list.custom_minimum_size = Vector2(360, 0)
	_ranger_blend_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_ranger_blend_list)


func _show_ranger_card_recipe_popup(card: CardData, play_mode: int, context: Dictionary) -> void:
	_ranger_recipe_card = card
	_ranger_recipe_play_mode = play_mode
	_ranger_blend_popup.title = "%s：选择载荷" % card.card_name
	_clear_children(_ranger_blend_list)
	var title := Label.new()
	title.text = "%s：选择载荷" % card.card_name
	_ranger_blend_list.add_child(title)
	for option in card.get_ranger_recipe_options(context):
		var button := Button.new()
		button.text = str(option.get("label", "配方"))
		button.pressed.connect(_on_ranger_card_recipe_selected.bind(option))
		_ranger_blend_list.add_child(button)
	var cancel := Button.new()
	cancel.text = "取消"
	cancel.pressed.connect(_cancel_ranger_recipe_choice)
	_ranger_blend_list.add_child(cancel)
	_ranger_blend_popup.popup_centered()


func _cancel_ranger_recipe_choice() -> void:
	_ranger_recipe_card = null
	_ranger_recipe_play_mode = CardEnums.CardPlayMode.NORMAL
	_ranger_blend_popup.hide()
	_clear_input()
	_refresh()


func _on_ranger_blend_popup_hidden() -> void:
	if _ranger_recipe_card == null:
		return
	_ranger_recipe_card = null
	_ranger_recipe_play_mode = CardEnums.CardPlayMode.NORMAL
	_clear_input()
	_refresh()


func _on_ranger_card_recipe_selected(option: Dictionary) -> void:
	var card := _ranger_recipe_card
	var play_mode := _ranger_recipe_play_mode
	_ranger_recipe_card = null
	_ranger_recipe_play_mode = CardEnums.CardPlayMode.NORMAL
	_ranger_blend_popup.hide()
	if card == null:
		return
	_continue_card_with_extra_context(card, play_mode, option.duplicate(true))


func _show_ranger_enemy_hand_choice(target: BattleUnitState) -> void:
	if pending_card == null or target == null:
		return
	_ranger_enemy_hand_target = target
	_clear_children(_ranger_blend_list)
	var title := Label.new()
	title.text = "窃取预案：选择 %s 的一张手牌" % target.get_display_name()
	_ranger_blend_list.add_child(title)
	var effect := pending_card.effect as RangerStealPlanCardEffect
	var context := pending_extra_context.duplicate()
	context["controller"] = controller
	context["user"] = controller.current_unit
	context["card"] = pending_card
	var copyable := effect.get_copyable_enemy_cards(context, target)
	var dagger_mode := pending_equipment_slot != "paired"
	for enemy_card in target.hand:
		if enemy_card == null:
			continue
		var button := Button.new()
		button.text = enemy_card.card_name
		button.tooltip_text = _build_card_tooltip(enemy_card)
		button.disabled = dagger_mode and not copyable.has(enemy_card)
		button.pressed.connect(_on_ranger_enemy_hand_selected.bind(enemy_card))
		_ranger_blend_list.add_child(button)
	_ranger_blend_popup.popup_centered()


func _on_ranger_enemy_hand_selected(enemy_card: CardData) -> void:
	var target := _ranger_enemy_hand_target
	_ranger_enemy_hand_target = null
	_ranger_blend_popup.hide()
	if pending_card == null or target == null or enemy_card == null:
		return
	var play_context := pending_extra_context.duplicate()
	play_context["equipment_slot"] = pending_equipment_slot
	play_context["play_mode"] = pending_play_mode
	play_context["selected_enemy_card"] = enemy_card
	if _submit_card(controller.current_unit, pending_card, [target], play_context, pending_play_mode):
		_clear_input()
		_hide_discard_popup()
	_refresh()


func _show_draw_pile_choice(card: CardData, play_mode: int) -> void:
	var unit := controller.current_unit
	if unit == null or card == null:
		return
	if unit.draw_pile.is_empty():
		_show_action_hint("牌库为空，无法打出 %s。" % card.card_name)
		return

	_draw_choice_card = card
	_draw_choice_play_mode = play_mode
	_clear_children(_draw_choice_list)

	var title := Label.new()
	title.text = "%s：选择一张牌库牌置入弃牌堆" % card.card_name
	_draw_choice_list.add_child(title)

	for draw_card in unit.draw_pile:
		if draw_card == null:
			continue
		var button := Button.new()
		button.text = "%s | %s" % [draw_card.card_name, draw_card.get_card_type_label()]
		button.tooltip_text = _build_card_tooltip(draw_card)
		button.pressed.connect(_on_draw_pile_choice_pressed.bind(draw_card))
		_draw_choice_list.add_child(button)

	_draw_choice_popup.popup_centered()


func _show_ordered_discard_choice(card: CardData, play_mode: int, extra_context: Dictionary = {}) -> void:
	var unit := controller.current_unit
	if unit == null or card == null:
		return

	var context := extra_context.duplicate()
	context["controller"] = controller
	context["user"] = unit
	context["card"] = card
	context["equipment_slot"] = pending_equipment_slot
	context["play_mode"] = play_mode
	var choices := card.get_ordered_discard_choice_cards(context)
	_ordered_discard_card = card
	_ordered_discard_is_ranger_debt = false
	_ordered_discard_is_discard_activation = bool(extra_context.get("ranger_discard_activation", false))
	_ordered_discard_play_mode = play_mode
	_ordered_discard_extra_context = extra_context.duplicate()
	_ordered_discard_selected_cards.clear()
	_ordered_discard_max_count = card.get_ordered_discard_choice_max_count(context)
	_ordered_discard_min_count = card.get_ordered_discard_choice_min_count(context)
	_clear_children(_ordered_discard_list)

	var title := Label.new()
	title.text = card.get_ordered_discard_choice_prompt(context)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ordered_discard_list.add_child(title)

	if choices.is_empty():
		var empty_label := Label.new()
		empty_label.text = "无可选择牌。" if _ordered_discard_min_count > 0 else "无可选择牌，可以直接确认。"
		_ordered_discard_list.add_child(empty_label)
	else:
		for choice in choices:
			if choice == null:
				continue
			var button := Button.new()
			button.text = "%s | %s" % [choice.card_name, choice.get_card_type_label()]
			button.tooltip_text = _build_card_tooltip(choice)
			button.pressed.connect(_add_ordered_discard_choice.bind(choice))
			_ordered_discard_list.add_child(button)

	_refresh_ordered_discard_selected_label()
	_ordered_discard_popup.popup_centered()


func _show_ranger_discard_debt(unit: BattleUnitState) -> void:
	if unit == null or not unit.is_ranger():
		return
	_ordered_discard_card = null
	_ordered_discard_is_ranger_debt = true
	_ordered_discard_selected_cards.clear()
	_ordered_discard_max_count = mini(unit.ranger_state.discard_debt, unit.hand.size())
	_ordered_discard_min_count = _ordered_discard_max_count
	_clear_children(_ordered_discard_list)
	var title := Label.new()
	title.text = "支付弃牌债务：选择 %d 张手牌弃置" % _ordered_discard_max_count
	_ordered_discard_list.add_child(title)
	for choice in unit.hand:
		if choice == null:
			continue
		var button := Button.new()
		button.text = "%s | %s" % [choice.card_name, choice.get_card_type_label()]
		button.tooltip_text = _build_card_tooltip(choice)
		button.pressed.connect(_add_ordered_discard_choice.bind(choice))
		_ordered_discard_list.add_child(button)
	_refresh_ordered_discard_selected_label()
	_ordered_discard_popup.popup_centered()


func _show_ranger_pending_hand_discard(unit: BattleUnitState) -> void:
	if unit == null or not unit.is_ranger() or unit.hand.is_empty():
		return
	_ordered_discard_card = null
	_ordered_discard_is_ranger_debt = false
	_ordered_discard_is_discard_activation = false
	_ordered_discard_is_pending_ranger = true
	_ordered_discard_selected_cards.clear()
	_ordered_discard_max_count = mini(unit.ranger_state.pending_hand_discard_count, unit.hand.size())
	_ordered_discard_min_count = _ordered_discard_max_count
	_clear_children(_ordered_discard_list)
	var title := Label.new()
	title.text = "选择 %d 张手牌弃置" % _ordered_discard_max_count
	_ordered_discard_list.add_child(title)
	for choice in unit.hand:
		if choice == null:
			continue
		var button := Button.new()
		button.text = "%s | %s" % [choice.card_name, choice.get_card_type_label()]
		button.tooltip_text = _build_card_tooltip(choice)
		button.pressed.connect(_add_ordered_discard_choice.bind(choice))
		_ordered_discard_list.add_child(button)
	_refresh_ordered_discard_selected_label()
	_ordered_discard_popup.popup_centered()


func _add_ordered_discard_choice(card: CardData) -> void:
	if _actions_locked() or card == null:
		return
	if _ordered_discard_selected_cards.size() >= _ordered_discard_max_count:
		return
	if _ordered_discard_selected_cards.has(card):
		return

	_ordered_discard_selected_cards.append(card)
	_refresh_ordered_discard_selected_label()


func _clear_ordered_discard_selection() -> void:
	if _actions_locked():
		return

	_ordered_discard_selected_cards.clear()
	_refresh_ordered_discard_selected_label()


func _cancel_ordered_discard_choice() -> void:
	if _ordered_discard_is_pending_ranger:
		return
	_ordered_discard_card = null
	_ordered_discard_is_ranger_debt = false
	_ordered_discard_is_discard_activation = false
	_ordered_discard_is_pending_ranger = false
	_ordered_discard_play_mode = CardEnums.CardPlayMode.NORMAL
	_ordered_discard_extra_context.clear()
	_ordered_discard_selected_cards.clear()
	_ordered_discard_max_count = 0
	_ordered_discard_min_count = 0
	_ordered_discard_popup.hide()


func _refresh_ordered_discard_selected_label() -> void:
	if _ordered_discard_selected_label == null:
		return

	var names := PackedStringArray()
	for card in _ordered_discard_selected_cards:
		if card != null:
			names.append(card.card_name)

	var selected_text := "无"
	if not names.is_empty():
		selected_text = " -> ".join(names)
	_ordered_discard_selected_label.text = "已选 %d/%d：%s" % [
		_ordered_discard_selected_cards.size(),
		_ordered_discard_max_count,
		selected_text,
	]
	if _ordered_discard_confirm_button != null:
		_ordered_discard_confirm_button.disabled = _ordered_discard_selected_cards.size() < _ordered_discard_min_count


func _confirm_ordered_discard_choice() -> void:
	if _actions_locked():
		return
	if _ordered_discard_selected_cards.size() < _ordered_discard_min_count:
		return

	if _ordered_discard_is_ranger_debt:
		var unit := controller.current_unit
		var selected_cards := _ordered_discard_selected_cards.duplicate()
		_ordered_discard_is_ranger_debt = false
		_ordered_discard_selected_cards.clear()
		_ordered_discard_min_count = 0
		_ordered_discard_max_count = 0
		_ordered_discard_popup.hide()
		if unit != null and unit.is_ranger():
			for selected_card in selected_cards:
				unit.discard_card(selected_card, {
					"controller": controller,
					"source": unit,
					"reason": "ranger_discard_debt",
				})
			unit.ranger_state.discard_debt = 0
		controller.end_current_turn()
		_refresh()
		return
	if _ordered_discard_is_pending_ranger:
		var pending_unit := controller.current_unit
		var pending_cards := _ordered_discard_selected_cards.duplicate()
		_ordered_discard_is_pending_ranger = false
		_ordered_discard_selected_cards.clear()
		_ordered_discard_min_count = 0
		_ordered_discard_max_count = 0
		_ordered_discard_popup.hide()
		if pending_unit != null and pending_unit.is_ranger():
			for selected_card in pending_cards:
				pending_unit.discard_card(selected_card, {
					"controller": controller,
					"source": pending_unit,
					"reason": "ranger_pending_hand_discard",
				})
			pending_unit.ranger_state.pending_hand_discard_count = 0
		_refresh()
		return
	if _ordered_discard_is_discard_activation:
		var discard_action_card := _ordered_discard_card
		var discard_context := _ordered_discard_extra_context.duplicate()
		discard_context["ordered_discard_cards"] = _ordered_discard_selected_cards.duplicate()
		_ordered_discard_is_discard_activation = false
		_ordered_discard_card = null
		_ordered_discard_extra_context.clear()
		_ordered_discard_selected_cards.clear()
		_ordered_discard_min_count = 0
		_ordered_discard_max_count = 0
		_ordered_discard_popup.hide()
		controller.activate_discard_card(controller.current_unit, discard_action_card, discard_context)
		_refresh()
		return

	var card := _ordered_discard_card
	var play_mode := _ordered_discard_play_mode
	var extra_context := _ordered_discard_extra_context.duplicate()
	extra_context["ordered_discard_cards"] = _ordered_discard_selected_cards.duplicate()
	_ordered_discard_card = null
	_ordered_discard_play_mode = CardEnums.CardPlayMode.NORMAL
	_ordered_discard_extra_context.clear()
	_ordered_discard_selected_cards.clear()
	_ordered_discard_min_count = 0
	_ordered_discard_popup.hide()
	_continue_card_with_extra_context(card, play_mode, extra_context)


func _on_draw_pile_choice_pressed(draw_card: CardData) -> void:
	if _actions_locked():
		return

	var card := _draw_choice_card
	var play_mode := _draw_choice_play_mode
	_draw_choice_card = null
	_draw_choice_play_mode = CardEnums.CardPlayMode.NORMAL
	_draw_choice_popup.hide()
	if card == null or draw_card == null:
		return

	_continue_card_with_extra_context(card, play_mode, {"selected_draw_card": draw_card})


# 点击和拖动共享同一套前置选择顺序。返回回调而不打开弹窗，避免拖动中途抢占鼠标。
func _card_prompt(card: CardData, play_mode: int, extra_context: Dictionary, opening: bool) -> Callable:
	var unit := controller.current_unit
	if opening and play_mode == CardEnums.CardPlayMode.NORMAL and unit.is_druid():
		var variants := DruidTalentRules.choices(controller, unit, card)
		if not variants.is_empty():
			return _show_druid_variants.bind(card, variants)
	if _needs_card_choice(card, play_mode, extra_context):
		return _show_card_choice.bind(card, play_mode, extra_context)
	if _needs_preplay_configuration(card, play_mode, extra_context):
		return _show_preplay_configuration.bind(card, play_mode, extra_context)
	if opening:
		var recipe := {"controller": controller, "user": unit, "card": card, "play_mode": play_mode}
		if card.requires_ranger_recipe_choice(recipe):
			return _show_ranger_card_recipe_popup.bind(card, play_mode, recipe)
		if _needs_draw_pile_choice(card, play_mode):
			return _show_draw_pile_choice.bind(card, play_mode)
	var choice_context := _build_card_choice_context(card, play_mode, extra_context)
	if card.requires_curse_choice(choice_context) and not extra_context.has("selected_curse"):
		return _show_curse_choice.bind(card, play_mode, extra_context)
	if _needs_ordered_discard_choice(card, play_mode, extra_context):
		return _show_ordered_discard_choice.bind(card, play_mode, extra_context)
	if _needs_inventory_weapon_choice(card, play_mode, extra_context):
		return _show_inventory_weapon_choice.bind(card, play_mode, extra_context)
	# 计算射程时解析出的默认组件，不代表玩家已选择过武器。
	if card.requires_weapon_choice(choice_context) and _needs_weapon_choice(unit) \
			and str(extra_context.get("equipment_slot", pending_equipment_slot)).is_empty():
		return _show_weapon_choice.bind(InputMode.CARD_TARGET, card, play_mode, extra_context)
	if card.requires_enemy_intent_choice(choice_context) and not extra_context.has("enemy_intent_choice"):
		return _show_intent_choice.bind(card, play_mode, extra_context)
	return Callable()


func _continue_card_with_extra_context(card: CardData, play_mode: int, extra_context: Dictionary = {}, opening := false) -> void:
	if card == null:
		return
	var prompt := _card_prompt(card, play_mode, extra_context, opening)
	if prompt.is_valid():
		prompt.call()
		_refresh()
		return
	var choice_context := _build_card_choice_context(card, play_mode, extra_context)
	if card.requires_preplay_cell(choice_context) and not extra_context.has("selected_cell"):
		pending_card = card
		pending_play_mode = play_mode
		pending_extra_context = extra_context.duplicate()
		pending_extra_context["preplay_cell_pending"] = true
		pending_equipment_slot = str(choice_context.get("equipment_slot", ""))
		input_mode = InputMode.CARD_TARGET
		_show_action_hint("请先选择绊索的第一端点。" if card.effect is RangerWaitingPreyCardEffect else "请先选择第1个地格。")
		if card.effect is RangerWaitingPreyCardEffect and controller.get_active_trap_count(controller.current_unit) >= controller.get_trap_limit(controller.current_unit):
			_show_action_hint("超限：放置后爆炸")
		_refresh()
		return

	if _is_direct_card_target(card, play_mode, extra_context):
		_play_direct_card(card, play_mode, extra_context)
		_refresh()
		return

	pending_extra_context = extra_context.duplicate()
	pending_equipment_slot = str(choice_context.get("equipment_slot", ""))
	_begin_card_targeting(card, play_mode)
	_refresh()


func _build_card_choice_context(card: CardData, play_mode: int, extra_context: Dictionary = {}) -> Dictionary:
	var context := extra_context.duplicate()
	context["controller"] = controller
	context["user"] = controller.current_unit
	context["card"] = card
	context["play_mode"] = play_mode
	context["equipment_slot"] = card.resolve_equipment_slot({
		"controller": controller,
		"user": controller.current_unit,
		"card": card,
		"equipment_slot": str(extra_context.get("equipment_slot", pending_equipment_slot)),
	})
	if controller.current_unit != null:
		context["druid_orientation"] = context.get("druid_orientation", controller.current_unit.get_druid_card_orientation(card))
	return context


func _create_intent_choice_popup() -> void:
	_intent_choice_popup = PopupPanel.new()
	_intent_choice_popup.title = "选择敌人意图"
	_intent_choice_popup.exclusive = true
	_intent_choice_popup.popup_hide.connect(_on_intent_choice_popup_hidden)
	add_child(_intent_choice_popup)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	_intent_choice_popup.add_child(margin)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(420, 160)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(scroll)
	_intent_choice_list = VBoxContainer.new()
	_intent_choice_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_intent_choice_list)


func _show_intent_choice(card: CardData, play_mode: int, extra_context: Dictionary) -> void:
	_intent_choice_card = card
	_intent_choice_play_mode = play_mode
	_intent_choice_extra_context = extra_context.duplicate()
	_clear_children(_intent_choice_list)
	var context := _build_card_choice_context(card, play_mode, extra_context)
	var title := Label.new()
	title.text = card.get_enemy_intent_choice_prompt(context)
	_intent_choice_list.add_child(title)
	for choice in card.get_enemy_intent_choice_options(context):
		var button := Button.new()
		button.text = str(choice.get("label", "意图"))
		button.pressed.connect(_on_intent_choice_selected.bind(choice))
		_intent_choice_list.add_child(button)
	var cancel := Button.new()
	cancel.text = "取消"
	cancel.pressed.connect(_intent_choice_popup.hide)
	_intent_choice_list.add_child(cancel)
	_intent_choice_popup.popup_centered()


func _on_intent_choice_selected(choice: Dictionary) -> void:
	var card := _intent_choice_card
	var mode := _intent_choice_play_mode
	var context := _intent_choice_extra_context.duplicate()
	context["enemy_intent_choice"] = choice
	context["equipment_slot"] = str(_build_card_choice_context(card, mode, context).get("equipment_slot", ""))
	_intent_choice_card = null
	_intent_choice_extra_context.clear()
	_intent_choice_popup.hide()
	_continue_card_with_extra_context(card, mode, context)


func _on_intent_choice_popup_hidden() -> void:
	_intent_choice_card = null
	_intent_choice_play_mode = CardEnums.CardPlayMode.NORMAL
	_intent_choice_extra_context.clear()
	_clear_input()


func _create_curse_choice_popup() -> void:
	_curse_choice_popup = PopupPanel.new()
	_curse_choice_popup.title = "选择诅咒"
	_curse_choice_popup.theme = MenuTheme.create_theme(true)
	_curse_choice_popup.exclusive = true
	add_child(_curse_choice_popup)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	_curse_choice_popup.add_child(margin)
	_curse_choice_list = VBoxContainer.new()
	_curse_choice_list.custom_minimum_size = Vector2(340, 120)
	_curse_choice_list.add_theme_constant_override("separation", 6)
	margin.add_child(_curse_choice_list)


func _show_curse_choice(card: CardData, play_mode: int, extra_context: Dictionary) -> void:
	_curse_choice_card = card
	_curse_choice_play_mode = play_mode
	_curse_choice_extra_context = extra_context.duplicate()
	_clear_children(_curse_choice_list)
	var context := _build_card_choice_context(card, play_mode, extra_context)
	var title := Label.new()
	title.text = card.get_curse_choice_prompt(context)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_curse_choice_list.add_child(title)
	for curse in card.get_curse_choice_options(context):
		var button := Button.new()
		button.text = curse.get_summary()
		button.tooltip_text = RulesTextFormatter.format_curse(curse)
		button.pressed.connect(_on_curse_choice_selected.bind(curse))
		_curse_choice_list.add_child(button)
	_curse_choice_popup.popup_centered()


func _on_curse_choice_selected(curse: CurseInstance) -> void:
	var card := _curse_choice_card
	var play_mode := _curse_choice_play_mode
	var extra_context := _curse_choice_extra_context.duplicate()
	extra_context["selected_curse"] = curse
	_curse_choice_card = null
	_curse_choice_play_mode = CardEnums.CardPlayMode.NORMAL
	_curse_choice_extra_context.clear()
	_curse_choice_popup.hide()
	_continue_card_with_extra_context(card, play_mode, extra_context)


func _create_curse_popup() -> void:
	_curse_popup = PopupPanel.new()
	_curse_popup.title = "诅咒区"
	_curse_popup.theme = MenuTheme.create_theme(true)
	_curse_popup.exclusive = false
	add_child(_curse_popup)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	_curse_popup.add_child(margin)
	var stack := VBoxContainer.new()
	margin.add_child(stack)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(626, 400)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	stack.add_child(scroll)
	_curse_list = VBoxContainer.new()
	_curse_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_curse_list.add_theme_constant_override("separation", 10)
	scroll.add_child(_curse_list)
	var close := MenuTheme.button("返回战场", "", false)
	close.pressed.connect(_curse_popup.hide)
	stack.add_child(close)


func _create_manifest_popup() -> void:
	_manifest_popup = PopupPanel.new()
	_manifest_popup.title = "选择显化牌"
	_manifest_popup.exclusive = true
	add_child(_manifest_popup)
	_manifest_view = HAND_GALLERY.new()
	_manifest_view.attach(_manifest_popup)


func _refresh_manifest_popup() -> void:
	if _manifest_popup == null:
		return
	var unit := controller.current_unit
	var waiting := controller.phase == BattleController.Phase.BATTLE \
			and controller.turn_flow_state == BattleController.TurnFlowState.MANIFEST_PENDING \
			and unit != null and unit.faction == BattleUnitState.Faction.PLAYER
	if not waiting:
		_manifest_selected.clear()
		_manifest_popup.hide()
		return
	var eligible := unit.get_manifestable_hand_cards()
	for selected in _manifest_selected.duplicate():
		if not eligible.has(selected):
			_manifest_selected.erase(selected)
	var request := {"owner": unit, "max_count": 2, "prompt": "%s · 显化 0–2 张" % unit.get_display_name()}
	_manifest_view.display(request, eligible, _manifest_selected, _on_manifest_card_toggled)
	var confirm := MenuTheme.button("确认显化" if not _manifest_selected.is_empty() else "跳过显化", "", false)
	FolioTrim.emphasize(confirm)
	confirm.pressed.connect(_confirm_manifest_selection)
	_manifest_view.footer.add_child(confirm)
	_manifest_view.present()


func _on_manifest_card_toggled(enabled: bool, card: CardData) -> void:
	if enabled:
		if not _manifest_selected.has(card) and _manifest_selected.size() < 2:
			_manifest_selected.append(card)
	else:
		_manifest_selected.erase(card)
	_refresh_manifest_popup()


func _confirm_manifest_selection() -> void:
	var unit := controller.current_unit
	var selected: Array[CardData] = []
	selected.assign(_manifest_selected)
	if controller.submit_manifestation_selection(unit, selected):
		_manifest_selected.clear()
		_manifest_popup.hide()
		_refresh()


func _show_curse_popup() -> void:
	_refresh_curse_popup(true)
	_curse_popup.popup_centered()


func _refresh_curse_popup(force: bool = false) -> void:
	if _curse_popup == null or _curse_list == null or (not force and not _curse_popup.visible):
		return
	_clear_children(_curse_list)
	for unit in controller.units:
		if unit == null:
			continue
		var display_curses := _get_display_curses(unit)
		var distortion_fields := unit.get_active_distortion_fields()
		if display_curses.is_empty() and unit.curse_wave <= 0 and distortion_fields.is_empty():
			continue
		var heading := Label.new()
		heading.text = "%s · 诅咒区 %d" % [unit.get_display_name(), display_curses.size()]
		if unit.is_warlock_adventurer():
			heading.text += " · 咒波 %d" % unit.curse_wave
		heading.add_theme_font_size_override("font_size", 21)
		heading.add_theme_font_override("font", MenuTheme.titles())
		heading.add_theme_color_override("font_color", MenuTheme.ACCENT)
		_curse_list.add_child(heading)
		if display_curses.is_empty():
			var empty := Label.new()
			empty.text = "无常驻诅咒"
			_curse_list.add_child(empty)
		if not distortion_fields.is_empty():
			var mutation_summary := Label.new()
			mutation_summary.text = "畸变：%s" % unit.get_active_distortion_summary()
			mutation_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			mutation_summary.add_theme_color_override("font_color", Color("#d9a96e"))
			_curse_list.add_child(mutation_summary)
			for card in unit.distortion_state.manifested_cards:
				if card == null:
					continue
				var source_label := Label.new()
				source_label.text = "显化牌 · %s · %s" % [card.card_name, card.get_mutation_label()]
				source_label.modulate = Color(0.78, 0.72, 0.66)
				_curse_list.add_child(source_label)
		for curse in display_curses:
			if curse != null and curse.definition != null:
				_curse_list.add_child(InspectionLeaf.curse_entry(curse))
	if controller.current_unit != null and controller.current_unit.faction == BattleUnitState.Faction.PLAYER:
		var actions := controller.current_unit.get_curse_actions({"controller": controller, "phase": "action"})
		if not actions.is_empty():
			var action_title := Label.new()
			action_title.text = "诅咒行动"
			action_title.add_theme_font_size_override("font_size", 16)
			_curse_list.add_child(action_title)
			for action in actions:
				var curse := action.get("curse") as CurseInstance
				var action_id := str(action.get("id", ""))
				var button := Button.new()
				button.text = str(action.get("label", "诅咒行动"))
				button.disabled = controller.turn_flow_state != BattleController.TurnFlowState.ACTIVE or _actions_locked()
				button.pressed.connect(_on_curse_action_pressed.bind(curse, action_id, str(action.get("selection", "none"))))
				_curse_list.add_child(button)
		var distortion_actions := controller.current_unit.get_distortion_actions()
		if not distortion_actions.is_empty():
			var distortion_title := Label.new()
			distortion_title.text = "畸变行动"
			distortion_title.add_theme_font_size_override("font_size", 16)
			_curse_list.add_child(distortion_title)
			for action in distortion_actions:
				var distortion_button := Button.new()
				distortion_button.text = str(action.get("label", "畸变行动"))
				distortion_button.disabled = controller.turn_flow_state != BattleController.TurnFlowState.ACTIVE or _actions_locked()
				distortion_button.pressed.connect(_on_distortion_action_pressed.bind(str(action.get("id", ""))))
				_curse_list.add_child(distortion_button)

	if _curse_list.get_child_count() == 0:
		_curse_list.add_child(MenuTheme.label("当前没有生效的诅咒或畸变。", 17))


func _on_distortion_action_pressed(action_id: String) -> void:
	var unit := controller.current_unit
	if unit != null and controller.turn_flow_state == BattleController.TurnFlowState.ACTIVE:
		unit.activate_distortion_action(action_id)
	_refresh_curse_popup(true)


func _get_display_curses(unit: BattleUnitState) -> Array[CurseInstance]:
	var result: Array[CurseInstance] = []
	if unit == null:
		return result
	if unit.character_state != null:
		for curse in unit.character_state.curse_instances:
			if curse != null and curse.state != CurseInstance.State.INDUSTRY:
				result.append(curse)
	else:
		result.append_array(unit.curse_zone)
	return result


func _on_curse_action_pressed(curse: CurseInstance, action_id: String, selection: String) -> void:
	var unit := controller.current_unit
	if unit == null or curse == null:
		return
	match selection:
		"enemy":
			_pending_curse = curse
			_pending_curse_action_id = action_id
			input_mode = InputMode.CURSE_TARGET
			_curse_popup.hide()
			_show_action_hint("选择诅咒行动的敌方目标。")
		"cell":
			_pending_curse = curse
			_pending_curse_action_id = action_id
			input_mode = InputMode.CURSE_CELL
			_curse_popup.hide()
			_show_action_hint("选择诅咒行动的目标格。")
		"hand_disease":
			var diseases: Array[CardData] = []
			for card in unit.hand:
				if card != null and card.card_id == CardIds.CURSE_DISEASE:
					diseases.append(card)
			_show_curse_action_card_choices(curse, action_id, diseases)
		"hand":
			_show_curse_action_card_choices(curse, action_id, unit.hand)
		"discard":
			_show_curse_action_card_choices(curse, action_id, unit.discard_pile)
		_:
			controller.activate_curse_action(unit, curse, action_id)
			_refresh()


func _show_curse_action_card_choices(curse: CurseInstance, action_id: String, cards: Array[CardData]) -> void:
	_clear_children(_curse_list)
	var title := Label.new()
	title.text = "选择一张牌"
	_curse_list.add_child(title)
	for card in cards:
		var button := Button.new()
		button.text = card.card_name
		button.tooltip_text = _build_card_tooltip(card)
		button.pressed.connect(_on_curse_action_card_selected.bind(curse, action_id, card))
		_curse_list.add_child(button)


func _on_curse_action_card_selected(curse: CurseInstance, action_id: String, card: CardData) -> void:
	controller.activate_curse_action(controller.current_unit, curse, action_id, {"selected_card": card})
	_refresh_curse_popup(true)


func _resolve_pending_curse_action(context: Dictionary) -> void:
	if _pending_curse == null or _pending_curse_action_id.is_empty():
		_clear_input()
		return
	if controller.activate_curse_action(controller.current_unit, _pending_curse, _pending_curse_action_id, context):
		_clear_input()
	_refresh()


func _show_druid_variants(card: CardData, variants: Array[Dictionary]) -> void:
	_clear_children(_play_choice_list)
	var u := controller.current_unit
	var mode := CardEnums.CardPlayMode.NORMAL
	# 祭品可能很多，统一放进下拉列表，避免确认按钮被挤到屏幕外。
	if variants.size() > 1 and variants[1].has("burn_card"):
		var picker := OptionButton.new()
		picker.add_item("选择要放逐的法力牌")
		for index in range(1, variants.size()):
			var fuel: CardData = variants[index].burn_card
			picker.add_item("第%d张 %s（余%d法力）" % [u.mana_zone.find(fuel) + 1, fuel.card_name, u.druid_state.remaining(fuel)])
		_play_choice_list.add_child(picker)
		var burn := Button.new()
		burn.text = "焚林献祭 · 0 AP"
		burn.disabled = true
		picker.item_selected.connect(func(i: int): burn.disabled = i == 0 or not controller.can_play_variant(u, card, mode, variants[i]))
		burn.pressed.connect(func(): _choose_druid_variant(card, variants[picker.selected]))
		_play_choice_list.add_child(burn)
	for options in variants:
		if options.has("burn_card"):
			continue
		var button := Button.new()
		var ctx := _build_card_choice_context(card, mode, options)
		var label := card.get_display_name_for_context(ctx)
		button.text = "%s · %d AP" % [label, controller.get_card_ap_cost(u, card, ctx)]
		button.tooltip_text = card.get_description_for_context(ctx)
		button.disabled = not controller.can_play_variant(u, card, mode, options)
		button.pressed.connect(_choose_druid_variant.bind(card, options))
		_play_choice_list.add_child(button)
	_play_choice_popup.popup_centered()


func _choose_druid_variant(card: CardData, options: Dictionary) -> void:
	_play_choice_popup.hide()
	if not _actions_locked() and controller.can_play_variant(controller.current_unit, card, CardEnums.CardPlayMode.NORMAL, options):
		_continue_card_with_extra_context(card, CardEnums.CardPlayMode.NORMAL, options)


func _show_play_choice(card: CardData, play_modes: Array[int]) -> void:
	_play_choice_card = card
	_clear_children(_play_choice_list)

	var title := Label.new()
	title.text = card.card_name
	_play_choice_list.add_child(title)

	for play_mode in play_modes:
		var button := Button.new()
		button.text = _play_choice_button_text(card, play_mode)
		button.pressed.connect(_on_play_choice_pressed.bind(play_mode))
		_play_choice_list.add_child(button)
	_play_choice_popup.popup_centered()


func _play_choice_button_text(card: CardData, play_mode: int) -> String:
	match play_mode:
		CardEnums.CardPlayMode.NORMAL:
			var cost := controller.get_card_ap_cost(controller.current_unit, card)
			var hp := WarriorTalentRules.life_cost(controller.current_unit, cost)
			if hp > 0 and BattleTalentRules.has(controller.current_unit, "blood_throne"):
				return "血铸王座  ·  支付 %d AP 和 %d 生命" % [controller.current_unit.current_ap, hp]
			return "普通打出：%d AP" % cost
		CardEnums.CardPlayMode.COMBO:
			if RangerTalentRules.free_combo(controller.current_unit, card, play_mode):
				return "千机百变  ·  0 AP，免连击条件"
			return "连击打出：0 AP；%s" % card.get_special_condition_text(play_mode)
		_:
			return CardEnums.play_mode_label(play_mode)


func _on_play_choice_pressed(play_mode: int) -> void:
	if _actions_locked():
		return

	var card := _play_choice_card
	_play_choice_card = null
	_play_choice_popup.hide()
	if card != null:
		_select_card_with_mode(card, play_mode)


func _show_card_choice(card: CardData, play_mode: int, extra_context: Dictionary = {}) -> void:
	if card == null:
		return
	var context := _build_card_choice_context(card, play_mode, extra_context)
	var options := card.get_card_choice_options(context)
	if options.is_empty():
		_show_action_hint("%s 没有可用的效果选择。" % card.card_name)
		return
	_card_choice_card = card
	_card_choice_play_mode = play_mode
	_card_choice_extra_context = extra_context.duplicate()
	_clear_children(_card_choice_list)
	var title := Label.new()
	title.text = card.get_card_choice_prompt(context)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_choice_list.add_child(title)
	for option in options:
		var option_id := str(option.get("id", ""))
		if option_id.is_empty():
			continue
		var button := Button.new()
		var description := str(option.get("description", ""))
		button.text = str(option.get("label", option_id))
		if not description.is_empty():
			button.text += "\n%s" % description
		button.disabled = not bool(option.get("enabled", true))
		button.pressed.connect(_on_card_choice_selected.bind(option_id))
		_card_choice_list.add_child(button)
	var cancel := Button.new()
	cancel.text = "取消"
	cancel.pressed.connect(_cancel_card_choice)
	_card_choice_list.add_child(cancel)
	_card_choice_popup.popup_centered()


func _on_card_choice_selected(option_id: String) -> void:
	if _actions_locked() or _card_choice_card == null or option_id.is_empty():
		return
	var card := _card_choice_card
	var play_mode := _card_choice_play_mode
	var extra_context := _card_choice_extra_context.duplicate()
	var context := _build_card_choice_context(card, play_mode, extra_context)
	var enabled := false
	for option in card.get_card_choice_options(context):
		if str(option.get("id", "")) == option_id:
			enabled = bool(option.get("enabled", true))
			break
	if not enabled:
		return
	extra_context["card_choice"] = option_id
	_card_choice_card = null
	_card_choice_play_mode = CardEnums.CardPlayMode.NORMAL
	_card_choice_extra_context.clear()
	_card_choice_popup.hide()
	_continue_card_with_extra_context(card, play_mode, extra_context)


func _cancel_card_choice() -> void:
	_card_choice_card = null
	_card_choice_play_mode = CardEnums.CardPlayMode.NORMAL
	_card_choice_extra_context.clear()
	if _card_choice_popup != null:
		_card_choice_popup.hide()


func _on_card_choice_popup_hidden() -> void:
	if _card_choice_card != null:
		_card_choice_card = null
		_card_choice_play_mode = CardEnums.CardPlayMode.NORMAL
		_card_choice_extra_context.clear()


func _refresh_hand_card_choice_popup() -> void:
	if _hand_card_choice_popup == null or controller == null:
		return
	var runner := controller.resolution_runner
	if runner == null or not runner.has_pending_hand_card_choice():
		_hand_card_choice_selected.clear()
		_hand_card_choice_popup.hide()
		if _zone_card_picker != null:
			_zone_card_picker.hide()
		return
	var choice = runner.get_pending_hand_card_choice()
	if choice == null:
		return
	if choice.zones != PackedStringArray(["hand"]):
		_hand_card_choice_popup.hide()
		_zone_card_picker.show_choice(choice)
		return
	if _zone_card_picker != null:
		_zone_card_picker.hide()
	var live_cards: Array[CardData] = choice.get_live_cards()
	for selected in _hand_card_choice_selected.duplicate():
		if not live_cards.has(selected):
			_hand_card_choice_selected.erase(selected)
	_hand_gallery.display(choice, live_cards, _hand_card_choice_selected, _on_hand_card_choice_toggled)
	var confirm := Button.new()
	confirm.text = "确认"
	confirm.disabled = _hand_card_choice_selected.size() < int(choice.min_count)
	confirm.pressed.connect(_submit_hand_card_choice)
	FolioTrim.emphasize(confirm)
	_hand_gallery.footer.add_child(confirm)
	if int(choice.min_count) == 0:
		var skip := Button.new()
		skip.text = "跳过"
		skip.pressed.connect(_skip_hand_card_choice)
		_hand_gallery.footer.add_child(skip)
	_hand_gallery.present()


func _on_hand_card_choice_toggled(pressed: bool, card: CardData) -> void:
	if card == null:
		return
	if pressed:
		if not _hand_card_choice_selected.has(card):
			_hand_card_choice_selected.append(card)
	else:
		_hand_card_choice_selected.erase(card)
	_refresh_hand_card_choice_popup()


func _submit_hand_card_choice() -> void:
	if controller == null:
		return
	var selected: Array[CardData] = []
	selected.assign(_hand_card_choice_selected)
	if controller.resolution_runner.submit_hand_card_choice(selected):
		_hand_card_choice_selected.clear()
		_hand_card_choice_popup.hide()
		_refresh()


func _skip_hand_card_choice() -> void:
	_hand_card_choice_selected.clear()
	_submit_hand_card_choice()


func _on_zone_card_picker_submitted(selected: Array[CardData]) -> void:
	if controller == null:
		return
	controller.resolution_runner.submit_hand_card_choice(selected)
	_refresh_hand_card_choice_popup()
	_refresh()


func _on_zone_card_picker_cancelled() -> void:
	if controller != null:
		controller.resolution_runner.cancel_pending_hand_card_choice()
		_refresh()


func _on_zone_card_picker_zone_browsed(zone: String) -> void:
	if zone == "draw" and controller != null:
		var choice = controller.resolution_runner.get_pending_hand_card_choice()
		if choice != null:
			DruidGuidance.mark_viewed(choice)


func _on_hand_card_choice_popup_hidden() -> void:
	if controller != null and controller.resolution_runner.has_pending_hand_card_choice() and is_inside_tree():
		call_deferred("_refresh_hand_card_choice_popup")


func _refresh_unit_target_choice_popup() -> void:
	if _unit_target_picker == null or controller == null:
		return
	var runner := controller.resolution_runner
	_unit_target_picker.show_choice(runner.get_pending_unit_target_choice() if runner != null else null)


func _submit_unit_target_choice(target: Variant = null) -> void:
	if controller == null:
		return
	controller.resolution_runner.submit_unit_target_choice(target)
	# Always rebuild from the runner's live choice. Rejected stale buttons must
	# remain recoverable, while a synchronously requested successor stays open.
	_refresh()


func _cancel_unit_target_choice() -> void:
	if controller != null:
		controller.resolution_runner.cancel_pending_unit_target_choice()
		_refresh()


func _hide_discard_popup() -> void:
	if _discard_popup != null:
		_discard_popup.hide()


func _show_weapon_choice(next_mode: int, card: CardData = null, play_mode: int = CardEnums.CardPlayMode.NORMAL, extra_context: Dictionary = {}) -> void:
	if controller.current_unit == null:
		return

	_weapon_choice_next_mode = next_mode
	_weapon_choice_card = card
	_weapon_choice_play_mode = play_mode
	_weapon_choice_extra_context = extra_context.duplicate()
	_clear_children(_weapon_choice_list)

	var title := Label.new()
	title.text = "选择本次打击使用的武器"
	_weapon_choice_list.add_child(title)

	var options := controller.current_unit.get_attack_weapon_options()
	if options.size() == 1:
		_on_weapon_choice_pressed(str(options[0].get("slot", "")))
		return
	if options.is_empty():
		_show_action_hint("当前没有可用的武器模式。")
		return
	for option in options:
		var button := Button.new()
		button.text = str(option.get("label", "武器"))
		button.pressed.connect(_on_weapon_choice_pressed.bind(str(option.get("slot", ""))))
		_weapon_choice_list.add_child(button)

	_weapon_choice_popup.popup_centered()


func _show_inventory_weapon_choice(
	card: CardData,
	play_mode: int,
	extra_context: Dictionary = {}
) -> void:
	if controller.current_unit == null or card == null:
		return
	var context := _build_card_choice_context(card, play_mode, extra_context)
	var options := card.get_inventory_weapon_choices(context)
	if options.is_empty():
		_show_action_hint("背包中没有可供此牌切换的武器。")
		return
	if options.size() == 1:
		_on_inventory_weapon_choice_pressed(options[0], card, play_mode, extra_context)
		return

	_clear_children(_weapon_choice_list)
	var title := Label.new()
	title.text = card.get_inventory_weapon_choice_prompt(context)
	_weapon_choice_list.add_child(title)
	for equipment in options:
		if equipment == null:
			continue
		var button := Button.new()
		button.text = "%s | 基础伤害 %d | 范围 %d" % [
			equipment.item_name,
			equipment.base_damage,
			equipment.attack_range,
		]
		button.pressed.connect(_on_inventory_weapon_choice_pressed.bind(
			equipment,
			card,
			play_mode,
			extra_context
		))
		_weapon_choice_list.add_child(button)
	_weapon_choice_popup.popup_centered()


func _on_inventory_weapon_choice_pressed(
	equipment: EquipmentData,
	card: CardData,
	play_mode: int,
	extra_context: Dictionary
) -> void:
	if _actions_locked() or equipment == null or card == null:
		return
	var context := extra_context.duplicate()
	context["selected_inventory_weapon"] = equipment
	_weapon_choice_popup.hide()
	_continue_card_with_extra_context(card, play_mode, context)


func _on_weapon_choice_pressed(slot: String) -> void:
	if _actions_locked():
		return
	if controller.current_unit == null:
		return
	var valid_slot := false
	for option in controller.current_unit.get_attack_weapon_options():
		if str(option.get("slot", "")) == slot:
			valid_slot = true
			break
	if not valid_slot:
		_show_action_hint("该武器模式当前不可用。")
		return

	var next_mode := _weapon_choice_next_mode
	var card := _weapon_choice_card
	var play_mode := _weapon_choice_play_mode
	var context := _weapon_choice_extra_context.duplicate()
	context["equipment_slot"] = slot
	pending_equipment_slot = slot
	_weapon_choice_next_mode = InputMode.NONE
	_weapon_choice_card = null
	_weapon_choice_play_mode = CardEnums.CardPlayMode.NORMAL
	_weapon_choice_extra_context.clear()
	_weapon_choice_popup.hide()
	input_mode = next_mode
	if input_mode == InputMode.BASIC_ATTACK_TARGET:
		_show_action_hint("请选择普通攻击目标。")
	elif input_mode == InputMode.CARD_TARGET and card != null:
		_continue_card_with_extra_context(card, play_mode, context)
	_refresh()
