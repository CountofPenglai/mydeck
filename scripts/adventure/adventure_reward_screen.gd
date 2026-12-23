extends Control
class_name AdventureRewardScreen

signal completed(battle_started: bool)
signal inventory_requested
signal save_requested

const CARD_FACE := preload("res://scripts/battle/ui/card_face.gd")
const CARD_DETAIL := preload("res://scripts/battle/ui/card_inspection_content.gd")
const EQUIPMENT_FACE := preload("res://scripts/adventure/equipment_card_face.gd")
const SYMBOLS := {"金币":"gold", "扎营":"camp", "卡牌":"cards", "装备":"weapon", "诅咒":"curse", "背包":"bag"}
const RESOURCE_LABELS := {"gold": "金币", "camp_supplies": "扎营物资"}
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
var _equipment_rules: InspectionLeaf.Paragraph
var take_equipment: Button
var open_bag: Button
var _grid_size := CARD_SIZE
var _equipment_action := ""
var _category_faces: Dictionary = {}


func _init() -> void:
	name = "AdventureRewardScreen"
	theme = MenuTheme.create_theme(true)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dimmer := ColorRect.new()
	dimmer.color = Color("08161bd4")
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dimmer)
	FolioTrim.frame(panel, Color("121f23fc"))
	add_child(panel)
	var margin := MarginContainer.new()
	for edge in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 20)
	panel.add_child(margin)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 10)
	margin.add_child(stack)
	title.add_theme_font_size_override("font_size", 27)
	title.add_theme_font_override("font", MenuTheme.titles())
	title.add_theme_color_override("font_color", MenuTheme.ACCENT)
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
	FolioTrim.emphasize(continue_button)
	continue_button.pressed.connect(_continue)
	footer.add_child(continue_button)
	for button in [back_button, save_button, continue_button]:
		button.custom_minimum_size.y = 38
		button.pressed.connect(FolioMotion.cue.bind(&"click"))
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
	FolioMotion.reveal(panel)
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
	if next_view != view:
		FolioMotion.reveal(body, 0.12)
	view = next_view
	_reward = session.get_pending_event_reward() if event_mode else session.get_pending_reward()
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()
	detail = null
	take_equipment = null
	open_bag = null
	_equipment_action = ""
	_selected = {}
	_equipment = null
	candidate_grid = null
	candidate_scroll = null
	candidate_buttons.clear()
	resource_buttons.clear()
	receiver_buttons.clear()
	_category_faces.clear()
	back_button.visible = view != "overview"
	continue_button.visible = view == "overview"


func show_overview() -> void:
	if take_equipment != null and feedback.text.begins_with("共享背包"):
		feedback.text = ""
	_reset("overview")
	title.text = str(_reward.get("title", "战斗胜利")) + " · 奖励"
	if str(_reward.get("reward_mode", "")) == "cards_only":
		title.text = "卡牌奖励"
	hint.text = str(_reward.get("instructions", "点击领取，离开后放弃剩余奖励。"))
	var chapter := 1 if session.current_run == null else clampi(session.current_run.floor_index + 1, 1, 2)
	var plate := TextureRect.new()
	plate.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	plate.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	plate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var crop := AtlasTexture.new()
	crop.atlas = MenuTheme.PLATES[chapter]
	crop.region = Rect2(crop.atlas.get_size() * Vector2(0.55, 0.0), crop.atlas.get_size() * Vector2(0.45, 1.0))
	plate.texture = crop
	body.add_child(plate)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = 700
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 10)
	scroll.add_child(rows)
	var bag := _overview_row(rows, "共享背包", "整理与装配  ›")
	bag.pressed.connect(func() -> void: inventory_requested.emit())
	if not event_mode:
		if _reward.has("curse_id"):
			var curse := CurseCatalog.find(_reward.curse_id)
			var hero_id := str(_reward.curse_recipient)
			var state := "选择承受者  ›" if hero_id.is_empty() else _hero_name(hero_id) + " 已领取"
			_overview_row(rows, curse.display_name + "之业 · 诅咒", state, not hero_id.is_empty()).pressed.connect(_show_special.bind("battle_curse"))
		for item in _reward.get("consumables", []):
			var taken := bool(_reward.get("potion_taken", false))
			var button := _overview_row(rows, str(item.name), "已选择" if taken else ("选一件入包" if session.has_bag_space() else "共享背包已满"), taken or not session.has_bag_space())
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
	var symbol := "flask"
	for token in SYMBOLS:
		if label.contains(token):
			symbol = SYMBOLS[token]
			break
	row.add_child(FolioTrim.seal(symbol))
	var name_label := _label(label, 19)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)
	var state_label := _label(state, 16)
	state_label.add_theme_color_override("font_color", BattleTheme.EDGE if disabled else BattleTheme.SELECTED)
	row.add_child(state_label)
	button.modulate.a = 0.75 if disabled else 1.0
	button.pressed.connect(FolioMotion.cue.bind(&"click"))
	return button


func show_cards(hero_id: String = "") -> void:
	_reset("cards")
	_hero_filter = hero_id
	title.text = "选择卡牌 · " + (_hero_name(hero_id) if not hero_id.is_empty() else "还可选 %d 张" % _cards_left())
	hint.text = "点击卡牌，加入下方队员的卡组。"
	var count := 0
	for entry in _reward.get("cards", []):
		if hero_id.is_empty() or str(entry.get("hero_id", "")) == hero_id:
			count += 1
	_build_candidates(count)
	var inspector := CARD_DETAIL.new()
	inspector.custom_minimum_size = Vector2(BattleTheme.DETAIL_WIDTH, 424)
	inspector.enable_reading()
	body.add_child(inspector)
	detail = inspector
	var first: Dictionary = {}
	for entry: Dictionary in _reward.get("cards", []):
		if not hero_id.is_empty() and str(entry.get("hero_id", "")) != hero_id:
			continue
		var card := CardRegistry.get_card(StringName(entry.get("card_id", "")))
		if card == null:
			continue
		var disabled := _card_unavailable(entry)
		var tile := _candidate_tile(entry, _hero_name(str(entry.get("hero_id", ""))), disabled)
		var face := CARD_FACE.new(true)
		face.set_face_size(_grid_size, false)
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


func _build_candidates(count: int) -> void:
	_grid_size = Vector2(144,192) if view == "cards" and count > 3 else CARD_SIZE
	var tray := PanelContainer.new()
	tray.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	FolioTrim.frame(tray, Color("0e1a1fe6"), Color("605139"))
	body.add_child(tray)
	var scene := AdventureChapterArt.skyline(clampi(session.current_run.floor_index + 1, 1, 2))
	scene.modulate = Color(0.86, 0.84, 0.76, 0.15)
	tray.add_child(scene)
	candidate_scroll = ScrollContainer.new()
	candidate_scroll.name = "CandidateScroll"
	candidate_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tray.add_child(candidate_scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	candidate_scroll.add_child(center)
	candidate_grid = GridContainer.new()
	candidate_grid.columns = clampi(count, 1, 3)
	candidate_grid.add_theme_constant_override("h_separation", 26 if _grid_size == CARD_SIZE else 32)
	candidate_grid.add_theme_constant_override("v_separation", 8)
	center.add_child(candidate_grid)


func _candidate_tile(entry: Dictionary, subtitle: String, disabled: bool) -> Button:
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 3)
	candidate_grid.add_child(stack)
	var button := Button.new()
	button.custom_minimum_size = _grid_size + Vector2(8, 8)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.toggle_mode = true
	button.add_theme_stylebox_override("normal", MenuTheme.box(Color("0f191c"), Color("887047")))
	button.add_theme_stylebox_override("pressed", MenuTheme.box(Color("9e6936"), Color("ffe19c"), 2))
	button.add_theme_stylebox_override("hover_pressed", MenuTheme.box(Color("a57e41"), Color("fff1bb"), 2))
	button.disabled = disabled
	button.modulate.a = 0.5 if disabled else 1
	stack.add_child(button)
	var label := _label(("已选择 · " if disabled else "") + subtitle, 14)
	label.custom_minimum_size.x = _grid_size.x + 8
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	stack.add_child(label)
	candidate_buttons[str(entry.get("id", ""))] = button
	return button


func _preview_card(entry: Dictionary) -> void:
	if view != "cards" or entry == _selected:
		return
	_mark(entry)
	var card := CardRegistry.get_card(StringName(entry.card_id))
	if card != null:
		detail.read_card(card)


func _mark(entry: Dictionary) -> void:
	_selected = entry
	for key in candidate_buttons:
		var active: bool = key == str(entry.id)
		var button: Button = candidate_buttons[key]
		button.set_pressed_no_signal(active)
		var label := button.get_parent().get_child(1) as Label
		label.add_theme_color_override("font_color", MenuTheme.ACCENT if active else MenuTheme.INK)
		if view == "equipment" and not button.disabled:
			label.text = "◆  已选中" if active else "查看详情"


func show_equipment() -> void:
	_reset("equipment")
	title.text = "选择装备 · 还可选 %d 件" % _equipment_left()
	hint.text = "先选一件装备，领取后可随时穿戴。"
	_build_candidates(_reward.get("equipment", []).size())
	_build_equipment_detail()
	var first: Dictionary = {}
	for entry: Dictionary in _reward.get("equipment", []):
		var equipment := _load_equipment(entry)
		if equipment == null:
			continue
		var unavailable := _equipment_unavailable(entry)
		var tile := _candidate_tile(entry, "查看详情" if not unavailable else "已领取", unavailable)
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
	_equipment_action = action
	var inspector := EquipmentInspection.new()
	inspector.custom_minimum_size.y = 424
	body.add_child(inspector)
	detail = inspector
	_equipment_rules = inspector.rules
	inspector.footer.show()
	open_bag = MenuTheme.button("整理背包")
	open_bag.pressed.connect(func() -> void: inventory_requested.emit())
	inspector.footer.add_child(open_bag)
	take_equipment = MenuTheme.button("收入共享背包")
	take_equipment.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	FolioTrim.emphasize(take_equipment)
	take_equipment.pressed.connect(_take_equipment)
	inspector.footer.add_child(take_equipment)
	take_equipment.disabled = true


func resume_equipment() -> void:
	var action := _equipment_action
	var previous := str(_selected.get("id", ""))
	show()
	if action != "equipment":
		_show_special(action)
		return
	show_equipment()
	for entry: Dictionary in _reward.get("equipment", []):
		if entry.id == previous and not _equipment_unavailable(entry):
			_select_equipment(entry)
			break


func _select_equipment(entry: Dictionary) -> void:
	_mark(entry)
	_equipment = _load_equipment(entry)
	for key: String in _category_faces:
		_category_faces[key].set_highlighted(key == str(entry.get("id", "")))
	_refresh_equipment_detail()


func _refresh_equipment_detail() -> void:
	if _equipment == null:
		return
	detail.configure(_equipment)
	var exchange := bool(_reward.get("remains_delivery", false))
	var space := session.can_store_equipment_reward(exchange)
	take_equipment.disabled = not space or (_equipment_action == "equipment" and (_selected.is_empty() or _equipment_unavailable(_selected)))
	if exchange:
		take_equipment.text = "交还遗骨并领取"
		feedback.text = "装备用遗骨原来的格子。"
		return
	take_equipment.text = "收入共享背包" if space else "共享背包已满"
	feedback.text = session.bag_summary() + ("　·　请先整理出一个空位。" if not space else "")


func _take_equipment() -> void:
	if take_equipment == null or take_equipment.disabled or _equipment == null:
		return
	var id := str(_selected.get("id", ""))
	if event_mode:
		_after_event_claim(session.claim_pending_event_reward(_equipment_action, "", id))
	elif session.claim_reward_candidate(id):
		feedback.text = "「%s」已收入共享背包。" % _equipment.item_name
		show_overview()
	else:
		_refresh_equipment_detail()
		feedback.text = "领取失败，请检查共享背包和剩余选择次数。"


func _build_receivers(parent: Control, action: String) -> void:
	for hero in session.current_run.party:
		if hero == null:
			continue
		var button := MenuTheme.button("%s   ·   诅咒进度 %d" % [hero.get_character_name(), hero.curse_progress])
		button.custom_minimum_size.y = 72
		button.icon = MenuTheme.bust_for(hero)
		button.expand_icon = true
		button.clip_text = true
		button.pressed.connect(_claim_for_hero.bind(action, hero.adventure_character_id))
		parent.add_child(button)
		receiver_buttons[hero.adventure_character_id] = button


func _special_overview(rows: Control) -> void:
	match str(_reward.get("kind", "")):
		"sealed_reliquary":
			_overview_row(rows, "封印圣匣", "查看饰品  ›").pressed.connect(_show_special.bind("sealed_reliquary"))
		"arcanist":
			_overview_row(rows, "奥能坠饰", "查看饰品  ›").pressed.connect(_show_special.bind("arcanist_pendant"))
		"remains_curse":
			_overview_row(rows, "承受普通业", "选择承受者  ›").pressed.connect(_show_special.bind("remains_curse"))


func _show_special(action: String) -> void:
	_reset("recipient")
	var labels := {"sealed_reliquary": "封印圣匣", "arcanist_pendant": "奥能坠饰", "remains_curse": "承受普通业"}
	title.text = str(labels.get(action, "选择奖励"))
	hint.text = "选择一名冒险者承受诅咒。返回列表可稍后决定。"
	if action in ["sealed_reliquary", "arcanist_pendant"]:
		var equipment := load("res://resources/items/%s.tres" % ("sealed_reliquary" if action == "sealed_reliquary" else "arcane_pendant")) as EquipmentData
		title.text = equipment.item_name
		hint.text = "全队共享，可在背包中穿戴。"
		_build_candidates(1)
		var face := EQUIPMENT_FACE.new()
		face.bind_equipment(equipment)
		candidate_grid.add_child(face)
		_build_equipment_detail(action)
		_equipment = equipment
		_refresh_equipment_detail()
		return
	var papers := ScrollContainer.new()
	papers.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	papers.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(papers)
	var notes := VBoxContainer.new()
	notes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	notes.add_theme_constant_override("separation", 12)
	papers.add_child(notes)
	var curse := CurseCatalog.find(str(_reward.get("curse_id", "")))
	if curse != null:
		title.text = curse.display_name + "之业"
		hint.text = str(_reward.instructions) if action == "remains_curse" else "领取后加入牌库，不占普通选牌次数。打出时危险度和个人诅咒进度各加 1。"
		notes.add_child(InspectionLeaf.curse_note("业", curse.display_name + "之业 · 加入牌库", curse.industry_description))
		notes.add_child(InspectionLeaf.curse_note("报", curse.display_name + "之报 · 本图后续战斗生效", curse.report_description))
	else:
		notes.add_child(InspectionLeaf.curse_note("业", "遗骨的代价", str(_reward.get("instructions", ""))))
	var stack := VBoxContainer.new()
	stack.custom_minimum_size.x = InspectionLeaf.WIDTH
	stack.add_theme_constant_override("separation", 12)
	body.add_child(stack)
	var caption := MenuTheme.label("选择承受者", 23)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(caption)
	_build_receivers(stack, action)


func _take_potion(id: String) -> void:
	if not session.claim_potion(id):
		feedback.text = "共享背包已满，请先整理。"
	show_overview()


func _claim_resource(key: String) -> void:
	if session.claim_reward_resource(key):
		FolioMotion.cue(&"coin")
		feedback.text = "已领取%s。" % RESOURCE_LABELS[key]
	show_overview()


func _claim_card(entry: Dictionary) -> void:
	if _card_unavailable(entry):
		return
	if event_mode:
		_after_event_claim(session.claim_pending_event_reward("card", str(entry.get("hero_id", "")), str(entry.get("id", ""))))
	elif session.claim_reward_candidate(str(entry.get("id", ""))):
		FolioMotion.cue(&"deal")
		feedback.text = "%s 已加入 %s 的卡组。" % [entry.get("name", "卡牌"), _hero_name(str(entry.get("hero_id", "")))]
		show_overview()


func _claim_for_hero(action: String, hero_id: String) -> void:
	if event_mode:
		_after_event_claim(session.claim_pending_event_reward(action, hero_id, str(_selected.get("id", ""))))
	elif action == "battle_curse":
		if not session.claim_reward_curse(_reward.curse_battle, _reward.curse_id, hero_id):
			feedback.text = "未能领取，请重新查看奖励。"
			return
		feedback.text = "诅咒已加入 %s 的牌库。" % _hero_name(hero_id)
		show_overview()


func _after_event_claim(result: Dictionary) -> void:
	if not bool(result.get("ok", false)):
		if take_equipment != null:
			_refresh_equipment_detail()
		feedback.text = str(result.get("message", ""))
		return
	feedback.text = str(result.get("message", ""))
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
		if not session.settle_pending_reward():
			feedback.text = "未能保存，奖励仍可领取。"
			return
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


func _has_unclaimed() -> bool:
	if _reward.has("curse_id") and _reward.get("curse_recipient") == "":
		return true
	if not (_reward.get("consumables", []) as Array).is_empty() and not _reward.get("potion_taken", false):
		return true
	for key: String in RESOURCE_LABELS:
		if int(_reward.get(key, 0)) > 0 and not (_reward.get("claimed_resources", []) as Array).has(key):
			return true
	return _cards_left() > 0 or _equipment_left() > 0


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
