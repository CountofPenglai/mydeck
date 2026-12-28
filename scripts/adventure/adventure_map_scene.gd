extends Control
class_name AdventureMapScene

var session: AdventureSessionService
var navigation: GameNavigationService
var menu_return_feedback: Label
var run_state: PartyRunState
var selected_room_id: String = ""

var backdrop: TextureRect
var itinerary: PopupPanel
var region_label: Label
var room_symbol: TextureRect
var scene_strip: TextureRect
var floor_label: Label
var gold_label: Label
var camp_label: Label
var danger_label: Label
var seed_edit: LineEdit
var enemy_health_spin_box: SpinBox
var status_label: Label
var map_view: AdventureMapView
var detail_title: Label
var detail_body: RichTextLabel
var action_list: VBoxContainer
var party_list: HBoxContainer
var modal_layer: ColorRect
var modal_title: Label
var modal_body: VBoxContainer
const ACTION_LIST := preload("res://scripts/adventure/adventure_card_list.gd")
const INVENTORY_VIEW := preload("res://scripts/adventure/adventure_inventory_view.gd")
var inventory_hero_id: String = ""
var _bag_offset := 0
var _compact_party := false
var modal_footer_button: Button
var modal_scroll: ScrollContainer
var modal_panel: PanelContainer
var _modal_close_to_map := false
var _wide_modal := false
var reward_screen: AdventureRewardScreen
var _resume_reward_gear := false
const REWARD_SCREEN := preload("res://scripts/adventure/adventure_reward_screen.gd")
const DECK_VIEW := preload("res://scripts/adventure/adventure_deck_view.gd")
var curse_hero_id: String = ""
var syncing_enemy_health_control: bool = false
var event_card_controls: Dictionary = {}
var event_nature_controls: Dictionary = {}
var event_modal_feedback: Label


func _ready() -> void:
	if navigation == null:
		navigation = get_node_or_null("/root/GameNavigation") as GameNavigationService
	if session == null:
		session = get_node_or_null("/root/AdventureSession") as AdventureSessionService
	if session == null:
		push_error("AdventureSession autoload is missing.")
		return
	_build_ui()
	session.state_changed.connect(_refresh)
	session.status_message.connect(_show_status)
	run_state = session.ensure_run()
	if run_state == null:
		_show_start_required()
		return
	selected_room_id = run_state.floor_state.current_room_id
	_refresh()
	_show_pending_state()


func _build_ui() -> void:
	theme = MenuTheme.create_theme(true)
	backdrop = MenuTheme.background(self, 1)
	MenuTheme.shade(self, 0.72)
	var root_margin := MarginContainer.new()
	root_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_margin.add_theme_constant_override("margin_left", 14)
	root_margin.add_theme_constant_override("margin_top", 12)
	root_margin.add_theme_constant_override("margin_right", 14)
	root_margin.add_theme_constant_override("margin_bottom", 12)
	add_child(root_margin)
	var root_stack := VBoxContainer.new()
	root_stack.add_theme_constant_override("separation", 7)
	root_margin.add_child(root_stack)
	root_stack.add_child(_build_top_bar())
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	root_stack.add_child(body)
	var map_panel := PanelContainer.new()
	map_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	FolioTrim.frame(map_panel, Color("1223288c"))
	body.add_child(map_panel)
	map_view = AdventureMapView.new()
	map_view.custom_minimum_size = Vector2(360.0, 280.0)
	map_view.room_selected.connect(_on_room_selected)
	map_view.room_hovered.connect(_on_room_hovered)
	map_panel.add_child(map_view)
	body.add_child(_build_detail_panel())
	root_stack.add_child(_build_party_bar())
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	status_label = Label.new()
	status_label.custom_minimum_size = Vector2(0.0, 26.0)
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status_label.add_theme_color_override("font_color", Color("#d7c797"))
	footer.add_child(status_label)
	status_label.text = "悬停预览路线，选定地点后在右侧确认前往。"
	root_stack.add_child(footer)
	_build_modal_layer()
	resized.connect(_fit_travel_bar)
	_fit_travel_bar()


func _fit_travel_bar() -> void:
	var compact := size.x < 1220
	if compact == _compact_party:
		return
	_compact_party = compact
	floor_label.custom_minimum_size.x = 132 if compact else 246
	floor_label.get_parent().add_theme_constant_override("separation", 6 if compact else 14)
	if run_state != null:
		_refresh_party()


func _build_top_bar() -> Control:
	var panel := PanelContainer.new()
	FolioTrim.frame(panel, Color("101f24f4"), MenuTheme.LINE, 10)
	var row := HBoxContainer.new()
	panel.add_child(row)
	row.add_theme_constant_override("separation", 14)
	floor_label = MenuTheme.label("", 23)
	floor_label.custom_minimum_size.x = 246
	row.add_child(floor_label)
	gold_label = _top_label()
	camp_label = _top_label()
	danger_label = _top_label()
	for pair in [["gold", gold_label], ["camp", camp_label], ["danger", danger_label]]:
		row.add_child(FolioTrim.seal(pair[0], 26))
		row.add_child(pair[1])
	danger_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	danger_label.mouse_filter = Control.MOUSE_FILTER_PASS
	danger_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	danger_label.add_theme_color_override("font_color", Color("f7ac8a"))
	_build_itinerary()
	var options := Button.new()
	options.text = "旅程设置"
	options.pressed.connect(func() -> void: itinerary.popup_centered(Vector2i(480, 310)))
	row.add_child(options)
	var menu_button := Button.new()
	menu_button.name = "MainMenuButton"
	menu_button.text = "保存并返回标题"
	menu_button.pressed.connect(_return_to_main_menu)
	row.add_child(menu_button)
	return panel


func _build_itinerary() -> void:
	itinerary = PopupPanel.new()
	itinerary.theme = MenuTheme.create_theme()
	add_child(itinerary)
	var col := VBoxContainer.new()
	itinerary.add_child(col)
	col.add_child(MenuTheme.label("旅程设置", 24))
	var row := HBoxContainer.new()
	col.add_child(row)
	seed_edit = LineEdit.new()
	seed_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seed_edit.placeholder_text = "冒险种子"
	row.add_child(seed_edit)
	var copy_button := MenuTheme.button("复制当前种子")
	copy_button.pressed.connect(_copy_seed)
	row.add_child(copy_button)
	var actions := HBoxContainer.new()
	col.add_child(actions)
	for entry in [["使用种子", _start_new_run], ["随机新冒险", _start_random_run]]:
		var button := MenuTheme.button(entry[0])
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(itinerary.hide)
		button.pressed.connect(entry[1])
		actions.add_child(button)
	col.add_child(HSeparator.new())
	col.add_child(_build_test_controls())
	var close := MenuTheme.button("关闭")
	close.pressed.connect(itinerary.hide)
	col.add_child(close)


func _build_test_controls() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var label := Label.new()
	label.text = "测试：怪物生命"
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.tooltip_text = "只影响之后锁定的战斗，默认 100%"
	row.add_child(label)
	enemy_health_spin_box = SpinBox.new()
	enemy_health_spin_box.min_value = 1.0
	enemy_health_spin_box.max_value = 1000.0
	enemy_health_spin_box.step = 1.0
	enemy_health_spin_box.value = 100.0
	enemy_health_spin_box.suffix = "%"
	enemy_health_spin_box.custom_minimum_size = Vector2(96.0, 32.0)
	enemy_health_spin_box.tooltip_text = "调整之后进入战斗的所有怪物最大生命"
	enemy_health_spin_box.value_changed.connect(_on_enemy_health_percent_changed)
	row.add_child(enemy_health_spin_box)
	return row


func _build_detail_panel() -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(300.0, 0.0)
	FolioTrim.frame(panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	panel.add_child(margin)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 10)
	margin.add_child(stack)
	scene_strip = AdventureChapterArt.skyline(1, 80)
	stack.add_child(scene_strip)
	var heading := HBoxContainer.new()
	stack.add_child(heading)
	room_symbol = TextureRect.new()
	room_symbol.custom_minimum_size = Vector2(48, 48)
	room_symbol.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	room_symbol.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	heading.add_child(room_symbol)
	var heading_text := VBoxContainer.new()
	heading_text.add_theme_constant_override("separation", 0)
	heading_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(heading_text)
	region_label = MenuTheme.label("", 14)
	region_label.add_theme_color_override("font_color", MenuTheme.MUTED)
	heading_text.add_child(region_label)
	detail_title = MenuTheme.label("", 24)
	detail_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heading_text.add_child(detail_title)
	stack.add_child(HSeparator.new())
	detail_body = RichTextLabel.new()
	detail_body.bbcode_enabled = true
	detail_body.fit_content = false
	detail_body.add_theme_constant_override("line_separation", 5)
	detail_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_body.custom_minimum_size = Vector2(0.0, 107.0)
	stack.add_child(detail_body)
	var separator := HSeparator.new()
	stack.add_child(separator)
	var action_scroll := ScrollContainer.new()
	action_scroll.custom_minimum_size = Vector2(0.0, 108.0)
	action_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	action_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(action_scroll)
	action_list = VBoxContainer.new()
	action_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	action_list.add_theme_constant_override("separation", 7)
	action_scroll.add_child(action_list)
	return panel


func _build_party_bar() -> Control:
	party_list = HBoxContainer.new()
	party_list.add_theme_constant_override("separation", 8)
	return party_list


func _build_modal_layer() -> void:
	modal_layer = ColorRect.new()
	modal_layer.color = Color(0.04, 0.04, 0.035, 0.82)
	modal_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	modal_layer.visible = false
	add_child(modal_layer)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal_layer.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(700.0, 500.0)
	panel.theme = MenuTheme.create_theme(true)
	FolioTrim.frame(panel, Color("111f23fc"))
	modal_panel = panel
	center.add_child(panel)
	resized.connect(_layout_modal)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_bottom", 16)
	panel.add_child(margin)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 10)
	margin.add_child(stack)
	modal_title = MenuTheme.label("", 25)
	modal_title.add_theme_font_size_override("font_size", 25)
	stack.add_child(modal_title)
	var scroll := ScrollContainer.new()
	modal_scroll = scroll
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(scroll)
	modal_body = VBoxContainer.new()
	modal_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modal_body.add_theme_constant_override("separation", 7)
	scroll.add_child(modal_body)
	var menu_button := Button.new()
	modal_footer_button = menu_button
	menu_button.name = "ModalMainMenuButton"
	menu_button.text = "保存并回到主菜单"
	menu_button.custom_minimum_size.y = 36
	menu_button.pressed.connect(_on_modal_footer_pressed)
	stack.add_child(menu_button)
	menu_return_feedback = Label.new()
	menu_return_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(menu_return_feedback)


func _return_to_main_menu() -> void:
	if navigation == null:
		return
	var result := navigation.return_to_menu(false)
	if not result.ok:
		_show_status(result.message)
		menu_return_feedback.text = result.message
		if reward_screen != null and reward_screen.visible:
			reward_screen.feedback.text = result.message


func _refresh() -> void:
	run_state = session.ensure_run()
	if run_state == null:
		_show_start_required()
		return
	if run_state.floor_state == null:
		return
	backdrop.texture = MenuTheme.PLATES[clampi(run_state.floor_index + 1, 1, 2)]
	AdventureChapterArt.set_chapter(scene_strip, run_state.floor_index + 1)
	floor_label.text = "Ⅰ   新月河岸" if run_state.floor_index == 0 else "Ⅱ   失落圣垒"
	gold_label.text = "金币 %d" % run_state.gold
	camp_label.text = "扎营 %d  ·  物资 %d" % [run_state.camp_points, run_state.camp_supplies]
	danger_label.text = "危险 %d" % run_state.floor_state.danger
	var countdown := AdventureDangerService.countdown_text(run_state.floor_state)
	if not countdown.is_empty():
		danger_label.text += " · " + countdown
	danger_label.tooltip_text = danger_label.text
	seed_edit.text = str(run_state.run_seed)
	if enemy_health_spin_box != null:
		syncing_enemy_health_control = true
		enemy_health_spin_box.value = float(run_state.enemy_health_percent)
		syncing_enemy_health_control = false
	map_view.set_floor_state(run_state.floor_state)
	if run_state.floor_state.get_room(selected_room_id) == null:
		selected_room_id = run_state.floor_state.current_room_id
	map_view.set_selected_room(selected_room_id)
	_refresh_detail()
	_refresh_party()


func _refresh_detail(preview_room_id: String = "") -> void:
	_clear_children(action_list)
	var displayed_room_id := selected_room_id if preview_room_id.is_empty() else preview_room_id
	var room := run_state.floor_state.get_room(displayed_room_id)
	if room == null:
		detail_title.text = "未选择房间"
		detail_body.text = ""
		return
	var presentation := AdventureMapPresentation.for_room(run_state.floor_state, room, selected_room_id)
	detail_title.text = str(presentation.get("title", "未知图格"))
	room_symbol.texture = load(presentation.symbol_path)
	var steps: int = presentation.path.size()
	var state_text := "当前位置" if presentation.current else ("已完成" if room.completed else ("已访问" if room.visited else "未访问"))
	region_label.text = state_text if presentation.terrain.is_empty() else "%s   ·   %s" % [presentation.terrain, state_text]
	var lines := PackedStringArray()
	if steps > 0:
		lines.append("[color=#edc276]行程  %d 格[/color]" % steps)
	if presentation.current and room.room_type == AdventureEnums.RoomType.START:
		lines.append("沿河岸前进，寻找穿过隘口的路。" if run_state.floor_index == 0 else "穿过旷野，进入失落圣垒。")
		lines.append("\n[color=#edc276]首次探索[/color]　危险 +1\n沿原路折返不增加危险。")
	if not room.content_revealed:
		lines.append("\n抵达或侦察后揭示。")
	elif room.is_combat_room():
		_append_encounter_preview(lines, room)
	elif room.room_type == AdventureEnums.RoomType.CHEST:
		lines.append("宝箱已开启。" if room.completed else "进入即开箱，获得本章随机装备 1 件和 %d 金币。" % AdventureRewardService.CHEST_GOLD)
	elif room.room_type == AdventureEnums.RoomType.ALTAR:
		if room.completed:
			lines.append("祭坛已摧毁。")
		else:
			var number := AdventureAltarService.next_number(room)
			var cost := AdventureAltarService.cost(number)
			lines.append("\n第 %d 次净化  ·  净化进度 +1\n失去 %d 生命，加入 %d 张废牌，危险 +%d。" % [number, cost.hp, cost.junk, cost.danger])
			lines.append("本图替代净化还可使用 %d 次。" % AdventureAltarService.alternatives_left(run_state, room))
			if number == 1:
				lines.append("首次净化前可以摧毁祭坛，让一名队员获得两张随机诅咒。")
	elif room.room_type == AdventureEnums.RoomType.SHELTER:
		lines.append("\n[color=#d7c797]扎营活动[/color]")
		for activity_id in ["bandage", "tactics", "scout", "workbench", "brew", "druid_infusion"]:
			lines.append("• %s" % _camp_activity_description(activity_id))
		if room.camp_visit_closed:
			lines.append("[color=#b9aa83]已离开，休整关闭。[/color]")
	elif room.room_type == AdventureEnums.RoomType.EVENT:
		var event := session.get_event_definition(room)
		lines.append("[color=#b9aa83]风险[/color]  %s" % str(event.get("risk", "未知")))
		lines.append("[color=#b9aa83]回报[/color]  %s" % str(event.get("reward", "未知")))
		if not event.get("auto_battle", false):
			lines.append("\n%s" % str(event.get("summary", "")))
		var rules := str(event.get("danger_text", "")) if event.get("auto_battle", false) else str(event.get("rules", ""))
		if not rules.is_empty():
			lines.append("\n[color=#e3cc9b]%s[/color]" % rules)
		_append_encounter_preview(lines, room)
		# Actions already carry the cost and preview. Keep scouted consequences visible.
		for option in session.get_current_event_options(room):
			if room.scouted and option.get("id") != "leave":
				var consequence := AdventureEventCurses.preview(room, str(option.get("id", "")))
				if not consequence.is_empty():
					lines.append("\n" + consequence)
			if presentation.current and not bool(option.get("available", true)):
				lines.append("[color=#eaac83]%s[/color]" % str(option.get("reason", "条件不足")))
	if displayed_room_id != selected_room_id:
		lines.append("\n点击房间后可确认移动。")
	elif room.room_id != run_state.floor_state.current_room_id:
		if steps > 0:
			lines.append("\n首次探索时危险 +1。")
			_add_action("前往此处", _move_to_selected)
		else:
			lines.append("\n该房间当前不可直接到达。")
	elif room.content_revealed and not room.completed:
		_build_current_room_actions(room)
	elif room.content_revealed and room.room_type in [AdventureEnums.RoomType.SHELTER, AdventureEnums.RoomType.SHOP]:
		_build_current_room_actions(room)
	if lines.is_empty() and presentation.current:
		if room.room_type == AdventureEnums.RoomType.SHOP:
			lines.append("卡牌归队员，装备和药剂收入共享背包。")
		elif room.completed:
			lines.append("这里的事情已经告一段落。选择下一个地点继续前进。")
	detail_body.text = "\n".join(lines)
	detail_body.scroll_to_line(0)
	action_list.get_parent().visible = action_list.get_child_count() > 0


func _build_current_room_actions(room: AdventureRoomState) -> void:
	match room.room_type:
		AdventureEnums.RoomType.NORMAL_BATTLE, AdventureEnums.RoomType.ELITE_BATTLE, AdventureEnums.RoomType.BOSS_BATTLE:
			_add_action("开始战斗", _start_battle)
		AdventureEnums.RoomType.ALTAR:
			if not room.completed:
				_add_action("净化诅咒", _open_altar.bind(false))
				if AdventureAltarService.next_number(room) == 1:
					_add_action("摧毁祭坛", _open_altar.bind(true))
		AdventureEnums.RoomType.SHELTER:
			if room.camp_visit_closed:
				return
			_add_action("免费休息", _rest, room.rest_used)
			for stack in session.deliverable_items():
				_add_action("交付%s · 选择装备" % stack.item_data.item_name, _begin_item_delivery.bind(stack.stack_id), false, stack.item_data.description)
			_add_action("包扎队员  ·  2 点", _choose_bandage, run_state.camp_points < 2, _camp_activity_description("bandage"))
			_add_action("战术推演 (2)", _camp_action.bind("tactics"), false, _camp_activity_description("tactics"))
			_add_action("侦察 (1)", _show_scout_picker, false, _camp_activity_description("scout"))
			_add_action("战士 · 废料加工（%d）" % run_state.scrap, _show_workbench, AdventureSalvageService.warrior(run_state) == null, _camp_activity_description("workbench"))
			_add_action("游侠：调制药水", _show_brewing, _first_hero_id_for_class(CardEnums.CardClass.RANGER).is_empty())
			_add_action(
				"德鲁伊：自然灌注 (3)",
				_show_infusion_cards,
				_first_hero_id_for_class(CardEnums.CardClass.DRUID).is_empty() or run_state.camp_points < 3,
				_camp_activity_description("druid_infusion")
			)
			_add_action("兑换扎营物资", _exchange_supply, run_state.camp_supplies <= 0)
		AdventureEnums.RoomType.SHOP:
			_build_shop_actions()
		AdventureEnums.RoomType.EVENT:
			for option_data in session.get_current_event_options(room):
				var option_id := str(option_data.get("id", "leave"))
				var tooltip := str(option_data.get("preview", ""))
				if not bool(option_data.get("available", true)):
					tooltip = "%s\n不可用：%s" % [tooltip, str(option_data.get("reason", "条件不足"))]
				_add_action(str(option_data.get("label", "选择")), _begin_event_option.bind(option_id), not bool(option_data.get("available", true)), tooltip)
			if room.content_id == "wilderness_merchant":
				_build_shop_actions()


func _open_altar(destroy: bool) -> void:
	_open_modal(true)
	modal_title.text = "摧毁祭坛" if destroy else "净化诅咒"
	_clear_children(modal_body)
	modal_body.add_child(AdventureChapterArt.skyline(run_state.floor_index + 1, 116))
	var panel := AdventureAltarPanel.new()
	modal_body.add_child(panel)
	panel.resolved.connect(func(message: String):
		_hide_modal()
		_refresh()
		_show_status(message))
	panel.open(session, destroy)


func _build_shop_actions() -> void:
	var stock := session.get_shop_stock()
	if not stock.is_empty():
		_add_action("浏览货架  ·  %d 件" % stock.size(), _open_market.bind(0))
	for index in range(stock.size()):
		var entry := stock[index]
		var label := "%s  %d 金" % [str(entry.get("name", "物品")), int(entry.get("price", 0))]
		if bool(entry.get("sold", false)):
			label = "%s  [售罄]" % str(entry.get("name", "物品"))
		_add_action(label, _open_market.bind(index), bool(entry.get("sold", false)), "查看详情后购买")
	var room := run_state.floor_state.get_current_room()
	if room != null and room.content_id == "wilderness_merchant":
		return
	_add_action("购买扎营物资  15 金", _buy_camp_supply)
	var may_restock := room != null \
		and room.shop_restock_count < 2 \
		and bool(room.runtime_data.get("shop_revisit_available", false))
	_add_action("重访补货 · 危险 +1", _request_shop_restock, not may_restock, "每个商店最多补货两次；需完成一次实际重访。")
	var removal_price := session.definition.get_economy().get_card_removal_price(run_state.card_removals_used)
	_add_action("删牌服务  %d 金" % removal_price, _show_card_removal, bool(room.runtime_data.get("card_removal_used", false)))


func _refresh_party() -> void:
	_clear_children(party_list)
	for hero in run_state.party:
		if hero != null:
			party_list.add_child(preload("res://scripts/adventure/adventure_party_strip.gd").create(self, hero, _compact_party))


func _show_talents(hero_id: String) -> void:
	var hero := _get_hero_state(hero_id)
	if hero == null:
		return
	_open_modal(true, true)
	modal_title.text = "%s · 天赋树" % hero.get_character_name()
	_clear_children(modal_body)
	var panel := AdventureTalentPanel.new()
	modal_body.add_child(panel)
	panel.ritual_started.connect(_show_event_battle_reward_modal)
	panel.setup(session, hero)


func _show_curse_zone(hero_id: String) -> void:
	curse_hero_id = hero_id
	_refresh_curse_zone_modal()


func _refresh_curse_zone_modal() -> void:
	var hero := _get_hero_state(curse_hero_id)
	if hero == null:
		_hide_modal()
		return
	_open_modal(true)
	modal_title.text = "%s · 诅咒区" % hero.get_character_name()
	_clear_children(modal_body)
	_add_curse_hero_selector()
	var overview := MenuTheme.label("", 19)
	overview.add_theme_color_override("font_color", MenuTheme.ACCENT)
	overview.text = "诅咒进度 %d　祝福进度 %d　已生效的报 %d" % [
		hero.curse_progress, hero.blessing_progress, hero.get_active_curses().size()]
	modal_body.add_child(overview)
	var rules := Label.new()
	rules.text = "打出业后，危险度 +1。报留在诅咒区，只在本图的后续战斗生效。"
	modal_body.add_child(rules)
	if hero.curse_instances.is_empty():
		var empty := Label.new()
		empty.text = "尚未获得诅咒。"
		modal_body.add_child(empty)
	for curse in hero.curse_instances:
		if curse != null and curse.definition != null:
			modal_body.add_child(InspectionLeaf.curse_entry(curse))


func _add_curse_hero_selector() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	for hero in run_state.party:
		if hero == null:
			continue
		var button := Button.new()
		button.text = hero.get_character_name()
		button.disabled = hero.adventure_character_id == curse_hero_id
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_show_curse_zone.bind(hero.adventure_character_id))
		row.add_child(button)
	modal_body.add_child(row)


func _show_deck(hero_id: String) -> void:
	var hero := _get_hero_state(hero_id)
	if hero == null:
		return
	_open_modal(true, true)
	modal_title.text = "%s · 当前卡组" % hero.get_character_name()
	_clear_children(modal_body)
	var selector := HBoxContainer.new()
	for member in run_state.party:
		if member == null:
			continue
		var button := Button.new()
		button.text = member.get_character_name()
		button.disabled = member == hero
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_show_deck.bind(member.adventure_character_id))
		selector.add_child(button)
	modal_body.add_child(selector)
	var deck_view := DECK_VIEW.new()
	modal_body.add_child(deck_view)
	deck_view.bind_hero(hero)


func _show_inventory(hero_id: String) -> void:
	inventory_hero_id = hero_id
	_bag_offset = 0
	_refresh_inventory_modal()


func _refresh_inventory_modal() -> void:
	var hero := _get_hero_state(inventory_hero_id)
	if hero == null:
		_close_browser()
		return
	_open_modal(true, true)
	modal_title.text = "装备与背包"
	_clear_children(modal_body)
	var view := INVENTORY_VIEW.new()
	modal_body.add_child(view)
	view.bind(session, hero, _bag_offset)
	view.wearer_changed.connect(func(id: String) -> void:
		inventory_hero_id = id
		_bag_offset = view.bag_scroll.scroll_vertical
		_refresh_inventory_modal()
	)
	view.inspect.connect(func(gear: EquipmentData, modifiers: Dictionary) -> void:
		_bag_offset = view.bag_scroll.scroll_vertical
		_show_equipment_detail(gear, modifiers)
	)


func _show_workbench() -> void:
	_open_modal(true)
	modal_title.text = "废料加工"
	_clear_children(modal_body)
	var view := AdventureWorkbenchView.new()
	modal_body.add_child(view)
	view.configure(session)


func _show_brewing() -> void:
	_open_modal(true)
	modal_title.text = "调制药水"
	_clear_children(modal_body)
	for hero in run_state.get_active_party():
		if hero.character_data.character_class != CardEnums.CardClass.RANGER:
			continue
		var stock := PackedStringArray()
		for element in BattleSurfaceState.BASE_ELEMENTS:
			stock.append("%s×%d" % [BattleSurfaceState.label(element), int(hero.ranger_element_inventory.get(element, 0))])
		var label := Label.new()
		label.text = "%s  %s" % [hero.get_character_name(), "  ".join(stock)]
		modal_body.add_child(label)
		for item in AdventurePotionService.recipes_for(run_state, hero):
			var ingredients := PackedStringArray()
			for element in item.ingredients:
				ingredients.append(BattleSurfaceState.label(element))
			var button := Button.new()
			button.text = "%s · %s" % [item.item_name, " + ".join(ingredients)]
			button.tooltip_text = item.description
			button.disabled = not AdventurePotionService.can_brew(run_state, hero, item)
			button.pressed.connect(_brew.bind(hero.adventure_character_id, item.recipe_id))
			modal_body.add_child(button)

		if hero.learned_talents.has("secret_recipes"):
			_flask_buttons(hero)


func _flask_buttons(hero: CharacterState) -> void:
	var bottles := AdventureFlask.locations(run_state)
	for token in bottles:
		var info: Dictionary = bottles[token]
		var label := Label.new()
		label.text = "更换药剂  ·  " + str(info.label)
		modal_body.add_child(label)
		for key in AdventureFlask.choices(run_state, hero):
			var recipe := AdventurePotionService.find_recipe(key)
			if key == info.item.recipe_id:
				continue
			var ingredients := PackedStringArray()
			for element in recipe.ingredients:
				ingredients.append(BattleSurfaceState.label(element))
			var button := Button.new()
			button.text = "换为%s · %s" % [recipe.item_name, " + ".join(ingredients)]
			button.disabled = not AdventurePotionService.can_pay(run_state, hero, recipe)
			button.pressed.connect(_change_flask.bind(hero.adventure_character_id, token, key))
			modal_body.add_child(button)


func _change_flask(id: String, token: String, key: StringName) -> void:
	if AdventureFlask.replace(session, id, token, key):
		_show_brewing()


func _brew(hero_id: String, key: StringName) -> void:
	if session.brew_potion(hero_id, key):
		_show_brewing()


func _show_equipment_detail(equipment: EquipmentData, adventure_modifiers: Dictionary = {}) -> void:
	if equipment == null:
		return
	_open_modal(true, true)
	modal_title.text = equipment.item_name
	_clear_children(modal_body)
	var showcase := HBoxContainer.new()
	showcase.custom_minimum_size.y = 490
	showcase.add_theme_constant_override("separation", 20)
	modal_body.add_child(showcase)
	var left := PanelContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	FolioTrim.frame(left, MenuTheme.DARK)
	showcase.add_child(left)
	var art := AdventureChapterArt.skyline(run_state.floor_index + 1)
	art.modulate.a = 0.22
	left.add_child(art)
	var center := CenterContainer.new()
	left.add_child(center)
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	center.add_child(row)
	var face := EquipmentCardFace.new()
	face.custom_minimum_size = Vector2(213,284)
	row.add_child(face)
	var page := EquipmentInspection.new()
	showcase.add_child(page)
	page.face_changed.connect(face.bind_equipment)
	page.configure(equipment, adventure_modifiers)
	var back := MenuTheme.button("返回")
	back.pressed.connect(_refresh_inventory_modal)
	row.add_child(back)


func _show_pending_state() -> void:
	if run_state.run_failed:
		_show_simple_modal("冒险失败", "小队已经覆灭。", "以同一种子重开", session.restart_same_seed)
	elif session.has_pending_reward():
		_show_reward_modal()
	elif session.has_pending_event_reward():
		_show_event_battle_reward_modal()
	elif run_state.run_complete:
		_show_simple_modal("远征告捷", "失落圣垒的首领已经倒下。你们活着走过了这段路。", "关闭", _hide_modal)
	elif run_state.pending_transaction != null and run_state.pending_transaction.transaction_type == AdventureEnums.TransactionType.BATTLE:
		_show_simple_modal("战斗待处理", "遭遇已经锁定，继续后不会重新生成敌群。", "进入战斗", session.resume_pending_battle)
	elif bool(run_state.adventure_flags.get("interfloor_camp", false)):
		_show_simple_modal("层间营地", "队伍将在离开时休息并获得 4 点扎营点。", "进入下一层", _enter_next_floor)
		if AdventureSalvageService.warrior(run_state) != null:
			var bench := Button.new()
			bench.text = "废料加工（%d）" % run_state.scrap
			bench.pressed.connect(_show_workbench)
			modal_body.add_child(bench)
		if not _first_hero_id_for_class(CardEnums.CardClass.RANGER).is_empty():
			var brew := Button.new()
			brew.text = "调制药水"
			brew.pressed.connect(_show_brewing)
			modal_body.add_child(brew)


func _show_reward_modal() -> void:
	_open_reward_screen(false)


func _open_reward_screen(is_event: bool) -> void:
	_hide_modal()
	if reward_screen == null:
		reward_screen = REWARD_SCREEN.new()
		add_child(reward_screen)
		reward_screen.inventory_requested.connect(_open_reward_bag)
		reward_screen.completed.connect(_on_rewards_completed)
		reward_screen.save_requested.connect(_return_to_main_menu)
	reward_screen.open(session, is_event)


func _open_reward_bag() -> void:
	if run_state.party.is_empty():
		return
	_resume_reward_gear = reward_screen.take_equipment != null
	reward_screen.hide()
	_show_inventory(run_state.party[0].adventure_character_id)


func _on_rewards_completed(battle_started: bool) -> void:
	if not battle_started:
		_refresh()
		_show_pending_state()


func _show_card_removal() -> void:
	_open_modal()
	modal_title.text = "选择要移除的牌"
	_clear_children(modal_body)
	for hero in run_state.party:
		if hero == null or hero.deck.size() <= 1:
			continue
		for stack in hero.deck:
			if stack == null or stack.card_data == null or stack.card_data.is_curse_card():
				continue
			var button := Button.new()
			button.text = "%s · %s" % [hero.get_character_name(), stack.card_data.card_name]
			button.pressed.connect(_remove_shop_card.bind(hero.adventure_character_id, stack.stack_id))
			modal_body.add_child(button)
	_add_modal_close_button()


func _show_infusion_cards() -> void:
	var druid_id := _first_hero_id_for_class(CardEnums.CardClass.DRUID)
	if druid_id.is_empty():
		return
	_open_modal(true, true)
	modal_title.text = "选择自然灌注目标"
	_clear_children(modal_body)
	var cards := ACTION_LIST.new()
	cards.custom_minimum_size.y = 470
	modal_body.add_child(cards)
	for hero in run_state.party:
		if hero == null:
			continue
		var first := true
		for stack in hero.deck:
			var modifier := hero.card_adventure_modifiers.get(stack.stack_id, {}) as Dictionary if stack != null else {}
			if stack == null or stack.card_data == null or stack.card_data.is_curse_card() \
				or modifier.has("element"):
				continue
			if first:
				first = false
				cards.heading(hero.get_character_name())
			var button := Button.new()
			button.pressed.connect(_show_infusion_elements.bind(druid_id, hero.adventure_character_id, stack.stack_id))
			cards.add_entry(button, stack.card_data)
	cards.finish()


func _show_infusion_elements(druid_id: String, target_id: String, stack_id: String) -> void:
	modal_title.text = "选择基础元素"
	_clear_children(modal_body)
	for element in BattleSurfaceState.BASE_ELEMENTS:
		var button := Button.new()
		button.text = BattleSurfaceState.label(element)
		button.pressed.connect(_apply_infusion.bind(druid_id, target_id, stack_id, element))
		modal_body.add_child(button)


func _add_modal_close_button() -> void:
	var close_button := Button.new()
	close_button.text = "取消"
	close_button.pressed.connect(_hide_modal)
	modal_body.add_child(close_button)


func _show_simple_modal(title: String, body: String, action_text: String, callback: Callable) -> void:
	_open_modal()
	modal_title.text = title
	_clear_children(modal_body)
	if run_state != null:
		modal_body.add_child(AdventureChapterArt.skyline(run_state.floor_index + 1, 184))
	var label := Label.new()
	label.text = body
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	modal_body.add_child(label)
	var button := Button.new()
	button.text = action_text
	FolioTrim.emphasize(button)
	button.custom_minimum_size.y = 42
	button.pressed.connect(callback)
	modal_body.add_child(button)


func _add_action(label: String, callback: Callable, disabled: bool = false, tooltip: String = "") -> void:
	var button := Button.new()
	button.text = label
	button.disabled = disabled
	button.tooltip_text = tooltip
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.custom_minimum_size = Vector2(0.0, 38.0)
	if action_list.get_child_count() == 0:
		FolioTrim.emphasize(button)
	button.pressed.connect(FolioMotion.cue.bind(&"click"))
	button.pressed.connect(callback)
	action_list.add_child(button)


func _on_room_selected(room_id: String) -> void:
	selected_room_id = room_id
	map_view.set_selected_room(room_id)
	_refresh_detail()


func _on_room_hovered(room_id: String) -> void:
	_refresh_detail(room_id)


func _move_to_selected() -> void:
	var result := session.request_move(selected_room_id)
	if bool(result.get("ok", false)):
		selected_room_id = run_state.floor_state.current_room_id
		_refresh()
		if bool(result.get("battle", false)):
			session.start_current_battle()
		else:
			_show_pending_state()


func _start_battle() -> void:
	session.start_current_battle()


func _rest() -> void:
	session.rest_at_current_shelter()


func _show_scout_picker() -> void:
	var candidate_ids: Array[String] = session.get_scout_candidates()
	if candidate_ids.is_empty():
		_show_status("范围 3 内没有可侦察的未揭示图格。")
		return
	_open_modal()
	modal_title.text = "侦察图格 · 最多选择 2 个"
	_clear_children(modal_body)
	var picker := AdventureScoutPicker.new()
	picker.configure(run_state.floor_state, candidate_ids)
	picker.confirmed.connect(_submit_scout)
	modal_body.add_child(picker)
	_add_modal_close_button()


func _submit_scout(selected_ids: Array[String]) -> void:
	if selected_ids.is_empty() or selected_ids.size() > 2:
		_show_status("请选择一至两个图格。")
		return
	var result := session.request_scout(selected_ids)
	if not bool(result.get("ok", false)):
		_show_status(str(result.get("message", "侦察未完成。")))
		return
	_hide_modal()
	_refresh()


func _request_shop_restock() -> void:
	var result := session.request_shop_restock()
	if not bool(result.get("ok", false)):
		_show_status(str(result.get("message", "商店无法补货。")))
		return
	_refresh()


func _append_encounter_preview(lines: PackedStringArray, room: AdventureRoomState) -> void:
	var preview := AdventureEncounterPreviewService.describe(run_state, room)
	if preview.is_empty():
		return
	lines.append("[color=#b9aa83]%s[/color]" % str(preview.get("text", "")))
	var snapshot: Dictionary = preview.get("danger_snapshot", {}) as Dictionary
	var bonus_percent := int(snapshot.get("bonus_percent", 0))
	if bonus_percent > 0:
		lines.append("[color=#c45b52]危险修正：敌人生命与伤害 +%d%%[/color]" % bonus_percent)
	for enemy_data in preview.get("enemies", []) as Array:
		if not enemy_data is Dictionary:
			continue
		var enemy := enemy_data as Dictionary
		var suffix := " · %s 伤害+%d" % [enemy.curse_label, int(enemy.curse_damage_bonus)] if enemy.empowered else ""
		var damage := int(enemy.get("damage_bonus_percent", 0))
		var boost := " · 伤害合计 +%d%%" % damage if damage > 0 else ""
		lines.append("• %s %s  HP %d%s%s" % [enemy.rank, enemy.name, enemy.max_health, boost, suffix])


func _choose_bandage() -> void:
	_open_modal(true)
	modal_title.text = "包扎  ·  剩余 %d 点" % run_state.camp_points
	_clear_children(modal_body)
	modal_body.add_child(AdventureChapterArt.skyline(0, 126))
	modal_body.add_child(MenuTheme.label(_camp_activity_description("bandage"), 17))
	var room := run_state.floor_state.get_current_room()
	for hero in run_state.get_active_party():
		var button := MenuTheme.button("%s    %d / %d" % [hero.get_character_name(), hero.current_health, hero.get_max_health()])
		var used: Array = room.runtime_data.get("bandaged_hero_ids", [])
		if used.has(hero.adventure_character_id):
			button.text += "    已包扎"
			button.disabled = true
		elif hero.current_health >= hero.get_max_health():
			button.text += "    生命已满"
			button.disabled = true
		button.pressed.connect(_bandage.bind(hero.adventure_character_id))
		modal_body.add_child(button)


func _bandage(hero_id: String) -> void:
	if session.use_camp_activity("bandage", hero_id):
		_hide_modal()
		_refresh()
	else:
		menu_return_feedback.text = "本次无法包扎这名队员。"


func _camp_action(activity_id: String) -> void:
	var hero_id := run_state.party[0].adventure_character_id if not run_state.party.is_empty() else ""
	if not session.use_camp_activity(activity_id, hero_id):
		_show_status("当前无法执行该扎营活动：请检查扎营点、次数限制与目标条件。")
	_refresh()
	if session.has_pending_event_reward():
		_show_event_battle_reward_modal()


func _camp_activity_description(activity_id: String) -> String:
	match activity_id:
		"bandage":
			return "包扎（2）：所选角色恢复 20% 最大生命；每座避难所每名角色一次。"
		"tactics":
			return "战术推演（2）：全队下一场战斗起始手牌 +1。"
		"scout":
			return "侦察（1）：选择距离 3 内至多两个尚未揭示的图格。"
		"workbench":
			return "废料加工（免费）　回收武器与饰品。3 废料整理物资，4 废料打磨一件武器。"
		"brew":
			return "调制药水：游侠消耗2份元素，将成品收入共享背包。"
		"druid_infusion":
			return "自然灌注（3）：为一张非诅咒牌附加基础元素；本次冒险首次打出时施加该元素。"
	return "未知扎营活动。"


func _exchange_supply() -> void:
	session.exchange_camp_supply()


func _begin_item_delivery(stack_id: String) -> void:
	var result := session.begin_item_delivery(stack_id)
	if not bool(result.get("ok", false)):
		_show_status(str(result.get("message", "当前无法交付道具。")))
		return
	_show_event_battle_reward_modal()


func _open_market(index: int) -> void:
	_open_modal(true, true)
	modal_title.text = "商店"
	_clear_children(modal_body)
	var market := preload("res://scripts/adventure/adventure_shop_shelf.gd").new()
	modal_body.add_child(market)
	market.open(session, index)


func _buy_camp_supply() -> void:
	session.buy_camp_supply()


func _remove_shop_card(hero_id: String, stack_id: String) -> void:
	if session.remove_shop_card(hero_id, stack_id):
		_hide_modal()
		_refresh()


func _apply_infusion(druid_id: String, target_id: String, stack_id: String, element: int) -> void:
	if session.infuse_card(druid_id, target_id, stack_id, element):
		_hide_modal()
		_refresh()
		return
	_hide_modal()
	_show_status("自然灌注未完成：请检查扎营点、目标牌和该牌是否已被元素灌注。")
	_refresh()


func _begin_event_option(option_id: String) -> void:
	if option_id == "leave":
		_resolve_event_selection(option_id, {})
		return
	var selection := session.get_event_selection(option_id)
	match str(selection.get("kind", "none")):
		"hero":
			_show_event_hero_choice(option_id, selection)
		"item":
			_show_event_item_choice(option_id, selection)
		"cards":
			_show_event_card_choice(option_id, selection)
		"nature":
			_show_event_nature_choice(option_id, selection)
		_:
			_resolve_event_selection(option_id, {})


func _prepare_event_modal(title: String, intro: String, wide := false) -> void:
	_open_modal(wide, wide)
	modal_title.text = title
	_clear_children(modal_body)
	event_card_controls.clear()
	event_nature_controls.clear()
	var intro_label := Label.new()
	intro_label.visible = not intro.is_empty()
	intro_label.text = intro
	intro_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro_label.add_theme_color_override("font_color", Color("#d7c797"))
	modal_body.add_child(intro_label)
	event_modal_feedback = Label.new()
	event_modal_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	event_modal_feedback.add_theme_color_override("font_color", Color("#d57568"))
	modal_body.add_child(event_modal_feedback)


func _show_event_hero_choice(option_id: String, selection: Dictionary) -> void:
	var preview := AdventureEventCurses.preview(run_state.floor_state.get_current_room(), option_id)
	_prepare_event_modal(str(selection.get("title", "选择角色")), "选定队员后立即生效。\n" + preview)
	for hero_data in selection.get("heroes", []):
		if not (hero_data is Dictionary):
			continue
		var entry := hero_data as Dictionary
		var button := Button.new()
		button.text = "%s · 生命 %d/%d · 诅咒区 %d" % [str(entry.get("name", "角色")), int(entry.get("health", 0)), int(entry.get("max_health", 0)), int(entry.get("reports", 0))]
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.disabled = not bool(entry.get("available", true))
		button.pressed.connect(_resolve_event_selection.bind(option_id, {"hero_id": str(entry.get("id", ""))}))
		modal_body.add_child(button)
	_add_modal_close_button()


func _show_event_item_choice(option_id: String, selection: Dictionary) -> void:
	_prepare_event_modal(selection.title, session.bag_summary() + "　·　选中一件后直接入包。")
	for item in selection.items:
		var row := HBoxContainer.new()
		row.add_child(FolioTrim.seal("flask", 42))
		var text := VBoxContainer.new()
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		text.add_child(MenuTheme.label(str(item.name), 20))
		var effect := MenuTheme.label(str(item.get("description", "")), 16)
		effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.add_child(effect)
		var take := MenuTheme.button("收入共享背包")
		take.disabled = not session.has_bag_space()
		take.pressed.connect(_resolve_event_selection.bind(option_id, {"item_path": item.path}))
		row.add_child(take)
		modal_body.add_child(row)
	_add_modal_close_button()


func _show_event_card_choice(option_id: String, selection: Dictionary) -> void:
	var preview := AdventureEventCurses.preview(run_state.floor_state.get_current_room(), option_id)
	_prepare_event_modal("选择同一名队员的 1 至 2 张牌", "", true)
	var cards := ACTION_LIST.new()
	cards.explain(preview)
	modal_body.add_child(cards)
	for entry: Dictionary in selection.get("heroes", []):
		var hero := _get_hero_state(entry.id)
		if hero == null:
			continue
		cards.heading("%s · 最多选择 %d 张" % [entry.name, entry.max_count])
		var controls: Array[Dictionary] = []
		var by_id := {}
		for stack in hero.deck:
			if stack != null:
				by_id[stack.stack_id] = stack
		for option: Dictionary in entry.cards:
			var stack := by_id.get(option.id) as CardStack
			if stack == null or stack.card_data == null:
				continue
			var check := CheckBox.new()
			controls.append({"button": check, "stack_id": stack.stack_id})
			cards.add_entry(check, stack.card_data, AdventureDeckView.infusion_note(hero, stack))
		event_card_controls[entry.id] = controls
	cards.finish()
	var confirm := MenuTheme.button("确认焚毁所选牌")
	FolioTrim.emphasize(confirm)
	confirm.pressed.connect(_confirm_event_cards.bind(option_id))
	modal_body.add_child(confirm)


func _confirm_event_cards(option_id: String) -> void:
	var selected_hero_id := ""
	var selected_stack_ids: Array[String] = []
	for hero_id in event_card_controls:
		var hero_selected: Array[String] = []
		for control_data in event_card_controls[hero_id]:
			var button := control_data.get("button") as CheckBox
			if button != null and button.button_pressed:
				hero_selected.append(str(control_data.get("stack_id", "")))
		if hero_selected.is_empty():
			continue
		if not selected_hero_id.is_empty():
			_set_event_feedback("只能选择同一名角色的牌。")
			return
		selected_hero_id = str(hero_id)
		selected_stack_ids = hero_selected
	if selected_stack_ids.size() < 1 or selected_stack_ids.size() > 2:
		_set_event_feedback("请选择 1 至 2 张牌。")
		return
	_resolve_event_selection(option_id, {"hero_id": selected_hero_id, "stack_ids": selected_stack_ids})


func _show_event_nature_choice(option_id: String, selection: Dictionary) -> void:
	_prepare_event_modal(str(selection.get("title", "大自然的恩惠")), "全队恢复 10% 生命。")
	for hero_data in selection.get("heroes", []):
		if not (hero_data is Dictionary):
			continue
		var hero := hero_data as Dictionary
		var row := HBoxContainer.new()
		var label := Label.new()
		label.text = str(hero.get("name", "角色"))
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		var options := OptionButton.new()
		for choice_data in hero.get("choices", []):
			if choice_data is Dictionary:
				options.add_item(str(choice_data.get("label", "处理诅咒")))
				options.set_item_metadata(options.item_count - 1, str(choice_data.get("id", "")))
		if options.item_count == 0:
			options.add_item("没有可处理的业或报")
			options.set_item_metadata(0, "")
			options.disabled = true
		row.add_child(options)
		event_nature_controls[str(hero.get("id", ""))] = options
		modal_body.add_child(row)
	var confirm := Button.new()
	confirm.text = "确认接受恩惠"
	confirm.pressed.connect(_confirm_event_nature.bind(option_id))
	modal_body.add_child(confirm)
	_add_modal_close_button()


func _confirm_event_nature(option_id: String) -> void:
	var actions := {}
	for hero_id in event_nature_controls:
		var options := event_nature_controls[hero_id] as OptionButton
		actions[hero_id] = str(options.get_item_metadata(options.selected)) if options != null and options.item_count > 0 else ""
	_resolve_event_selection(option_id, {"curse_actions": actions})


func _resolve_event_selection(option_id: String, selection: Dictionary) -> void:
	var room := run_state.floor_state.get_current_room()
	var event_title := str(session.get_event_definition(room).get("title", "事件"))
	var result := session.resolve_current_event(option_id, selection)
	if bool(result.get("battle", false)):
		return
	if not bool(result.get("ok", false)):
		_set_event_feedback(str(result.get("message", "当前无法执行该选择。")))
		return
	_refresh()
	if bool(result.get("pending_event_reward", false)):
		_show_event_battle_reward_modal()
		return
	_show_event_result(event_title, str(result.get("message", "事件完成结算。")), bool(result.get("completed", false)))


func _show_event_result(event_title: String, message: String, completed: bool) -> void:
	_open_modal()
	modal_title.text = "%s · %s" % [event_title, "结算完成" if completed else "暂缓处理"]
	_clear_children(modal_body)
	modal_body.add_child(AdventureChapterArt.skyline(run_state.floor_index + 1, 156))
	var label := Label.new()
	label.text = message
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 17)
	modal_body.add_child(label)
	var close_button := Button.new()
	close_button.text = "返回地图"
	close_button.pressed.connect(_hide_modal)
	modal_body.add_child(close_button)


func _set_event_feedback(message: String) -> void:
	if event_modal_feedback != null and is_instance_valid(event_modal_feedback):
		event_modal_feedback.text = message
	else:
		_show_status(message)


func _show_event_battle_reward_modal() -> void:
	if session.has_pending_event_reward():
		_open_reward_screen(true)


func _enter_next_floor() -> void:
	if session.enter_next_floor():
		selected_room_id = session.current_run.floor_state.current_room_id
		_hide_modal()
		_refresh()


func _start_new_run() -> void:
	if not _can_start_new_demo():
		_show_status("冒险服务尚未就绪。")
		return
	var seed_value := int(seed_edit.text) if seed_edit.text.is_valid_int() else 0
	_show_new_run_confirmation(seed_value)


func _start_random_run() -> void:
	if not _can_start_new_demo():
		_show_status("冒险服务尚未就绪。")
		return
	_show_new_run_confirmation(0)


func _on_enemy_health_percent_changed(value: float) -> void:
	if syncing_enemy_health_control or session == null:
		return
	session.set_enemy_health_percent(roundi(value))


func _show_new_run_confirmation(seed_value: int) -> void:
	_open_modal()
	modal_title.text = "开始新冒险"
	_clear_children(modal_body)
	var label := Label.new()
	label.text = "当前进度及备份（含不兼容存档）将被删除，此操作不可恢复。%s" % ("" if seed_value == 0 else "\n新冒险种子：%d" % seed_value)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	modal_body.add_child(label)
	var confirm := Button.new()
	confirm.text = "确认覆盖"
	confirm.pressed.connect(_confirm_new_run.bind(seed_value))
	modal_body.add_child(confirm)
	_add_modal_close_button()


func _confirm_new_run(seed_value: int) -> void:
	var result := session.start_new_game(seed_value, true)
	if not result.ok:
		_show_status(result.message)
		return
	run_state = session.current_run
	selected_room_id = run_state.floor_state.current_room_id
	_hide_modal()
	_refresh()


func _show_start_required() -> void:
	if modal_layer == null:
		return
	var load_status := session.save_store.load_status
	var description := "当前新存档无法继续加载。"
	if load_status == AdventureSaveSchema.LoadStatus.UNSUPPORTED_SCHEMA:
		description = "存档版本不兼容，无法继续；仍可开始新冒险。"
	elif load_status == AdventureSaveSchema.LoadStatus.LEGACY_SAVE_DETECTED:
		description = "检测到旧版存档，无法继续；仍可开始新冒险。"
	elif load_status == AdventureSaveSchema.LoadStatus.CORRUPT_SAVE:
		description = "当前新存档损坏且没有可用备份；可开始一个全新的 Demo。"
	description += "\n确认开始前不会删除现有进度。"
	_show_simple_modal(
		"需要开始新的冒险",
		description,
		"开始新的 Demo",
		_begin_new_run_from_gate
	)


func _begin_new_run_from_gate() -> void:
	_show_new_run_confirmation(0)


func _can_start_new_demo() -> bool:
	return session != null and session.save_store != null


func _copy_seed() -> void:
	if run_state == null:
		_show_status("尚未开始可复制种子的冒险。")
		return
	DisplayServer.clipboard_set(str(run_state.run_seed))
	_show_status("种子已复制。")


func _open_modal(close_to_map: bool = false, wide: bool = false) -> void:
	_modal_close_to_map = close_to_map
	_wide_modal = wide
	_layout_modal()
	modal_footer_button.text = "关闭" if close_to_map else "保存并回到主菜单"
	menu_return_feedback.text = ""
	modal_scroll.scroll_vertical = 0
	if not modal_layer.visible:
		FolioMotion.reveal(modal_panel, 0.13)
	modal_layer.visible = true


func _layout_modal() -> void:
	if modal_panel == null:
		return
	modal_panel.custom_minimum_size = Vector2(
		minf(1000 if _wide_modal else 832, size.x - 48),
		minf(760 if _wide_modal else 604, size.y - 48)
	)


func _on_modal_footer_pressed() -> void:
	if _modal_close_to_map:
		_close_browser()
	else:
		_return_to_main_menu()


# Modal dismissal must run before GUI controls consume ui_cancel.
func _input(event: InputEvent) -> void:
	if modal_layer != null and modal_layer.visible and _modal_close_to_map and event.is_action_pressed("ui_cancel"):
		_close_browser()
		get_viewport().set_input_as_handled()


func _close_browser() -> void:
	_hide_modal()
	if _resume_reward_gear:
		_resume_reward_gear = false
		if session.has_pending_reward() or session.has_pending_event_reward():
			reward_screen.resume_equipment()
			return
	_show_pending_state()


func _hide_modal() -> void:
	modal_layer.visible = false


func _show_status(message: String) -> void:
	if status_label != null:
		status_label.text = message


func _hero_name(hero_id: String) -> String:
	for hero in run_state.party:
		if hero != null and hero.adventure_character_id == hero_id:
			return hero.get_character_name()
	return "未知角色"


func _get_hero_state(hero_id: String) -> CharacterState:
	for hero in run_state.party:
		if hero != null and hero.adventure_character_id == hero_id:
			return hero
	return null


func _first_hero_id_for_class(card_class: int) -> String:
	for hero in run_state.party:
		if hero != null and hero.character_data != null and hero.character_data.character_class == card_class:
			return hero.adventure_character_id
	return ""


func _top_label() -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 17)
	return label


func _clear_children(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
