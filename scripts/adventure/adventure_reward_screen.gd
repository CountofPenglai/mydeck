extends Control
class_name AdventureRewardScreen

signal completed(battle_started: bool)
signal inventory_requested
signal save_requested

const CARD_FACE := preload("res://scripts/battle/ui/card_face.gd")
const CARD_DETAIL := preload("res://scripts/battle/ui/card_inspection_content.gd")
const EQUIPMENT_FACE := preload("res://scripts/adventure/equipment_card_face.gd")
const RESOURCE_LABELS := {"gold": "金币", "ritual_points": "仪式点", "camp_supplies": "扎营物资"}
const SPECIAL_KINDS := ["sealed_reliquary", "arcanist", "remains_curse"]
const CARD_SIZE := Vector2(180, 240)

var session: AdventureSessionService
var event_mode := false
var view := "overview"
var panel := PanelContainer.new()
var title := Label.new()
var hint := Label.new()
var body := HBoxContainer.new()
var feedback := Label.new()
var back_button := Button.new()
var continue_button := Button.new()
var save_button := Button.new()
var candidate_scroll: ScrollContainer
var candidate_grid: GridContainer
var detail: Control
var resource_buttons: Dictionary = {}
var candidate_buttons: Dictionary = {}
var receiver_buttons: Dictionary = {}
var _reward: Dictionary = {}
var _hero_filter := ""
var _selected: Dictionary = {}
var _equipment: EquipmentData
var _inverted := false
var _rules_expanded := false
var _rules_button: Button
var _equipment_rules: Label
var _equipment_title: Label
var _equipment_flip: Button
var _category_faces: Dictionary = {}


func _init() -> void:
	name = "AdventureRewardScreen"
	theme = BattleTheme.create()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dimmer := ColorRect.new()
	dimmer.color = Color(0.05, 0.07, 0.08, 0.9)
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dimmer)
	panel.add_theme_stylebox_override("panel", BattleTheme.panel(BattleTheme.SLATE, BattleTheme.EDGE))
	add_child(panel)
	var margin := MarginContainer.new()
	for edge in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 20)
	panel.add_child(margin)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 10)
	margin.add_child(stack)
	title.add_theme_font_size_override("font_size", 25)
	stack.add_child(title)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_color_override("font_color", BattleTheme.EDGE.lightened(0.3))
	stack.add_child(hint)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 20)
	stack.add_child(body)
	feedback.custom_minimum_size.y = 24
	feedback.add_theme_color_override("font_color", BattleTheme.SELECTED)
	feedback.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	stack.add_child(feedback)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	stack.add_child(footer)
	back_button.text = "返回奖励列表  [Esc]"
	back_button.pressed.connect(show_overview)
	footer.add_child(back_button)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)
	save_button.text = "保存并回到标题界面"
	save_button.pressed.connect(func() -> void: save_requested.emit())
	footer.add_child(save_button)
	continue_button.pressed.connect(_continue)
	footer.add_child(continue_button)
	for button in [back_button, save_button, continue_button]:
		button.custom_minimum_size.y = 38
	resized.connect(_layout)
	# Initial wrapping can temporarily grow a Container beyond the viewport.
	# Reapply its bounds after child minimum sizes settle, even without a resize.
	panel.minimum_size_changed.connect(_layout, CONNECT_DEFERRED)
	hide()


func open(service: AdventureSessionService, is_event: bool = false) -> void:
	session = service
	event_mode = is_event
	feedback.text = ""
	show()
	show_overview()
	_layout()


func _layout() -> void:
	panel.size = Vector2(minf(1120, size.x - 48), minf(800, size.y - 48))
	panel.position = (size - panel.size) / 2


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		if view != "overview":
			show_overview()
		get_viewport().set_input_as_handled()


func _reset(next_view: String) -> void:
	view = next_view
	_reward = session.get_pending_event_reward() if event_mode else session.get_pending_reward()
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()
	detail = null
	candidate_grid = null
	candidate_scroll = null
	candidate_buttons.clear()
	resource_buttons.clear()
	receiver_buttons.clear()
	_category_faces.clear()
	back_button.visible = view != "overview"
	continue_button.visible = view == "overview"


func show_overview() -> void:
	_reset("overview")
	title.text = str(_reward.get("title", "战斗胜利")) + " · 奖励"
	if str(_reward.get("reward_mode", "")) == "cards_only":
		title.text = "卡牌奖励"
	hint.text = str(_reward.get("instructions", "资源单击领取；卡牌与装备打开后选择。每次选择都会保存。"))
	var left_space := Control.new()
	left_space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(left_space)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = 700
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)
	var right_space := Control.new()
	right_space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right_space)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 10)
	scroll.add_child(rows)
	var bag := _overview_row(rows, "共享背包", "整理与装配  ›")
	bag.pressed.connect(func() -> void: inventory_requested.emit())
	if not event_mode:
		for item in _reward.get("consumables", []):
			var taken := bool(_reward.get("potion_taken", false))
			var button := _overview_row(rows, str(item.name), "已选择" if taken else "选择1件", taken)
			button.tooltip_text = str(item.description)
			button.pressed.connect(_take_potion.bind(str(item.id)))
		for key: String in RESOURCE_LABELS:
			var amount := int(_reward.get(key, 0))
			if amount <= 0:
				continue
			var claimed: bool = (_reward.get("claimed_resources", []) as Array).has(key)
			var button := _overview_row(rows, "%s  ×%d" % [RESOURCE_LABELS[key], amount], "已领取  ✓" if claimed else "单击领取", claimed)
			button.pressed.connect(_claim_resource.bind(key))
			resource_buttons[key] = button
	if event_mode and str(_reward.get("kind", "")) in SPECIAL_KINDS:
		_special_overview(rows)
	else:
		if event_mode:
			for hero_id in _reward.get("required_card_hero_ids", []):
				var done: bool = (_reward.get("claimed_cards", {}) as Dictionary).has(str(hero_id))
				var button := _overview_row(rows, "%s · 卡牌" % _hero_name(str(hero_id)), "已选择  ✓" if done else "选择 1 张  ›", done)
				button.pressed.connect(show_cards.bind(str(hero_id)))
		else:
			var card_left := _cards_left()
			if not (_reward.get("cards", []) as Array).is_empty():
				var button := _overview_row(rows, "卡牌奖励", "已完成  ✓" if card_left == 0 else "还可选 %d 张  ›" % card_left, card_left == 0)
				button.pressed.connect(show_cards.bind(""))
		if not (_reward.get("equipment", []) as Array).is_empty():
			var equipment_left := _equipment_left()
			var button := _overview_row(rows, "装备奖励", "已完成  ✓" if equipment_left == 0 else "还可选 %d 件  ›" % equipment_left, equipment_left == 0)
			button.pressed.connect(show_equipment)
	if bool(_reward.get("gospel_offer", false)):
		var resolved := _gospel_resolved()
		var state := "已放弃" if bool(_reward.get("gospel_declined", false)) else "已接受  ✓"
		var button := _overview_row(rows, "首领诅咒 · 福音", state if resolved else "选择接收者  ›", resolved)
		button.pressed.connect(_show_special.bind("gospel"))
	if event_mode:
		continue_button.disabled = not _event_ready()
		continue_button.text = "确认并进入战斗" if bool(_reward.get("starts_battle", false)) else "继续冒险"
	else:
		continue_button.disabled = false
		continue_button.text = "放弃剩余奖励并继续" if _has_unclaimed() else "继续冒险"


func _overview_row(parent: Control, label: String, state: String, disabled: bool = false) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(680, 58)
	button.disabled = disabled
	parent.add_child(button)
	var row := HBoxContainer.new()
	button.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 18
	row.offset_right = -18
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var name_label := _label(label, 19)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)
	var state_label := _label(state, 16)
	state_label.add_theme_color_override("font_color", BattleTheme.EDGE if disabled else BattleTheme.SELECTED)
	row.add_child(state_label)
	button.modulate.a = 0.65 if disabled else 1.0
	return button


func show_cards(hero_id: String = "") -> void:
	_reset("cards")
	_hero_filter = hero_id
	title.text = "选择卡牌 · " + (_hero_name(hero_id) if not hero_id.is_empty() else "还可选 %d 张" % _cards_left())
	hint.text = "悬停查看详情 · 单击领取并返回列表 · 卡牌加入牌面下方标明角色的卡组"
	_build_candidates()
	var inspector := CARD_DETAIL.new()
	inspector.custom_minimum_size = Vector2(BattleTheme.DETAIL_WIDTH, 424)
	inspector.pin_button.hide()
	inspector.close_button.hide()
	inspector.face_requested.connect(_toggle_card_face)
	body.add_child(inspector)
	detail = inspector
	_rules_button = Button.new()
	inspector.add_child(_rules_button)
	inspector.attach_rules_button(_rules_button)
	_rules_button.pressed.connect(_toggle_rules)
	var first: Dictionary = {}
	for entry: Dictionary in _reward.get("cards", []):
		if not hero_id.is_empty() and str(entry.get("hero_id", "")) != hero_id:
			continue
		var card := CardRegistry.get_card(StringName(entry.get("card_id", "")))
		if card == null:
			continue
		var disabled := _card_unavailable(entry)
		var tile := _candidate_tile(entry, _hero_name(str(entry.get("hero_id", ""))), disabled)
		var face := CARD_FACE.new()
		face.set_face_size(CARD_SIZE, false)
		face.bind_card(card)
		tile.add_child(face)
		face.position = Vector2(4, 4)
		tile.pressed.connect(_claim_card.bind(entry))
		tile.mouse_entered.connect(_preview_card.bind(entry))
		tile.focus_entered.connect(_preview_card.bind(entry))
		if first.is_empty() and not disabled:
			first = entry
	if not first.is_empty():
		_preview_card(first)


func _build_candidates() -> void:
	candidate_scroll = ScrollContainer.new()
	candidate_scroll.name = "CandidateScroll"
	candidate_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	candidate_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	candidate_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(candidate_scroll)
	candidate_grid = GridContainer.new()
	candidate_grid.columns = 3
	candidate_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	candidate_grid.add_theme_constant_override("h_separation", 12)
	candidate_grid.add_theme_constant_override("v_separation", 18)
	candidate_scroll.add_child(candidate_grid)


func _candidate_tile(entry: Dictionary, subtitle: String, disabled: bool) -> Button:
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 6)
	candidate_grid.add_child(stack)
	var button := Button.new()
	button.custom_minimum_size = CARD_SIZE + Vector2(8, 8)
	button.disabled = disabled
	button.modulate.a = 0.5 if disabled else 1
	stack.add_child(button)
	var label := _label(("已选择 · " if disabled else "") + subtitle, 14)
	label.custom_minimum_size.x = CARD_SIZE.x + 8
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	stack.add_child(label)
	candidate_buttons[str(entry.get("id", ""))] = button
	return button


func _preview_card(entry: Dictionary) -> void:
	if view != "cards":
		return
	_selected = entry
	_inverted = false
	_rules_expanded = false
	_refresh_card_detail()


func _refresh_card_detail() -> void:
	var card := CardRegistry.get_card(StringName(_selected.get("card_id", "")))
	if card == null or not is_instance_valid(detail):
		return
	var context := {"druid_orientation": CardEnums.DruidOrientation.INVERTED if _inverted else CardEnums.DruidOrientation.UPRIGHT}
	if _inverted:
		context["inspection_orientation"] = CardEnums.DruidOrientation.INVERTED
	detail.configure(card, context, _rules_expanded)
	detail.face_button.text = "查看正位" if _inverted else "查看逆位"
	_rules_button.visible = not card.get_resolution_rules_for_context(context).strip_edges().is_empty()
	_rules_button.text = "收起详细裁定" if _rules_expanded else "详细裁定"


func _toggle_card_face() -> void:
	_inverted = not _inverted
	_refresh_card_detail()


func _toggle_rules() -> void:
	_rules_expanded = not _rules_expanded
	_refresh_card_detail()


func show_equipment() -> void:
	_reset("equipment")
	title.text = "选择装备 · 还可选 %d 件" % _equipment_left()
	hint.text = "单击装备查看效果，再在右侧选择接收者 · 装备放入背包"
	_build_candidates()
	_build_equipment_detail()
	var first: Dictionary = {}
	for entry: Dictionary in _reward.get("equipment", []):
		var equipment := _load_equipment(entry)
		if equipment == null:
			continue
		var unavailable := _equipment_unavailable(entry)
		var tile := _candidate_tile(entry, "选择接收者" if not unavailable else "奖励已锁定", unavailable)
		var face := EQUIPMENT_FACE.new()
		face.bind_equipment(equipment)
		tile.add_child(face)
		face.position = Vector2(4, 4)
		_category_faces[str(entry.get("id", ""))] = face
		tile.pressed.connect(_select_equipment.bind(entry))
		if first.is_empty() and not unavailable:
			first = entry
	if not first.is_empty():
		_select_equipment(first)


func _build_equipment_detail(action: String = "equipment") -> void:
	var inspector := PanelContainer.new()
	inspector.custom_minimum_size = Vector2(BattleTheme.DETAIL_WIDTH, 424)
	inspector.add_theme_stylebox_override("panel", BattleTheme.inspection_background())
	body.add_child(inspector)
	detail = inspector
	var margin := MarginContainer.new()
	for edge in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 24 if edge in ["left", "right"] else 16)
	inspector.add_child(margin)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 10)
	margin.add_child(stack)
	_equipment_title = _label("装备详情", 20, BattleTheme.INK)
	_equipment_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_equipment_title.max_lines_visible = 2
	_equipment_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	stack.add_child(_equipment_title)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y = 110
	stack.add_child(scroll)
	_equipment_rules = _label("", 16, BattleTheme.INK)
	_equipment_rules.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_equipment_rules.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_equipment_rules)
	_equipment_flip = Button.new()
	_equipment_flip.text = "查看另一面"
	_equipment_flip.pressed.connect(_toggle_equipment_face)
	stack.add_child(_equipment_flip)
	stack.add_child(_label("选择接收者", 16, BattleTheme.INK))
	_build_receivers(stack, action)


func _select_equipment(entry: Dictionary) -> void:
	_selected = entry
	_equipment = _load_equipment(entry)
	_inverted = false
	for key: String in _category_faces:
		_category_faces[key].set_highlighted(key == str(entry.get("id", "")))
	_refresh_equipment_detail()


func _refresh_equipment_detail() -> void:
	if _equipment == null:
		return
	var face := _equipment.get_face(1 if _inverted else 0)
	_equipment_title.text = face.item_name
	_equipment_rules.text = (face.item_name + "\n\n" if face.item_name.length() > 24 else "") + RulesTextFormatter.format_equipment(face)
	_equipment_flip.visible = _equipment.has_back_face()
	_equipment_flip.text = "查看正面" if _inverted else "查看另一面"


func _toggle_equipment_face() -> void:
	_inverted = not _inverted
	_refresh_equipment_detail()


func _build_receivers(parent: Control, action: String) -> void:
	for hero in session.current_run.party:
		if hero == null:
			continue
		var button := Button.new()
		button.custom_minimum_size.y = 44
		var uses_bag := action in ["equipment", "sealed_reliquary", "arcanist_pendant"]
		button.text = "%s · %s" % [hero.get_character_name(), "背包 %d/%d" % [hero.get_inventory_item_count(), hero.inventory_capacity] if uses_bag else "负荷 %d/%d" % [hero.get_curse_load(), hero.get_curse_load_limit()]]
		button.disabled = uses_bag and hero.get_inventory_item_count() >= hero.inventory_capacity
		button.pressed.connect(_claim_for_hero.bind(action, hero.adventure_character_id))
		parent.add_child(button)
		receiver_buttons[hero.adventure_character_id] = button


func _special_overview(rows: Control) -> void:
	match str(_reward.get("kind", "")):
		"sealed_reliquary":
			_overview_row(rows, "封印圣匣", "选择接收者  ›").pressed.connect(_show_special.bind("sealed_reliquary"))
		"arcanist":
			_overview_row(rows, "负荷上限 +2", "二选一 · 选择接收者  ›").pressed.connect(_show_special.bind("arcanist_load"))
			_overview_row(rows, "奥能坠饰", "二选一 · 选择接收者  ›").pressed.connect(_show_special.bind("arcanist_pendant"))
		"remains_curse":
			_overview_row(rows, "承受普通业", "选择接收者  ›").pressed.connect(_show_special.bind("remains_curse"))


func _show_special(action: String) -> void:
	_reset("recipient")
	var labels := {"gospel": "首领诅咒 · 福音", "sealed_reliquary": "封印圣匣", "arcanist_load": "负荷上限 +2", "arcanist_pendant": "奥能坠饰", "remains_curse": "承受普通业"}
	title.text = str(labels.get(action, "选择奖励"))
	hint.text = "选择一名冒险者接收奖励；返回列表可保留这次选择机会。"
	if action in ["sealed_reliquary", "arcanist_pendant"]:
		var equipment := load("res://resources/items/%s.tres" % ("sealed_reliquary" if action == "sealed_reliquary" else "arcane_pendant")) as EquipmentData
		var art_column := CenterContainer.new()
		art_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.add_child(art_column)
		var face := EQUIPMENT_FACE.new()
		face.bind_equipment(equipment)
		art_column.add_child(face)
		_build_equipment_detail(action)
		_equipment = equipment
		_inverted = false
		_refresh_equipment_detail()
		return
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(center)
	var stack := VBoxContainer.new()
	stack.custom_minimum_size.x = 600
	stack.add_theme_constant_override("separation", 16)
	center.add_child(stack)
	var description := str(_reward.get("instructions", ""))
	match action:
		"gospel": description = "获得深度 1「福音」之业。业不占负荷，成功打出后转为报。也可以放弃。"
		"arcanist_load": description = "所选冒险者在本次冒险中的负荷上限 +2。"

	var label := _label(description)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 600
	stack.add_child(label)
	_build_receivers(stack, action)
	if action == "gospel":
		var decline := Button.new()
		decline.text = "放弃福音"
		decline.pressed.connect(func() -> void:
			session.decline_gospel_reward()
			show_overview())
		stack.add_child(decline)


func _take_potion(id: String) -> void:
	if not session.claim_potion(id):
		feedback.text = "共享背包已满，请先整理。"
	show_overview()


func _claim_resource(key: String) -> void:
	if session.claim_reward_resource(key):
		feedback.text = "已领取%s。" % RESOURCE_LABELS[key]
	show_overview()


func _claim_card(entry: Dictionary) -> void:
	if _card_unavailable(entry):
		return
	if event_mode:
		_after_event_claim(session.claim_pending_event_reward("card", str(entry.get("hero_id", "")), str(entry.get("id", ""))))
	elif session.claim_reward_candidate(str(entry.get("id", ""))):
		feedback.text = "%s 已加入 %s 的卡组。" % [entry.get("name", "卡牌"), _hero_name(str(entry.get("hero_id", "")))]
		show_overview()


func _claim_for_hero(action: String, hero_id: String) -> void:
	if event_mode:
		_after_event_claim(session.claim_pending_event_reward(action, hero_id, str(_selected.get("id", ""))))
	elif action == "gospel":
		if session.claim_gospel_reward(hero_id):
			feedback.text = "%s 已接受福音。" % _hero_name(hero_id)
			show_overview()
	elif session.claim_reward_candidate(str(_selected.get("id", "")), hero_id):
		feedback.text = "装备已放入 %s 的背包。" % _hero_name(hero_id)
		show_overview()
	else:
		feedback.text = "无法领取，请检查接收者背包与剩余选择次数。"


func _after_event_claim(result: Dictionary) -> void:
	feedback.text = str(result.get("message", ""))
	if not bool(result.get("ok", false)):
		return
	if session.has_pending_event_reward():
		show_overview()
	else:
		hide()
		completed.emit(false)


func _continue() -> void:
	if view != "overview":
		return
	if event_mode:
		if not _event_ready():
			return
		var result := session.settle_pending_event_reward()
		if not bool(result.get("ok", false)):
			feedback.text = str(result.get("message", "请完成奖励选择。"))
			return
		hide()
		completed.emit(bool(result.get("battle", false)))
	else:
		session.settle_pending_reward()
		hide()
		completed.emit(false)


func _event_ready() -> bool:
	if str(_reward.get("kind", "")) in SPECIAL_KINDS:
		return false
	if int(_reward.get("required_equipment", 0)) > 0 and str(_reward.get("claimed_equipment", "")).is_empty():
		return false
	for hero_id in _reward.get("required_card_hero_ids", []):
		if not (_reward.get("claimed_cards", {}) as Dictionary).has(str(hero_id)):
			return false
	return true


func _cards_left() -> int:
	return maxi(0, int(_reward.get("max_cards", 0)) - (_reward.get("claimed_cards", []) as Array).size())


func _equipment_left() -> int:
	if event_mode:
		return 1 if str(_reward.get("claimed_equipment", "")).is_empty() else 0
	return maxi(0, int(_reward.get("max_equipment", 0)) - (_reward.get("claimed_equipment", []) as Array).size())


func _card_unavailable(entry: Dictionary) -> bool:
	if event_mode:
		return (_reward.get("claimed_cards", {}) as Dictionary).has(str(entry.get("hero_id", "")))
	return _cards_left() == 0 or (_reward.get("claimed_cards", []) as Array).has(str(entry.get("id", "")))


func _equipment_unavailable(entry: Dictionary) -> bool:
	return _equipment_left() == 0 or (not event_mode and (_reward.get("claimed_equipment", []) as Array).has(str(entry.get("id", ""))))


func _gospel_resolved() -> bool:
	return not str(_reward.get("gospel_receiver", "")).is_empty() or bool(_reward.get("gospel_declined", false))


func _has_unclaimed() -> bool:
	if not (_reward.get("consumables", []) as Array).is_empty() and not _reward.get("potion_taken", false):
		return true
	for key: String in RESOURCE_LABELS:
		if int(_reward.get(key, 0)) > 0 and not (_reward.get("claimed_resources", []) as Array).has(key):
			return true
	return _cards_left() > 0 or _equipment_left() > 0 or (bool(_reward.get("gospel_offer", false)) and not _gospel_resolved())


func _hero_name(hero_id: String) -> String:
	for hero in session.current_run.party:
		if hero != null and hero.adventure_character_id == hero_id:
			return hero.get_character_name()
	return "冒险者"


func _load_equipment(entry: Dictionary) -> EquipmentData:
	var path := str(entry.get("path", ""))
	return load(path) as EquipmentData if not path.is_empty() and ResourceLoader.exists(path) else null


func _label(text: String, font_size: int = 16, color: Color = BattleTheme.TEXT) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
