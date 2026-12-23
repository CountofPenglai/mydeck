extends BattleCardButton
class_name MovementActionCard

signal move_requested
signal inspect_requested

const ART := preload("res://assets/art/cards/tactical/movement.png")
var _available := false
var _title := "移动"

func _init() -> void:
	super()
	name = "MovementActionCard"
	pressed.connect(func() -> void:
		if _available: move_requested.emit())
	focus_entered.connect(func() -> void:
		face.set_highlighted(true)
		preview_requested.emit())
	focus_exited.connect(func() -> void:
		face.bind_action(_title, ART, selected, _available)
		preview_ended.emit())

func bind_action(unit: BattleUnitState, controller: BattleController, interactive: bool, is_selected: bool) -> void:
	set_selected(is_selected)
	var reason := unavailable_reason(unit, controller, interactive)
	_available = reason.is_empty()
	_title = "移动 %d" % unit.walk_range(controller.config) if unit != null and controller != null else "移动"
	face.bind_action(_title, ART, selected, _available)
	tooltip_text = "可分段步行。点击选格或拖到落点，疾跑可增加距离。\n右键 / F1 查看移动规则" + ("\n" + reason if not _available else "")

static func unavailable_reason(unit: BattleUnitState, controller: BattleController, interactive: bool) -> String:
	if unit == null or controller == null: return "等待行动单位"
	if not interactive: return "当前阶段不能行动"
	if not unit.can_start_voluntary_movement(): return "当前状态禁止主动移动"
	if unit.walk_range(controller.config) <= 0: return "移动距离已用完"
	if controller.get_movement_costs(unit).is_empty(): return "当前没有可到达的落点"
	return ""

func inspect() -> void:
	inspect_requested.emit()
