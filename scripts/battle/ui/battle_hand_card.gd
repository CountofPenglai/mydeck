extends Button
class_name BattleHandCard

signal inspect_requested(card: CardData)
signal play_requested(card: CardData)

const CARD_FACE := preload("res://scripts/battle/ui/card_face.gd")
var card: CardData
var face := CARD_FACE.new(true)
var _interactive := false
var _selected := false


func _init() -> void:
	custom_minimum_size = Vector2(84,112)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	focus_mode = Control.FOCUS_ALL
	face.name = "CardFace"
	add_child(face)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	pressed.connect(_on_pressed)
	focus_entered.connect(func() -> void: face.set_highlighted(true))
	focus_exited.connect(func() -> void: face.set_highlighted(_selected))
	resized.connect(func() -> void: face.set_face_size(size, true))


func bind_card(value: CardData, context: Dictionary, playable: bool) -> void:
	card = value
	_interactive = bool(context.get("interactive", false))
	_selected = bool(context.get("selected", false))
	set_meta("card", card)
	var display_context := context.duplicate()
	display_context["playable"] = playable
	face.bind_card(card, display_context)
	face.set_highlighted(has_focus() or _selected)
	tooltip_text = "%s\n右键 / F1：查看详情" % card.get_display_name_for_context(context)
	if not playable:
		tooltip_text += "\n" + str(context.get("unavailable_reason", "当前无法打出"))


func _on_pressed() -> void:
	if _interactive:
		play_requested.emit(card)
	else:
		inspect_requested.emit(card)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		accept_event()
		if event.pressed:
			inspect_requested.emit(card)
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F1:
		accept_event()
		inspect_requested.emit(card)
