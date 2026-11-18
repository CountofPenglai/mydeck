extends Button
class_name MovementActionCard

signal move_requested
signal inspect_requested
signal preview_requested
signal preview_ended

const FACE := preload("res://scripts/battle/ui/card_face.gd")
const ART := preload("res://assets/art/cards/tactical/movement.png")
var face := FACE.new(true)
var _available := false
var _selected := false

func _init() -> void:
	name = "MovementActionCard"
	custom_minimum_size = Vector2(84,112)
	size = custom_minimum_size
	focus_mode = Control.FOCUS_ALL
	add_child(face)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	pressed.connect(func() -> void:
		if _available: move_requested.emit())
	mouse_entered.connect(func() -> void: preview_requested.emit())
	mouse_exited.connect(func() -> void: preview_ended.emit())
	focus_entered.connect(func() -> void:
		face.set_highlighted(true)
		preview_requested.emit())
	focus_exited.connect(func() -> void:
		face.bind_action("移动", ART, _selected, _available)
		preview_ended.emit())
	resized.connect(func() -> void: face.set_face_size(size,true))

func bind_action(unit: BattleUnitState, controller: BattleController, interactive: bool, selected: bool) -> void:
	_selected = selected
	var reason := unavailable_reason(unit, controller, interactive)
	_available = reason.is_empty()
	face.bind_action("移动", ART, selected, _available)
	tooltip_text = "移动\n右键 / F1：查看移动规则" + ("\n" + reason if not _available else "")

static func unavailable_reason(unit: BattleUnitState, controller: BattleController, interactive: bool) -> String:
	if unit == null or controller == null: return "等待行动单位"
	if not interactive: return "当前阶段不能行动"
	if not unit.can_start_voluntary_movement(): return "当前状态禁止主动移动"
	if controller.get_movement_ap_costs(unit).is_empty(): return "当前没有可支付的合法落点"
	return ""

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		accept_event()
		if event.pressed: inspect_requested.emit()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F1:
		accept_event()
		inspect_requested.emit()
