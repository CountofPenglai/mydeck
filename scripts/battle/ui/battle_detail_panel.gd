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
var _enemy_identity: BattleUnitState
var _clear_serial := 0
var _pointer_inside := false
var _card_grace_until := 0

@onready var art_rect: TextureRect = %DetailArt
@onready var title_label: Label = %DetailTitle
@onready var subtitle_label: Label = %DetailSubtitle
@onready var body_label: RichTextLabel = %DetailBody
@onready var close_button: Button = %DetailCloseButton
@onready var resolution_rules_button: Button = %ResolutionRulesButton


func _ready() -> void:
	custom_minimum_size.x = BattleTheme.DETAIL_WIDTH
	size.x = BattleTheme.DETAIL_WIDTH
	theme = BattleTheme.create()
	add_theme_stylebox_override("panel", BattleTheme.inspection_background())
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
	var body := "点击移动卡进入选点，不立即移动或支付 AP。地图边界显示各档 AP 可达区域；悬停落点查看实际路线与费用，点击合法落点后结算。\n\n路线费用遵循地形、障碍与占格、进入后停止、飞行，以及当前敏捷、装备和状态修正。"
	if unit != null and controller != null:
		body += "\n\n当前 AP：%d\n每 AP 基础可移动距离：%d 格（实际落点以路径费用为准）" % [unit.current_ap,unit.get_move_distance_per_ap(controller.config)]
		body += "\n每回合首次普通移动抵扣 1 点移动距离（%s）。" % ("可用" if unit.first_step_available else "已用")
		var bonus := unit.get_next_move_distance_bonus({"controller":controller,"config":controller.config})
		if bonus > 0: body += "\n下次移动距离加值：%d" % bonus
	body += "\n\n" + ("当前可移动。若修正允许免费移动，0 AP 也可选择对应落点。" if reason.is_empty() else "不可用：" + reason)
	body += "\n\n右键 / F1：固定查看。Esc：按当前操作顺序关闭详情或取消选点。查看不消耗移动增益或 AP。"
	_show_preview({"kind":"movement", "identity":unit,"title":"移动", "subtitle":"基础操作 · 选择落点后支付实际 AP", "art":MovementActionCard.ART, "body":body,"available":reason.is_empty()})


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
	if unit != null:
		var runtime := unit.get_equipment_runtime_summary({"unit": unit})
		if not runtime.is_empty():
			body += "\n\n战斗状态：" + runtime
	_show_preview({
		"kind": "equipment",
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
	var body := "生命 %d/%d\n护甲 %d · AP %d\n力量 %d · 敏捷 %d · 智力 %d" % [
		unit.get_current_health(), unit.get_max_health(), unit.get_armor_stacks(), unit.current_ap,
		unit.get_strength(), unit.get_agility(), unit.get_intelligence(),
	]
	if unit is DruidGuardian:
		body = "生命 %d/%d  ·  护甲 %d\n友方召唤单位，初始具有【根系】。\n【护卫】每轮限一次，代替相邻友军承受一次敌方单体武器打击。" % [unit.get_current_health(), unit.get_max_health(), unit.get_armor_stacks()]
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
	return body_label.text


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
	enemy_content.visible = is_enemy
	body_label.visible = not is_enemy
	if is_enemy:
		var same := _enemy_identity == unit
		var scroll := $Margin/Stack/Scroll as ScrollContainer
		var previous := scroll.scroll_vertical if same else 0
		var view := EnemyInspectionModel.build(unit, unit.battle_controller)
		enemy_content.configure(view, same)
		model.body = view.plain_text
		model.title = view.title
		model.art = view.portrait
		model.subtitle = unit.enemy_state.enemy_data.get_rank_label()
		_enemy_identity = unit
		scroll.set_deferred("scroll_vertical", previous)
	else:
		_enemy_identity = null
	card_content.visible = is_card
	$Margin.visible = not is_card
	# Card content owns its translucent background; an opaque parent would mask it.
	if is_card:
		add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	else:
		add_theme_stylebox_override("panel", BattleTheme.inspection_background())
	title_label.text = str(model.get("title", "详情"))
	subtitle_label.text = str(model.get("subtitle", ""))
	art_rect.texture = model.get("art") as Texture2D
	art_rect.visible = art_rect.texture != null
	var rules := str(model.get("resolution_rules", "")).strip_edges()
	var rules_expanded := bool(model.get("rules_expanded", false))
	resolution_rules_button.visible = not rules.is_empty()
	resolution_rules_button.text = "收起详细裁定" if rules_expanded else "详细裁定"
	resolution_rules_button.tooltip_text = resolution_rules_button.text
	body_label.text = str(model.get("body", ""))
	if rules_expanded:
		body_label.text += "\n\n详细裁定\n" + rules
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
	return null
