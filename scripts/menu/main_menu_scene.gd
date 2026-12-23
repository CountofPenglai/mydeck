extends Control
class_name MainMenuScene

var session: AdventureSessionService
var navigation: GameNavigationService
var new_game_confirmation: ConfirmationDialog
var start_button: Button
var continue_button: Button
var encyclopedia_button: Button
var settings_button: Button
var status_label: Label
var summary_label: Label
var register_button: Button
var painting: TextureRect
var _party: Array[ExpeditionMember] = []
var _seed := 0
var home: Control
var page: Control


func _ready() -> void:
	if session == null:
		session = get_node_or_null("/root/AdventureSession") as AdventureSessionService
	if navigation == null:
		navigation = get_node_or_null("/root/GameNavigation") as GameNavigationService
	theme = MenuTheme.create_theme()
	painting = MenuTheme.background(self)
	FolioMotion.set_title(true)
	_build_home()
	new_game_confirmation = ConfirmationDialog.new()
	new_game_confirmation.title = "开始新的冒险"
	new_game_confirmation.dialog_text = "开始新冒险将删除当前进度及其备份（含不兼容存档），此操作不可恢复。是否继续？"
	new_game_confirmation.ok_button_text = "开始新冒险"
	new_game_confirmation.cancel_button_text = "保留进度"
	new_game_confirmation.confirmed.connect(_confirm_start)
	add_child(new_game_confirmation)
	if session != null:
		session.state_changed.connect(refresh_state)
	if navigation != null:
		navigation.transition_changed.connect(refresh_state)
	refresh_state()
	(continue_button if not continue_button.disabled else register_button).grab_focus()


func _exit_tree() -> void:
	FolioMotion.set_title(false)


func _build_home() -> void:
	home = Control.new()
	add_child(home)
	home.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := TextureRect.new()
	var fade := GradientTexture2D.new()
	fade.gradient = Gradient.new()
	fade.gradient.offsets = PackedFloat32Array([0.0, 0.25, 0.55, 1.0])
	fade.gradient.colors = PackedColorArray([Color("080f19a0"), Color("0b131d83"), Color.TRANSPARENT, Color.TRANSPARENT])
	fade.fill_to = Vector2.RIGHT
	shade.texture = fade
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	home.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	home.add_child(preload("res://scripts/menu/twilight_air.gd").new())
	var stack := VBoxContainer.new()
	home.add_child(stack)
	stack.set_anchor(SIDE_LEFT, 0.2)
	stack.set_anchor(SIDE_RIGHT, 0.2)
	stack.set_anchor(SIDE_TOP, 0.5)
	stack.set_anchor(SIDE_BOTTOM, 0.5)
	stack.offset_left = -180
	stack.offset_right = 180
	stack.offset_top = -300
	stack.offset_bottom = 300
	stack.add_theme_constant_override("separation", 5)
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.add_child(preload("res://scripts/menu/twilight_emblem.gd").new())
	var title := MenuTheme.label("黄 昏 带", 78)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", Color("ffe1a1"))
	title.add_theme_color_override("font_shadow_color", Color("170e09e0"))
	title.add_theme_constant_override("shadow_offset_y", 5)
	title.add_theme_constant_override("shadow_outline_size", 6)
	stack.add_child(title)
	var rule := MenuTheme.label("◆     T W I L I G H T    B E L T     ◆", 15)
	rule.add_theme_font_override("font", MenuTheme.titles())
	rule.add_theme_color_override("font_color", MenuTheme.ACCENT)
	rule.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(rule)
	var space := Control.new()
	space.custom_minimum_size.y = 32
	stack.add_child(space)
	continue_button = _button(stack, "继续旅程", "ContinueGameButton")
	register_button = _button(stack, "新的冒险", "PartyRegisterButton")
	start_button = _button(stack, "快速启程", "StartGameButton")
	register_button.tooltip_text = "为新冒险改名、分配属性，或指定地图种子"
	encyclopedia_button = _button(stack, "卡牌图鉴", "CardEncyclopediaButton")
	settings_button = _button(stack, "设　　置", "SettingsButton")
	var quit_button := _button(stack, "退出游戏", "QuitGameButton")
	start_button.pressed.connect(_quick_start)
	register_button.pressed.connect(_open_register)
	continue_button.pressed.connect(func() -> void: _show_result(navigation.continue_game()))
	quit_button.pressed.connect(func() -> void: get_tree().quit())
	encyclopedia_button.pressed.connect(func() -> void: _open_page(preload("res://scenes/ui/card_encyclopedia.tscn"), encyclopedia_button))
	settings_button.pressed.connect(func() -> void: _open_page(preload("res://scenes/ui/settings_panel.tscn"), settings_button))
	var journey := VBoxContainer.new()
	home.add_child(journey)
	journey.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	journey.offset_right = -44
	journey.offset_left = -560
	journey.offset_top = -160
	journey.offset_bottom = -32
	journey.alignment = BoxContainer.ALIGNMENT_END
	summary_label = MenuTheme.label("", 19)
	status_label = MenuTheme.label("", 16)
	status_label.name = "StatusLabel"
	for item in [summary_label, status_label]:
		item.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		item.add_theme_color_override("font_outline_color", Color("0f161ad9"))
		item.add_theme_constant_override("outline_size", 6)
		journey.add_child(item)
	FolioMotion.reveal(home, 0.32)


func _button(stack: Control, label: String, id: String) -> Button:
	var button := preload("res://scripts/menu/threshold_button.gd").new()
	button.name = id
	button.text = label
	stack.add_child(button)
	return button


func _open_register() -> void:
	_open_page(preload("res://scenes/ui/party_register.tscn"), register_button)
	if page != null and page.has_signal("depart") and not page.is_connected("depart", _custom_start):
		page.connect("depart", _custom_start)


func _custom_start(party: Array[ExpeditionMember], seed_value: int) -> void:
	_party = party
	_seed = seed_value
	_request_start()


func _quick_start() -> void:
	_party = []
	_seed = 0
	_request_start()


func refresh_state() -> void:
	if session == null or start_button == null:
		return
	var state := session.get_menu_state()
	var busy := navigation == null or navigation.transitioning
	start_button.disabled = busy or not state.can_start
	continue_button.disabled = busy or not state.can_continue
	register_button.disabled = start_button.disabled
	encyclopedia_button.disabled = busy
	settings_button.disabled = busy
	continue_button.tooltip_text = state.reason
	start_button.tooltip_text = state.reason if not state.can_start else "跳过名册，以默认名字和属性出发"
	var run := session.current_run
	var chapter := clampi(run.floor_index + 1, 1, 2) if run != null else 0
	painting.texture = MenuTheme.PLATES[chapter]
	summary_label.text = state.summary
	summary_label.visible = state.can_continue
	status_label.text = "正在打开旅程……" if busy else state.reason
	status_label.visible = busy or not state.reason.is_empty() and (state.requires_confirmation or not state.can_start or not state.reason.begins_with("尚无冒险进度"))


func _request_start() -> void:
	var state := session.get_menu_state()
	if not state.can_start:
		status_label.text = state.reason
	elif state.requires_confirmation:
		new_game_confirmation.popup_centered(Vector2i(500, 200))
	else:
		_show_result(navigation.start_game(false, _seed, _party))


func _confirm_start() -> void:
	_show_result(navigation.start_game(true, _seed, _party))


func _show_result(result: Dictionary) -> void:
	if not result.ok:
		refresh_state()
		status_label.text = result.message
		status_label.show()
		if page != null and page.has_signal("depart"):
			page.get("note").text = result.message


func _open_page(packed: PackedScene, source: Button) -> void:
	if page != null or navigation.transitioning:
		return
	page = packed.instantiate() as Control
	page.connect("back_requested", func() -> void:
		page.queue_free()
		page = null
		home.show()
		source.grab_focus()
	)
	home.hide()
	add_child(page)
	FolioMotion.reveal(page)
