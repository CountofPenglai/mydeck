extends PanelContainer
class_name BattleDetailPanel

# 展示悬浮或锁定对象的详情；意图部分只读取已制定计划，不触发选牌、选目标或失败判定。
signal lock_changed(locked: bool)

var _preview_model: Dictionary = {}
var _locked_model: Dictionary = {}
var _showing_locked := false
const CARD_CONTENT := preload("res://scripts/battle/ui/card_inspection_content.gd")
var card_content := CARD_CONTENT.new()
var enemy_content := preload("res://scripts/battle/ui/enemy_inspection_content.gd").new()
var _equipment_page := EquipmentInspection.new()
var _leaf := InspectionLeaf.new()
var _enemy_identity: BattleUnitState
var _clear_serial := 0
var _pointer_inside := false
var _card_grace_until := 0

@onready var art_rect: TextureRect = %DetailArt
@onready var title_label: Label = %DetailTitle
@onready var subtitle_label: Label = %DetailSubtitle
@onready var close_button: Button = %DetailCloseButton
@onready var resolution_rules_button: Button = %ResolutionRulesButton


func _ready() -> void:
	custom_minimum_size.x = BattleTheme.DETAIL_WIDTH
	size.x = BattleTheme.DETAIL_WIDTH
	theme = BattleTheme.create()
	title_label.add_theme_font_override("font", MenuTheme.titles())
	title_label.add_theme_font_size_override("font_size", 23)
	title_label.add_theme_constant_override("line_spacing", 1)
	title_label.max_lines_visible = 2
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	subtitle_label.add_theme_font_override("font", InspectionLeaf.reading(500))
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	add_child(_leaf)
	move_child(_leaf, 0)
	add_child(_equipment_page)
	_equipment_page.hide()
	_equipment_page.close.show()
	_equipment_page.close.pressed.connect(dismiss)
	InspectionLeaf.small_button(close_button)
	title_label.add_theme_color_override("font_color", InspectionLeaf.TITLE)
	subtitle_label.add_theme_color_override("font_color", Color("add0bc"))
	subtitle_label.add_theme_font_size_override("font_size", 15)
	art_rect.custom_minimum_size = Vector2(86, 86)
	art_rect.size_flags_vertical = SIZE_SHRINK_CENTER
	art_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art_rect.draw.connect(func() -> void:
		var frame := Rect2(Vector2.ZERO, art_rect.size)
		art_rect.draw_rect(frame.grow(2), InspectionLeaf.BRASS, false, 1)
		art_rect.draw_rect(frame, InspectionLeaf.TITLE, false, 1)
	)
	var header := $Margin/Stack/Header as HBoxContainer
	header.custom_minimum_size.y = 82
	$Margin/Stack/Header/TitleStack.alignment = BoxContainer.ALIGNMENT_CENTER
	$Margin.add_theme_constant_override("margin_left", InspectionLeaf.MARGIN)
	$Margin.add_theme_constant_override("margin_right", InspectionLeaf.MARGIN + 2 - InspectionLeaf.BAR)
	header.add_theme_constant_override("separation", 9)
	# 页眉的右边线与正文对齐，不占下方滚动条的位置。
	header.add_spacer(false).size_flags_horizontal = Control.SIZE_SHRINK_END
	close_button.custom_minimum_size = Vector2(31, 29)
	$Margin/Stack/Divider.hide()
	$Margin/Stack.add_theme_constant_override("separation", 26)
	InspectionLeaf.scrollbar($Margin/Stack/Scroll)
	header.resized.connect(func() -> void: _leaf.divide(header.size.y + 27))
	_leaf.divide(109)
	close_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	close_button.size_flags_horizontal = SIZE_SHRINK_CENTER
	close_button.pressed.connect(dismiss)
	add_child(card_content)
	$Margin/Stack/Scroll.add_child(enemy_content)
	enemy_content.visible = false
	card_content.attach_rules_button(resolution_rules_button)
	card_content.pin_requested.connect(_toggle_pin)
	card_content.close_requested.connect(dismiss)
	card_content.face_requested.connect(_toggle_card_face)
	resolution_rules_button.pressed.connect(toggle_resolution_rules)
	visible = false


func preview_card(card: CardData, context: Dictionary = {}) -> void:
	if card == null:
		clear_preview()
		return
	_show_preview({
		"kind": "card",
		"context": context.duplicate(),
		"source_context": context.duplicate(),
		"identity": card,
		"title": card.get_display_name_for_context(context),
		"subtitle": card.get_druid_orientation_label(context) if card.is_druid_dual_card else "卡牌",
		"art": card.artwork,
		"body": RulesTextFormatter.format_card(card, context),
		"resolution_rules": card.get_resolution_rules_for_context(context),
		"rules_expanded": false,
	})


func preview_movement(unit: BattleUnitState, controller: BattleController) -> void:
	var interactive := controller != null and unit != null and controller.current_unit == unit \
		and unit.faction == BattleUnitState.Faction.PLAYER and controller.phase == BattleController.Phase.BATTLE \
		and controller.turn_flow_state == BattleController.TurnFlowState.ACTIVE and not controller.is_resolving_actions()
	var reason := MovementActionCard.unavailable_reason(unit, controller, interactive)
	var facts := "选择落点"
	var body := "可分段移动。每格消耗 1，毒沼 2。"
	if unit != null and controller != null:
		var speed := unit.get_move_distance(controller.config)
		facts = "剩余移动 %d　·　每回合 %d" % [unit.remaining_movement(controller.config), speed]
		if unit.wind_movement > 0:
			body += "\n本回合已获得顺风移动 +1，疾跑不重复增加。"
		if unit.dash_distance > 0:
			body += "\n本回合已疾跑，额外获得 %d 点移动距离。" % unit.dash_distance
		else:
			body += "\n疾跑　%d AP 换 %d 点，每回合一次。" % [unit.dash_cost(controller.config), unit.dash_gain(controller.config)]
		var bonus := unit.get_next_move_distance_bonus({"controller":controller,"config":controller.config})
		if bonus > 0:
			body += "\n下次移动距离 +%d 格。" % bonus
	body += "\n地形　步入泥坑、登高各多消耗 1。连续走土格只在首次进入时加收。飞行不加收。"
	var dash := MovementActionCard.offers_dash(unit, controller)
	if dash:
		facts = "%d AP　·　移动距离 +%d" % [unit.dash_cost(controller.config), unit.dash_gain(controller.config)]
		body = "点击立即付费，随后选择落点。取消选格会保留本回合增加的移动距离。"
	if not reason.is_empty():
		body += "\n" + reason
	_show_preview({"kind":"movement", "identity":unit,"title":"疾跑" if dash else "移动", "subtitle": "每回合一次" if dash else "消耗移动距离",
		"art":MovementActionCard.DASH_ART if dash else MovementActionCard.ART,
		"facts": facts, "body":body,"available":reason.is_empty()})


func refresh_movement_inspection(unit: BattleUnitState, controller: BattleController) -> void:
	var active := _locked_model if is_locked() else _preview_model
	if active.get("kind") != "movement": return
	if active.get("identity") != unit or controller == null or controller.phase != BattleController.Phase.BATTLE:
		dismiss()
		return
	var was_locked := is_locked()
	var previous_scroll := card_content.scroll.scroll_vertical
	_locked_model.clear()
	preview_movement(unit,controller)
	if was_locked: lock_current()
	card_content._restore_scroll.call_deferred(previous_scroll,card_content._serial)


func preview_equipment(equipment: EquipmentData, unit: BattleUnitState = null) -> void:
	if equipment == null:
		clear_preview()
		return
	var body := RulesTextFormatter.format_equipment(equipment)
	var runtime := ""
	if unit != null:
		runtime = unit.get_equipment_runtime_summary({"unit": unit})
		if not runtime.is_empty():
			body += "\n\n战斗状态：" + runtime
	_show_preview({
		"kind": "equipment",
		"runtime": runtime,
		"identity": equipment,
		"title": equipment.item_name,
		"subtitle": "%s · %s" % [equipment.get_rarity_label(), equipment.get_range_type_label()],
		"art": equipment.icon,
		"body": body,
	})


func preview_unit(unit: BattleUnitState) -> void:
	if unit == null:
		clear_preview()
		return
	var body := "生命 %d/%d\n护甲 %d/%d · AP %d\n力量 %d · 敏捷 %d · 智力 %d" % [
		unit.get_current_health(), unit.get_max_health(), unit.get_armor_stacks(), unit.get_armor_limit(), unit.current_ap,
		unit.get_strength(), unit.get_agility(), unit.get_intelligence(),
	]
	if unit.character_state != null and unit.battle_controller != null:
		body += "\n手牌 %d/%d" % [unit.hand.size(), unit.get_hand_limit(unit.battle_controller.config)]
	if unit is DruidGuardian:
		body = "生命 %d/%d  ·  护甲 %d\n%s" % [unit.get_current_health(), unit.get_max_health(), unit.get_armor_stacks(), EnemyInspectionContent.GUARDIAN_RULES]
	var subtitle := "友方单位" if unit.faction == BattleUnitState.Faction.PLAYER else "敌方单位"
	if unit.enemy_state != null and unit.enemy_state.enemy_data != null:
		var data := unit.enemy_state.enemy_data
		subtitle = data.get_rank_label()
		# 敌人正文由 _render 内的实时只读模型提供，不再先拼接旧版详情。
		body = ""
	_show_preview({
		"kind": "unit",
		"identity": unit,
		"title": unit.get_display_name(),
		"subtitle": subtitle,
		"art": _get_unit_portrait(unit),
		"body": body,
	})


func preview_object(object_state: BattleObjectState) -> void:
	if object_state == null:
		clear_preview()
		return
	_show_preview({
		"kind": "object",
		"identity": object_state,
		"title": object_state.get_display_name(),
		"subtitle": "战场对象",
		"art": null,
		"body": RulesTextFormatter.format_battle_object(object_state),
	})


func lock_current() -> void:
	if _preview_model.is_empty():
		return
	_locked_model = _preview_model.duplicate()
	lock_changed.emit(true)
	_render_locked()


func clear_preview() -> void:
	_preview_model.clear()
	if _locked_model.is_empty():
		visible = false
	else:
		_render_locked()


func clear_lock() -> void:
	_locked_model.clear()
	lock_changed.emit(false)
	if _preview_model.is_empty():
		visible = false
	else:
		_render_preview()


func is_locked() -> bool:
	return not _locked_model.is_empty()


func select_enemy_status(key: String) -> void:
	if locked_enemy() != null:
		enemy_content.select_status(key)
		$Margin/Stack/Scroll.scroll_vertical = 0


func locked_enemy() -> BattleUnitState:
	if _locked_model.get("kind") == "unit":
		var unit := _locked_model.identity as BattleUnitState
		if unit.faction == BattleUnitState.Faction.ENEMY:
			return unit
	return null


func inspect_card(card: CardData, context: Dictionary = {}) -> void:
	preview_card(card, context)
	lock_current()


func refresh_card_context(card: CardData, context: Dictionary) -> void:
	for model in [_locked_model, _preview_model]:
		if model.get("kind") == "card" and model.get("identity") == card:
			model["source_context"] = context.duplicate()
			var display_context := context.duplicate()
			if model.get("context", {}).has("inspection_orientation"):
				display_context["inspection_orientation"] = model.context.inspection_orientation
				display_context["druid_orientation"] = model.context.inspection_orientation
				display_context.erase("unavailable_reason")
				display_context["playable"] = true
				var controller := display_context.get("controller") as BattleController
				var user := display_context.get("user") as BattleUnitState
				display_context["effective_ap_cost"] = controller.get_card_ap_cost(user, card, display_context) if controller != null and user != null else card.get_ap_cost_for_context(display_context)
			model["context"] = display_context
			model["title"] = card.get_display_name_for_context(display_context)
			model["body"] = RulesTextFormatter.format_card(card, display_context)
			model["resolution_rules"] = card.get_resolution_rules_for_context(display_context)
	if not _locked_model.is_empty():
		_render_locked()
	elif not _preview_model.is_empty():
		_render_preview()


func _toggle_card_face() -> void:
	var model := _locked_model if is_locked() else _preview_model
	var card := model.get("identity") as CardData
	if card == null or not card.is_druid_dual_card:
		return
	var context: Dictionary = model.get("context", {}).duplicate()
	var source_context: Dictionary = model.get("source_context", {}).duplicate()
	if context.has("inspection_orientation"):
		context.erase("inspection_orientation")
		context.erase("druid_orientation")
		context.erase("effective_ap_cost")
	else:
		context["inspection_orientation"] = 1 - card._resolve_druid_orientation(context.get("user"), context)
	# Keep the two models in sync when they refer to the same card.
	for active in [_locked_model, _preview_model]:
		if active.get("identity") == card:
			active["context"] = context.duplicate()
			active["rules_expanded"] = false
	refresh_card_context(card, source_context)


func refresh_hand_inspection(unit: BattleUnitState, cards: Array[CardData], context_provider: Callable) -> void:
	var active := _locked_model if is_locked() else _preview_model
	if active.get("kind") != "card" or not active.get("context", {}).get("hand_inspection", false):
		return
	var card := active.get("identity") as CardData
	if active.get("context", {}).get("user") != unit or not cards.has(card):
		dismiss()
		return
	refresh_card_context(card, context_provider.call(card))


func dismiss() -> void:
	_clear_serial += 1
	_preview_model.clear()
	_locked_model.clear()
	_showing_locked = false
	_enemy_identity = null
	visible = false
	lock_changed.emit(false)


func request_clear_preview() -> void:
	_card_grace_until = Time.get_ticks_msec() + 250
	_clear_serial += 1
	var serial := _clear_serial
	await get_tree().create_timer(0.25).timeout
	if not is_inside_tree() or serial != _clear_serial:
		return
	if visible and get_global_rect().has_point(get_global_mouse_position()):
		return
	clear_preview()


func protects_card_reading() -> bool:
	var model := _locked_model if is_locked() else _preview_model
	return visible and model.get("kind") in ["card", "movement"] and (
		Time.get_ticks_msec() < _card_grace_until or get_global_rect().has_point(get_global_mouse_position()))


func _process(_delta: float) -> void:
	var inside := visible and get_global_rect().has_point(get_global_mouse_position())
	if inside and not _pointer_inside:
		_clear_serial += 1
	elif _pointer_inside and not inside and not is_locked():
		request_clear_preview()
	_pointer_inside = inside


func _toggle_pin() -> void:
	if is_locked():
		clear_lock()
	else:
		lock_current()


func get_display_title() -> String:
	return title_label.text


func get_display_body() -> String:
	var model := _locked_model if _showing_locked else _preview_model
	var body := str(model.get("body", ""))
	if model.get("rules_expanded", false):
		body += "\n\n详细裁定\n" + str(model.get("resolution_rules", "")).strip_edges()
	return body


func has_resolution_rules_toggle() -> bool:
	return resolution_rules_button.visible


func toggle_resolution_rules() -> void:
	var active_model := _locked_model if _showing_locked else _preview_model
	if active_model.is_empty() or str(active_model.get("resolution_rules", "")).strip_edges().is_empty():
		return
	active_model["rules_expanded"] = not bool(active_model.get("rules_expanded", false))
	_render(active_model)


func _show_preview(model: Dictionary) -> void:
	_clear_serial += 1
	_preview_model = model
	if _locked_model.is_empty():
		_render_preview()


func _render_preview() -> void:
	_showing_locked = false
	_render(_preview_model)


func _render_locked() -> void:
	_showing_locked = true
	_render(_locked_model)


func _render(model: Dictionary) -> void:
	if model.is_empty():
		visible = false
		return
	visible = true
	var is_card: bool = model.get("kind") in ["card", "movement"]
	var unit := model.get("identity") as BattleUnitState
	var is_enemy: bool = model.get("kind") == "unit" and unit != null and unit.enemy_state != null
	var is_unit: bool = model.get("kind") == "unit"
	var is_object: bool = model.get("kind") == "object"
	enemy_content.visible = is_unit or is_object
	if is_enemy:
		var same := _enemy_identity == unit
		var scroll := $Margin/Stack/Scroll as ScrollContainer
		if not same:
			scroll.scroll_vertical = 0
		var view := EnemyInspectionModel.build(unit, unit.battle_controller)
		enemy_content.configure(view, same)
		model.body = view.plain_text
		model.title = view.title
		model.art = view.portrait
		model.subtitle = unit.enemy_state.enemy_data.get_rank_label()
		_enemy_identity = unit
	else:
		_enemy_identity = null
		if is_unit:
			enemy_content.configure_ally(unit)
		elif is_object:
			enemy_content.configure_object(model.body)
	card_content.visible = is_card
	var gear: bool = model.get("kind") == "equipment"
	_equipment_page.visible = gear
	if gear:
		_equipment_page.configure(model.identity, {}, model.runtime)
	$Margin.visible = not is_card and not gear
	_leaf.visible = $Margin.visible
	title_label.text = str(model.get("title", "详情"))
	subtitle_label.text = str(model.get("subtitle", ""))
	art_rect.texture = model.get("art") as Texture2D
	art_rect.visible = art_rect.texture != null
	title_label.add_theme_font_size_override("font_size", 20 if title_label.text.length() > 5 else 23)
	title_label.tooltip_text = title_label.text if title_label.text.length() > 10 else ""
	if not is_enemy and not is_card and not gear:
		$Margin/Stack/Scroll.scroll_vertical = 0
	var rules := str(model.get("resolution_rules", "")).strip_edges()
	var rules_expanded := bool(model.get("rules_expanded", false))
	resolution_rules_button.visible = not rules.is_empty()
	resolution_rules_button.text = "收起详细裁定" if rules_expanded else "详细裁定"
	resolution_rules_button.tooltip_text = resolution_rules_button.text
	if is_card:
		if model.get("kind") == "movement":
			card_content.configure_action(model)
		else:
			card_content.configure(model.identity, model.get("context", {}), rules_expanded)
		card_content.set_pinned(is_locked())


func refresh_unit_inspection(controller: BattleController) -> void:
	var active := _locked_model if is_locked() else _preview_model
	if visible and active.get("kind") == "unit" and active.get("identity") is BattleUnitState:
		var old := active.identity as BattleUnitState
		# 圣骸继承正在查看的首领详情，单位自身仍是独立的第二阶段实例。
		if controller != null and controller.cathedral != null and old.is_death_confirmed() and old.enemy_state != null and old.enemy_state.enemy_data.archetype_id == CathedralBattle.PALADIN:
			for u in controller.enemy_units:
				if u.unit_id == controller.cathedral.holder_id:
					active.identity = u
					break
		_render(active)


func _get_unit_portrait(unit: BattleUnitState) -> Texture2D:
	if unit.character_state != null and unit.character_state.character_data != null:
		return unit.character_state.character_data.portrait
	if unit.enemy_state != null and unit.enemy_state.enemy_data != null:
		return unit.enemy_state.enemy_data.portrait
	return unit.get_battle_texture()
