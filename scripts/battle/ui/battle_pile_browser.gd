extends PopupPanel

## Inspection alone never commits a card. The action is enabled and re-checked on
## the exact live card instance, including duplicates and cards with extra costs.
const SECTIONS := {"draw": "牌库", "discard": "弃牌", "exile": "放逐", "enchant": "附魔", "mana": "法力区"}

var _scene: BattleScene
var _unit: BattleUnitState
var _section := ""
var _card: CardData
var _tabs := HBoxContainer.new()
var _scroll := ScrollContainer.new()
var _cards := HFlowContainer.new()
var _page := CardInspectionContent.new()
var _empty := MenuTheme.label("此处暂无卡牌。")
var _action := Button.new()
var _note := MenuTheme.label("", 15)
var _selected: BattleCardFace


func _ready() -> void:
	theme = MenuTheme.create_theme()
	title = "战斗牌区"
	exclusive = false
	var root := VBoxContainer.new()
	add_child(root)
	root.add_child(_tabs)
	root.add_child(HSeparator.new())
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(columns)
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	columns.add_child(_scroll)
	_cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards.add_theme_constant_override("h_separation", 12)
	_cards.add_theme_constant_override("v_separation", 12)
	_scroll.add_child(_cards)
	var details := VBoxContainer.new()
	details.custom_minimum_size.x = BattleTheme.DETAIL_WIDTH
	columns.add_child(details)
	_page.enable_reading()
	_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	details.add_child(_page)
	_empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty.size_flags_vertical = Control.SIZE_EXPAND_FILL
	details.add_child(_empty)
	_action.custom_minimum_size = Vector2(0, 44)
	_action.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_action.pressed.connect(_use)
	details.add_child(_action)
	var footer := HBoxContainer.new()
	root.add_child(footer)
	_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_note.add_theme_color_override("font_color", MenuTheme.MUTED)
	footer.add_child(_note)
	var close := MenuTheme.button("返回战场", "", false)
	close.pressed.connect(hide)
	footer.add_child(close)
	popup_hide.connect(_clear)


func open(scene: BattleScene, section: String) -> void:
	if scene._actions_locked() or visible or scene.battle_menu.visible:
		return
	_scene = scene
	_unit = scene.controller.current_unit
	if _unit == null or _unit.faction != BattleUnitState.Faction.PLAYER:
		return
	_section = section
	_scroll.scroll_vertical = 0
	var count := _unit.draw_pile.size() + _unit.mana_zone.size() + _unit.discard_pile.size() + _unit.enchant_zone.size() + _unit.exiled_pile.size()
	var bounds := Vector2(864, 604) if count <= 3 else Vector2(1072, 634)
	popup_centered(Vector2i((scene.get_viewport_rect().size - Vector2(64, 64)).min(bounds)))
	refresh()


func refresh() -> void:
	if not visible:
		return
	if _scene.controller.current_unit != _unit or _scene._actions_locked():
		hide()
		return
	var zones := {"draw": _unit.draw_pile, "discard": _unit.discard_pile, "exile": _unit.exiled_pile,
		"enchant": _unit.enchant_zone, "mana": _unit.mana_zone}
	if not _unit.is_druid():
		zones.erase("mana")
	if not zones.has(_section):
		hide()
		return
	for area in [_tabs, _cards]:
		for child in area.get_children():
			area.remove_child(child)
			child.queue_free()
	_selected = null
	for id in zones:
		var tab := MenuTheme.button("%s  %d" % [SECTIONS[id], zones[id].size()], "", false)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.toggle_mode = true
		tab.button_pressed = _section == id
		tab.add_theme_font_size_override("font_size", 16)
		tab.pressed.connect(_browse.bind(id))
		_tabs.add_child(tab)
	var entries: Array = zones[_section].duplicate()
	if _section == "draw":
		entries.sort_custom(func(a: CardData, b: CardData) -> bool: return a.card_name < b.card_name)
	_note.text = "按牌名排列" if _section == "draw" else ""
	if not entries.has(_card):
		_card = entries.front() if not entries.is_empty() else null
	_empty.visible = entries.is_empty()
	_page.visible = not entries.is_empty()
	_action.hide()
	for entry: CardData in entries:
		var button := Button.new()
		button.custom_minimum_size = Vector2(118, 157)
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_cards.add_child(button)
		var face := BattleCardFace.new(true)
		button.add_child(face)
		face.set_face_size(button.custom_minimum_size, true)
		face.bind_card(entry, {"user": _unit, "card": entry, "controller": _scene.controller,
			"druid_orientation": _unit.get_druid_card_orientation(entry)})
		button.pressed.connect(_select.bind(entry, face))
		if _card == entry:
			_select(entry, face)


func _browse(id: String) -> void:
	_section = id
	_scroll.scroll_vertical = 0
	refresh()


func _select(entry: CardData, face: BattleCardFace) -> void:
	if is_instance_valid(_selected):
		_selected.set_highlighted(false)
	_card = entry
	_selected = face
	face.set_highlighted(true)
	var note := ""
	if _section == "mana":
		note = "此牌法力 %d / %d　·　临时法力 %d" % [
			_unit.druid_state.remaining(entry), _unit.druid_state.production(entry), _unit.druid_state.temporary]
	var context := {"user": _unit, "controller": _scene.controller, "card": entry,
		"druid_orientation": _unit.get_druid_card_orientation(entry)}
	var info := PackedStringArray()
	if not note.is_empty():
		info.append(note)
	info.append(entry.get_play_timing_label())
	if entry.has_momentum:
		info.append("余势　" + entry.get_special_condition_text(CardEnums.CardPlayMode.MOMENTUM))
	if entry.has_combo:
		info.append("连击　" + entry.get_special_condition_text(CardEnums.CardPlayMode.COMBO))
	if entry.requires_weapon_choice(context):
		info.append(_scene._strike_preview_text(_unit))
	_page.read_card(entry, context, "\n".join(info))
	_action.text = _label()
	_action.visible = not _action.text.is_empty()


func _label() -> String:
	if _scene._actions_locked() or _unit != _scene.controller.current_unit or _card == null:
		return ""
	var controller := _scene.controller
	match _section:
		"discard":
			if _unit.discard_pile.has(_card):
				if controller.can_activate_discard_card(_unit, _card):
					return _card.get_discard_action_label({"controller": controller, "user": _unit, "card": _card})
				if controller.can_play_card_with_mode(_unit, _card, CardEnums.CardPlayMode.MOMENTUM):
					return _scene._discard_card_button_text(_card)
		"exile":
			if _unit.exiled_pile.has(_card) and controller.can_activate_exiled_card(_unit, _card):
				return _scene._exiled_card_button_text(_unit, _card)
		"enchant":
			if _unit.enchant_zone.has(_card) and controller.can_activate_enchant_card(_unit, _card):
				return _scene._enchant_card_button_text(_unit, _card)
	return ""


func _use() -> void:
	if _label().is_empty():
		refresh()
		return
	match _section:
		"discard":
			if _scene.controller.can_activate_discard_card(_unit, _card):
				_scene._activate_discard_action(_card)
			else:
				_scene._select_discard_card(_card)
		"exile":
			_scene._activate_exiled_card(_card)
		"enchant":
			_scene._activate_enchant_card(_card)


func _clear() -> void:
	_card = null
	_unit = null
	_selected = null
