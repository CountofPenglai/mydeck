extends Control
class_name AdventureMapScene

const Folio := preload("res://scripts/adventure/adventure_folio.gd")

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
var corruption_label: Label
var danger_label: Label
var seed_edit: LineEdit
var enemy_health_spin_box: SpinBox
var _notice: Label
var _notice_fade: Tween
var map_view: AdventureMapView
var detail_title: Label
var detail_body: RichTextLabel
var action_list: VBoxContainer
var party_list: HBoxContainer
var modal_layer: ColorRect
var modal_title: Label
var _member_tabs: HBoxContainer
var _page_icon: TextureRect
var modal_body: VBoxContainer
const ACTION_LIST := preload("res://scripts/adventure/adventure_card_list.gd")
const INVENTORY_VIEW := preload("res://scripts/adventure/adventure_inventory_view.gd")
const MARKET := preload("res://scripts/adventure/adventure_shop_shelf.gd")
var market: MARKET
var _resume_offer := -1
var inventory_hero_id: String = ""
var _bag_offset := 0
var _bag_filter := 0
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
	session.operation_failed.connect(_show_status)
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
	_build_modal_layer()
	_notice = Folio.label("", 16, Color("ffdfaa"))
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.add_theme_stylebox_override("normal", Folio.plate(Color("33231afa"), MenuTheme.ACCENT, 10))
	_notice.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_notice.offset_left = -220
	_notice.offset_right = 220
	_notice.offset_top = 72
	_notice.hide()
	_notice.z_index = 10
	add_child(_notice)
	resized.connect(_fit_travel_bar)
	_fit_travel_bar()


func _fit_travel_bar() -> void:
	var compact := size.x < 1190
	if compact == _compact_party:
		return
	_compact_party = compact
	floor_label.custom_minimum_size.x = 132 if compact else 212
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
	floor_label.custom_minimum_size.x = 212
	row.add_child(floor_label)
	gold_label = _top_label()
	camp_label = _top_label()
	corruption_label = _top_label()
	corruption_label.mouse_filter = Control.MOUSE_FILTER_PASS
	corruption_label.tooltip_text = "全队共用，跨章保留。初始为 %d。\n打出永久诅咒后，战后每张 +1。祭坛净化每张 −1。\n低腐化 0–%d　中腐化 %d–%d　高腐化 %d–%d\n问号战斗概率分别修正 −5、0、+5 个百分点。" % [
		PartyRunState.START_CORRUPTION, PartyRunState.LOW_CORRUPTION_MAX, PartyRunState.LOW_CORRUPTION_MAX + 1,
		PartyRunState.HIGH_CORRUPTION_MIN - 1, PartyRunState.HIGH_CORRUPTION_MIN, PartyRunState.MAX_CORRUPTION]
	danger_label = _top_label()
	row.add_child(FolioTrim.seal("gold", 26))
	row.add_child(gold_label)
	var chest := TextureRect.new()
	chest.texture = preload("res://assets/art/adventure/hex_tiles/symbols/chest.svg")
	chest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	chest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	chest.custom_minimum_size.x = 29
	row.add_child(chest)
	row.add_child(camp_label)
	row.add_child(corruption_label)
	row.add_child(FolioTrim.seal("danger", 26))
	row.add_child(danger_label)
	danger_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	danger_label.mouse_filter = Control.MOUSE_FILTER_PASS
	danger_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	danger_label.add_theme_color_override("font_color", Color("f7ac8a"))
	_build_itinerary()
	var options := Folio.command("旅程设置", func() -> void: itinerary.popup_centered(Vector2i(480, 310)), 0)
	row.add_child(options)
	var menu_button := Folio.command("保存并返回标题", _return_to_main_menu, 1)
	menu_button.name = "MainMenuButton"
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
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 12)
	stack.add_child(heading)
	_page_icon = Folio.seal(Folio.Seal.TREE, 40)
	heading.add_child(_page_icon)
	modal_title = MenuTheme.label("", 25)
	modal_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	modal_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(modal_title)
	_member_tabs = HBoxContainer.new()
	_member_tabs.custom_minimum_size.x = 354
	heading.add_child(_member_tabs)
	var scroll := ScrollContainer.new()
	modal_scroll = scroll
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(scroll)
	modal_body = VBoxContainer.new()
	modal_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modal_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	modal_body.add_theme_constant_override("separation", 7)
	scroll.add_child(modal_body)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 15)
	stack.add_child(footer)
	footer.add_child(Folio.rule())
	modal_footer_button = Folio.action("保存并回到主菜单", _on_modal_footer_pressed, 36)
	modal_footer_button.name = "ModalMainMenuButton"
	modal_footer_button.custom_minimum_size.x = 172
	footer.add_child(modal_footer_button)
	footer.add_child(Folio.rule())
	menu_return_feedback = Label.new()
	menu_return_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	menu_return_feedback.hide()
	stack.add_child(menu_return_feedback)


func _return_to_main_menu() -> void:
	if navigation == null:
		return
	var result := navigation.return_to_menu(false)
	if not result.ok:
		if reward_screen != null and reward_screen.visible:
			reward_screen.feedback.text = result.message
		elif modal_layer.visible:
			menu_return_feedback.text = result.message
			menu_return_feedback.show()
		else:
			_show_status(result.message)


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
	camp_label.text = "宝箱 %d / 3" % AdventureRevealService.chest_count(run_state.floor_state)
	var band := run_state.corruption_band()
	corruption_label.text = "%s腐化 %d/%d" % [["低", "中", "高"][band], run_state.corruption, PartyRunState.MAX_CORRUPTION]
	corruption_label.add_theme_color_override("font_color", [Color("a5dcca"), Color("e7d6ad"), Color("ed9db2")][band])
	var danger := run_state.floor_state.danger
	danger_label.text = "危险 %d/%d" % [danger, AdventureDangerService.LIMIT]
	if danger == AdventureDangerService.LIMIT:
		danger_label.text += " · 新格将遭拦截"
	elif danger > AdventureDangerService.LIMIT:
		danger_label.text += " · 强敌拦截"
	var curses := run_state.floor_state.danger_curses
	if not curses.is_empty():
		danger_label.text += " · 受咒 %d" % curses.size()
	var remaining := AdventureTravelService.remaining_to_boss(run_state.floor_state)
	danger_label.tooltip_text = "%s\n危险 4 / 8 / 12 / 16 时，敌人生命与伤害分别提高 10%% / 20%% / 40%% / 60%%。\n超过 16 后，新格只会遇到强敌，营地和首领照常。已访问地点仍可返回。" % danger_label.text
	danger_label.tooltip_text += "\n每档新增一种本层诅咒，强化每战的核心敌人，含首领。首次胜利后掉落，超限拦截顺延。"
	for i in curses.size():
		var id := curses[i]
		var reward := " · 待掉落" if i >= run_state.floor_state.offered_curse_count else ""
		danger_label.tooltip_text += "\n%s%s　%s" % [CurseCatalog.find(id).display_name, reward, EnemyCurseRules.EFFECTS[id]]
	if remaining >= 0:
		danger_label.tooltip_text += "\n到首领至少还需探索 %d 格，预计危险至少为 %d。" % [remaining, danger + remaining]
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
	if not room.visited and (not room.content_revealed or not room.is_combat_room()):
		var arrival := AdventureDangerService.arrival_danger(run_state.floor_state, room)
		if AdventureDangerService.gains_curse(run_state.floor_state, arrival):
			lines.append("[color=#f7ac8a]危险升至 %d，新增一种诅咒。若在此处战斗，立即生效。[/color]" % arrival)
	if presentation.current and room.room_type == AdventureEnums.RoomType.START:
		lines.append("沿河岸前进，寻找穿过隘口的路。" if run_state.floor_index == 0 else "「最后一名伤员撤出前，灰垒不得撤防。」\n城门上仍贴着联军的最后一道军令。")
		lines.append("\n[color=#edc276]首次探索[/color]　危险 +1")
		lines.append("沿原路折返不增加危险。")
	if room.room_type == AdventureEnums.RoomType.BOSS_BATTLE or presentation.current:
		var remaining := AdventureTravelService.remaining_to_boss(run_state.floor_state)
		if remaining > 0:
			lines.append("[color=#edc276]距首领至少还需探索 %d 格[/color]" % remaining)
	if presentation.overrun:
		if room.completed:
			lines.append("拦截的强敌已被击败，原地点不再可用。")
		else:
			lines.append("[color=#f7ac8a]危险超过 %d，强敌拦截。[/color]\n胜利仅得 %d 金币，奇物效果保留。没有卡牌、装备、消耗品或诅咒奖励。" % [AdventureDangerService.LIMIT, AdventureDangerService.OVERRUN_GOLD])
			_append_encounter_preview(lines, room)
	elif room.room_type == AdventureEnums.RoomType.SHELTER:
		lines.append(AdventureCamp.BENEFITS[room.shelter_type])
		if room.camp_visit_closed:
			lines.append("营地已关闭。")
		elif room.rest_used:
			lines.append("全队已休息 · 还可行动 %d 次。" % AdventureCamp.remaining(room))
			if room.runtime_data.has("received"):
				lines.append("已领取 " + ChapterChoices.describe(room.runtime_data.received))
		else:
			lines.append("全队休息恢复 %d%% 最大生命，领取一次专属奖励，共用三次行动。" % (30 + int(AdventureCurios.powers(run_state).get("rest", 0))))
		if not room.camp_visit_closed:
			lines.append("调药和加工不消耗行动。离开后剩余次数作废。")
	elif room.back_type == AdventureEnums.BackType.MYSTERY and not room.visited and (not room.content_revealed or room.room_type == AdventureEnums.RoomType.MYSTERY):
		if room.scouted:
			lines.append("已侦查。随机事件，跳过普通战斗判定。")
		else:
			lines.append("可能藏有宝箱或黑市。否则遭遇事件或战斗。\n当前普通战斗概率 %d%%" % run_state.floor_state.battle_chance(run_state.corruption_band()))
	elif not room.content_revealed:
		lines.append("\n抵达后揭示。")
	elif room.is_combat_room():
		_append_encounter_preview(lines, room)
	elif room.room_type == AdventureEnums.RoomType.SHOP:
		if room.is_black_market():
			lines.append("奇物、史诗装备与秘传药剂。")
			if AdventureShopService.bargain_curse(room):
				lines.append("[color=#f7ac8a]受咒换半价 · 限一次[/color]")
		else:
			lines.append("队员卡牌、装备与药水。")
	elif room.room_type == AdventureEnums.RoomType.CHEST:
		var prize := "本章装备一件"
		if AdventureRevealService.chest_count(run_state.floor_state) == 2:
			prize = "史诗装备一件" if run_state.floor_index == 0 else "史诗装备二选一"
		lines.append("宝箱已开启。" if room.completed else "打开宝箱，获得%s和 %d 金币。" % [prize, AdventureRewardService.CHEST_GOLD + int(AdventureCurios.powers(run_state).get("chest", 0))])
	elif room.room_type == AdventureEnums.RoomType.ALTAR:
		if room.completed:
			lines.append("祭坛已摧毁。")
		else:
			var number := AdventureAltarService.next_number(room)
			lines.append("\n第 %d 次净化  ·  常规代价 %d 生命\n%s。" % [number, AdventureAltarService.health_cost(number), AdventureAltarService.purification_preview(run_state)])
			lines.append("本图替代净化还可使用 %d 次。" % AdventureAltarService.alternatives_left(run_state, room))
			if number == 1:
				lines.append("首次净化前可以摧毁祭坛，让一名队员获得两张随机诅咒。")
	elif room.room_type == AdventureEnums.RoomType.EVENT:
		var event := session.get_event_definition(room)
		lines.append("[color=#b9aa83]风险[/color]  %s" % str(event.get("risk", "未知")))
		lines.append("[color=#b9aa83]回报[/color]  %s" % str(event.get("reward", "未知")))
		lines.append("\n%s" % str(event.get("summary", "")))
		var rules := str(event.get("rules", ""))
		if not rules.is_empty():
			lines.append("\n[color=#e3cc9b]%s[/color]" % rules)
		_append_encounter_preview(lines, room)
		if presentation.current and room.runtime_data.has("outcome"):
			lines.append("[color=#e7c786]守军已被击败。[/color]")
	if displayed_room_id == selected_room_id:
		if not presentation.current:
			if steps > 0:
				lines.append("折返　危险不变" if room.visited else "首次探索　危险 +1")
				_add_action("前往此处", _move_to_selected)
			else:
				lines.append("暂不可达。")
		elif room.is_overrun():
			if not room.completed:
				_add_action("开始战斗", _start_battle)
		elif room.content_revealed and (not room.completed or room.room_type in [AdventureEnums.RoomType.SHELTER, AdventureEnums.RoomType.SHOP]):
			_build_current_room_actions(room)
	if presentation.current:
		var waiting: Array = room.runtime_data.get("waiting", [])
		for path in waiting:
			var name := (load(path) as ItemData).item_name
			_add_action("领取 " + name, _collect.bind(path, false), not session.has_bag_space(), ChapterChoices.describe(path))
			_add_action("放弃 " + name, _collect.bind(path, true))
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
			for stack in session.deliverable_items():
				_add_action("交付%s · 选择装备" % stack.item_data.item_name, _begin_item_delivery.bind(stack.stack_id), false, stack.item_data.description)
			_offer_buttons(room)
			if not _first_hero_id_for_class(CardEnums.CardClass.DRUID).is_empty():
				_add_action("德鲁伊 · 自然灌注", _show_infusion_cards, AdventureCamp.remaining(room) == 0 or AdventureCamp.used(room, "infusion"))
			if AdventureSalvageService.warrior(run_state) != null:
				_add_action("战士 · 废料加工（%d）" % run_state.scrap, _show_workbench)
			if not _first_hero_id_for_class(CardEnums.CardClass.RANGER).is_empty():
				_add_action("游侠 · 调制药水", _show_brewing)
		AdventureEnums.RoomType.SHOP:
			_build_shop_actions()
		AdventureEnums.RoomType.EVENT:
			_offer_buttons(room)


func _offer_buttons(room: AdventureRoomState) -> void:
	for offer in session.get_current_event_options(room):
		_add_action(offer.label, _begin_event_option.bind(offer.id), not offer.available, offer.preview + "\n" + offer.reason)


func _collect(path: String, abandon: bool) -> void:
	if session.take_waiting(path, abandon):
		_refresh()
	else:
		_show_status("请先整理背包。")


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
		var remaining := stock.filter(func(entry: Dictionary) -> bool: return not entry.sold)
		var first := stock.find_custom(func(entry: Dictionary) -> bool: return not entry.sold and entry.kind == "relic")
		if first < 0:
			first = stock.find(remaining[0]) if not remaining.is_empty() else 0
		_add_action("浏览货架  ·  %d 件" % remaining.size(), _open_market.bind(first))
	var room := run_state.floor_state.get_current_room()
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
	_browser_heading("天赋树", Folio.Seal.TREE, hero, _show_talents)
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
	_browser_heading("诅咒区", Folio.Seal.CURSE, hero, _show_curse_zone)
	_clear_children(modal_body)
	var overview := HBoxContainer.new()
	overview.add_theme_constant_override("separation", 19)
	modal_body.add_child(overview)
	overview.add_child(Folio.label("诅咒进度 %d" % hero.curse_progress, 17, Folio.CORAL))
	overview.add_child(Folio.label("祝福进度 %d" % hero.blessing_progress, 17, Folio.JADE))
	if not hero.pending_talent_routes.is_empty():
		overview.add_child(Folio.label("待选天赋 %d 层" % hero.pending_talent_routes.size(), 17, Folio.GOLD))
	overview.add_child(Folio.rule())
	overview.add_child(Folio.label("已生效的报 %d" % hero.get_active_curses().size(), 17))
	overview.tooltip_text = "打出业，战后全队腐化 +1。净化业，全队腐化 −1。\n报从下一场战斗起持续到本局结束。"
	if hero.curse_instances.is_empty():
		var empty := VBoxContainer.new()
		empty.alignment = BoxContainer.ALIGNMENT_CENTER
		empty.size_flags_vertical = SIZE_EXPAND_FILL
		empty.add_theme_constant_override("separation", 16)
		modal_body.add_child(empty)
		var seal := Folio.seal(Folio.Seal.CURSE, 132)
		seal.modulate = Color("cebb9aab")
		empty.add_child(seal)
		var caption := Folio.label("尚未获得诅咒", 18, MenuTheme.MUTED)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.add_child(caption)
		return
	for curse in hero.curse_instances:
		if curse != null and curse.definition != null:
			modal_body.add_child(InspectionLeaf.curse_entry(curse))


func _browser_heading(title: String, icon: int, hero: CharacterState, select: Callable) -> void:
	modal_title.text = title
	_page_icon.texture = Folio.tile(Folio.SEALS, icon)
	_page_icon.show()
	_member_tabs.show()
	Folio.member_tabs(_member_tabs, run_state.party, hero, select)


func _show_deck(hero_id: String) -> void:
	var hero := _get_hero_state(hero_id)
	if hero == null:
		return
	_open_modal(true, true)
	_browser_heading("%s · 当前卡组" % hero.get_character_name(), Folio.Seal.DECK, hero, _show_deck)
	_clear_children(modal_body)
	var deck_view := DECK_VIEW.new()
	modal_body.add_child(deck_view)
	deck_view.bind_hero(hero)


func _show_inventory(hero_id: String) -> void:
	inventory_hero_id = hero_id
	_bag_offset = 0
	_bag_filter = 0
	_refresh_inventory_modal()


func _refresh_inventory_modal() -> void:
	var hero := _get_hero_state(inventory_hero_id)
	if hero == null:
		_close_browser()
		return
	_open_modal(true, true)
	modal_title.text = "装备与背包"
	_page_icon.texture = Folio.tile(Folio.SEALS, Folio.Seal.BAG)
	_page_icon.show()
	_clear_children(modal_body)
	var view := INVENTORY_VIEW.new()
	modal_body.add_child(view)
	view.bind(session, hero, _bag_offset, _bag_filter)
	view.wearer_changed.connect(func(id: String) -> void:
		inventory_hero_id = id
		_bag_filter = view.category
		_bag_offset = view.bag_scroll.scroll_vertical
		_refresh_inventory_modal()
	)
	view.inspect.connect(func(gear: EquipmentData, modifiers: Dictionary) -> void:
		_bag_filter = view.category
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
	row.add_child(Folio.action("返回", _refresh_inventory_modal, 36))


func _show_pending_state() -> void:
	if run_state.run_failed:
		_show_simple_modal("冒险失败", "小队已经覆灭。", "以同一种子重开", session.restart_same_seed)
	elif session.has_pending_reward():
		_show_reward_modal()
	elif session.has_pending_event_reward():
		_show_event_battle_reward_modal()
	elif run_state.run_complete:
		_show_simple_modal("远征告捷", "大教堂里终于安静了。山间的救护道通往边境的净化据点，旧军道却一直伸向战场深处。\n\n本次远征到此结束。", "关闭", _hide_modal)
	elif run_state.pending_transaction != null and run_state.pending_transaction.transaction_type == AdventureEnums.TransactionType.BATTLE:
		_show_simple_modal("战斗待处理", "遭遇已经锁定，继续后不会重新生成敌群。", "进入战斗", session.resume_pending_battle)
	elif bool(run_state.adventure_flags.get("interfloor_camp", false)):
		_show_simple_modal("层间营地", "队伍将在离开时恢复 25% 最大生命。", "进入下一层", _enter_next_floor)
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
	_open_market(0)
	market._toggle_removal()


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
	Folio.style(button, action_list.get_child_count() == 0)
	button.add_theme_font_override("font", MenuTheme.titles())
	button.add_theme_font_size_override("font_size", 17)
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
	else:
		_show_status(str(result.get("message", "当前无法前往该地点。")))


func _start_battle() -> void:
	session.start_current_battle()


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
		var suffix := " · " + str(enemy.curse_label) if enemy.empowered else ""
		var damage := int(enemy.get("damage_bonus_percent", 0))
		var boost := " · 伤害合计 +%d%%" % damage if damage > 0 else ""
		lines.append("• %s %s  HP %d%s%s" % [enemy.rank, enemy.name, enemy.max_health, boost, suffix])
		for id in enemy.passives:
			lines.append("　%s　%s" % [CurseCatalog.find(id).display_name, EnemyCurseRules.EFFECTS[id]])


func _begin_item_delivery(stack_id: String) -> void:
	var result := session.begin_item_delivery(stack_id)
	if not bool(result.get("ok", false)):
		_show_status(str(result.get("message", "当前无法交付道具。")))
		return
	_show_event_battle_reward_modal()


func _open_market(index: int) -> void:
	_hide_modal()
	_clear_children(modal_body)
	_modal_close_to_map = true
	modal_layer.show()
	modal_panel.hide()
	market = MARKET.new()
	modal_layer.add_child(market)
	market.leave.connect(_close_browser)
	market.open_bag.connect(_open_market_bag)
	market.open(session, index)


func _open_market_bag(index: int) -> void:
	_resume_offer = index
	_hide_modal()
	_show_inventory(session.shared_bag().adventure_character_id)


func _apply_infusion(druid_id: String, target_id: String, stack_id: String, element: int) -> void:
	if session.infuse_card(druid_id, target_id, stack_id, element):
		_hide_modal()
		_refresh()
		return
	_hide_modal()
	_show_status("自然灌注未完成：请检查剩余行动、目标牌和该牌是否已被元素灌注。")
	_refresh()


func _begin_event_option(id: String, picks: Array = []) -> void:
	var room := run_state.floor_state.get_current_room()
	var menu := ChapterChoices.new(run_state, room)
	var option := menu.find(id)
	if option.is_empty() or not option.available:
		_show_status("该选择已不可用。")
		return
	var intro := str(option.preview)
	if id in ["stitch", "receive"] and room.scouted:
		intro += "\n" + AdventureEventCurses.preview(room, id)
	for i in picks.size():
		var found := false
		for entry in menu.entries(option.steps[i], picks.slice(0, i), id):
			if entry.id == picks[i]:
				intro += "\n已选　" + str(entry.label)
				found = true
				break
		if not found:
			_hide_modal()
			return
	_prepare_event_modal(option.label, intro, true)
	if picks.size() < option.steps.size():
		var step := str(option.steps[picks.size()])
		var rows := menu.entries(step, picks, id)
		var prompts := {"hero": "选择队员", "check": "选择出手者", "basic": "选择要交出的消耗品", "gear": "选择要交出的装备", "curio": "选择要交出的奇物", "card": "选择要移除的牌", "basic_card": "选择要换掉的牌", "rare": "选择替代牌"}
		modal_body.add_child(MenuTheme.label("当前没有符合条件的目标。" if rows.is_empty() else prompts.get(step, "选择一项"), 18))
		for entry in rows:
			var button := MenuTheme.button(entry.label)
			button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			button.custom_minimum_size.y = 50
			button.pressed.connect(_begin_event_option.bind(id, picks + [entry.id]))
			modal_body.add_child(button)
	else:
		var confirm := MenuTheme.button("确认 · " + str(option.label))
		FolioTrim.emphasize(confirm)
		confirm.pressed.connect(_resolve_event_selection.bind(id, picks))
		modal_body.add_child(confirm)
	if not picks.is_empty():
		var back := MenuTheme.button("重新选择")
		back.pressed.connect(_begin_event_option.bind(id, picks.slice(0, -1)))
		modal_body.add_child(back)


func _prepare_event_modal(title: String, intro: String, wide := false) -> void:
	_open_modal(wide, wide)
	modal_title.text = title
	_clear_children(modal_body)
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


func _resolve_event_selection(id: String, picks: Array) -> void:
	var room := run_state.floor_state.get_current_room()
	var title := AdventureMapPresentation.for_room(run_state.floor_state, room, selected_room_id).title as String
	var result := session.resolve_current_event(id, picks)
	if not result.ok:
		_set_event_feedback(result.message)
		return
	if result.get("battle", false):
		return
	_refresh()
	if session.has_pending_reward():
		_hide_modal()
		_show_reward_modal()
		return
	_show_event_result(title, result.message, result.completed)


func _show_event_result(event_title: String, message: String, completed: bool) -> void:
	_open_modal(true)
	modal_title.text = "%s · %s" % [event_title, "结算完成" if completed else "行动结果"]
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
	_clear_children(_member_tabs)
	_member_tabs.hide()
	_page_icon.hide()
	menu_return_feedback.hide()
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
		minf(1060 if _wide_modal else 832, size.x - 48),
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
		if market != null:
			market.back()
		else:
			_close_browser()
		get_viewport().set_input_as_handled()


func _close_browser() -> void:
	_hide_modal()
	if _resume_offer >= 0:
		var offer := _resume_offer
		_resume_offer = -1
		_open_market(offer)
		return
	if _resume_reward_gear:
		_resume_reward_gear = false
		if session.has_pending_reward() or session.has_pending_event_reward():
			reward_screen.resume_equipment()
			return
	_show_pending_state()


func _hide_modal() -> void:
	modal_layer.visible = false
	if market != null:
		market.hide()
		market.queue_free()
		market = null
		modal_panel.show()


func _show_status(message: String) -> void:
	if _notice == null or message.is_empty():
		return
	if _notice_fade and _notice_fade.is_valid():
		_notice_fade.kill()
	_notice.text = message
	_notice.size.y = 0
	_notice.modulate.a = 1
	_notice.show()
	_notice_fade = _notice.create_tween()
	_notice_fade.tween_interval(3.2)
	_notice_fade.tween_property(_notice, "modulate:a", 0.0, FolioMotion.duration(0.24))
	_notice_fade.tween_callback(_notice.hide)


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
	label.add_theme_font_override("font", MenuTheme.numbers())
	label.add_theme_font_size_override("font_size", 17)
	return label


func _clear_children(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
