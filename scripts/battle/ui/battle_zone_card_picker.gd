extends PopupPanel
class_name BattleZoneCardPicker


signal selection_submitted(selected: Array[CardData])
signal selection_cancelled
signal zone_browsed(zone: String)

const ZONE_LABELS := {"hand": "手牌", "discard": "弃牌堆", "draw": "牌库", "mana": "法力区"}

var _gallery := preload("res://scripts/battle/ui/battle_selection_view.gd").new()
var _list := _gallery.list
var _scroll := _gallery.scroll
var _selected: Array[CardData] = []
var _choice
var _active_zone: String = ""


func _ready() -> void:
	theme = BattleTheme.create()
	title = "选择卡牌"
	exclusive = true
	popup_hide.connect(_on_popup_hidden)
	_gallery.attach(self)


func show_choice(choice) -> void:
	if choice != _choice:
		_selected.clear()
		_scroll.scroll_vertical = 0
		_active_zone = "discard" if choice != null and choice.zones.has("discard") else (str(choice.zones[0]) if choice != null and not choice.zones.is_empty() else "")
	_choice = choice
	if _choice == null:
		hide()
		return
	var live_cards: Array[CardData] = _choice.get_live_cards()
	var visible_cards: Array[CardData] = _cards_for_zone(_active_zone)
	for card in _selected.duplicate():
		if not live_cards.has(card):
			_selected.erase(card)
	_gallery.display(_choice, visible_cards, _selected, _on_card_toggled)
	if _choice.zones.size() > 1:
		for zone in _choice.zones:
			var browse := Button.new()
			browse.text = "查看" + str(ZONE_LABELS.get(zone, zone))
			browse.disabled = zone == _active_zone
			browse.pressed.connect(_browse_zone.bind(str(zone)))
			_gallery.sections.add_child(browse)
	var confirm := Button.new()
	confirm.text = "确认"
	confirm.disabled = _selected.size() < int(_choice.min_count)
	confirm.pressed.connect(_submit_selection)
	FolioTrim.emphasize(confirm)
	_gallery.footer.add_child(confirm)
	if int(_choice.min_count) == 0:
		var skip := Button.new()
		skip.text = "跳过"
		skip.pressed.connect(_skip_selection)
		_gallery.footer.add_child(skip)
	var cancel := Button.new()
	cancel.text = "取消"
	cancel.pressed.connect(_cancel_selection)
	_gallery.footer.add_child(cancel)
	_gallery.present()


func _on_card_toggled(pressed: bool, card: CardData) -> void:
	if pressed and not _selected.has(card):
		_selected.append(card)
	elif not pressed:
		_selected.erase(card)
	show_choice(_choice)


func _submit_selection() -> void:
	var selected: Array[CardData] = []
	selected.assign(_selected)
	_selected.clear()
	_choice = null
	selection_submitted.emit(selected)


func _skip_selection() -> void:
	var selected: Array[CardData] = []
	_selected.clear()
	_choice = null
	selection_submitted.emit(selected)


func _browse_zone(zone: String) -> void:
	_active_zone = zone
	_scroll.scroll_vertical = 0
	if zone == "draw":
		zone_browsed.emit(zone)
	show_choice(_choice)


func _cancel_selection() -> void:
	_selected.clear()
	_choice = null
	selection_cancelled.emit()


func _cards_for_zone(zone: String) -> Array[CardData]:
	var cards: Array[CardData] = []
	if _choice == null or _choice.owner == null:
		return cards
	match zone:
		"hand": cards.assign(_choice.owner.hand)
		"draw": cards.assign(_choice.owner.draw_pile)
		"discard": cards.assign(_choice.owner.discard_pile)
		"mana": cards.assign(_choice.owner.mana_zone)
	var live_cards: Array[CardData] = _choice.get_live_cards()
	for card in cards.duplicate():
		if not live_cards.has(card): cards.erase(card)
	return cards


func _on_popup_hidden() -> void:
	if _choice == null:
		return
	_selected.clear()
	_choice = null
	selection_cancelled.emit()
