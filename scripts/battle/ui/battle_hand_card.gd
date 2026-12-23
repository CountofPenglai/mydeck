extends BattleCardButton
class_name BattleHandCard

signal inspect_requested(card: CardData)
signal play_requested(card: CardData)
signal departing

var card: CardData
var owner_unit: BattleUnitState
var _interactive := false
var _orientation := -1


func _init() -> void:
	super()
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pressed.connect(_on_pressed)
	focus_entered.connect(func() -> void: face.set_highlighted(true))
	focus_exited.connect(func() -> void: face.set_highlighted(selected))


func bind_card(value: CardData, context: Dictionary, playable: bool) -> void:
	owner_unit = context.get("user")
	var orientation := owner_unit.get_druid_card_orientation(value) if value.is_druid_dual_card and owner_unit != null else 0
	if card == value and orientation != _orientation:
		turn_face()
	_orientation = orientation
	card = value
	_interactive = bool(context.get("interactive", false))
	set_selected(bool(context.get("selected", false)))
	set_meta("card", card)
	var display_context := context.duplicate()
	display_context["playable"] = playable or playing
	face.bind_card(card, display_context)
	face.set_highlighted(has_focus() or selected or playing)
	accessibility_name = card.get_display_name_for_context(context)
	accessibility_description = "" if playable else str(context.get("unavailable_reason", "当前无法打出"))


func _on_pressed() -> void:
	if _interactive:
		play_requested.emit(card)
	else:
		inspect_requested.emit(card)


func inspect() -> void:
	inspect_requested.emit(card)
