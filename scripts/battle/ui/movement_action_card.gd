extends BattleCardButton
class_name MovementActionCard

## 同一张行动牌。只有明确点击显示费用的疾跑牌才会请求支付，拖动仍只预览免费步行。
signal move_requested
signal dash_requested
signal inspect_requested

const ART := preload("res://assets/art/cards/tactical/movement.png")
const DASH_ART := preload("res://assets/art/cards/tactical/sprint.webp")
var _available := false
var _title := "移动"
var _cost := -1
var is_dash: bool:
	get: return _cost >= 0


func _init() -> void:
	super()
	name = "MovementActionCard"
	pressed.connect(_request)
	focus_entered.connect(func() -> void:
		face.set_highlighted(true)
		preview_requested.emit())
	focus_exited.connect(func() -> void:
		_paint()
		preview_ended.emit())


func _request() -> void:
	if not _available:
		return
	if is_dash:
		dash_requested.emit()
	else:
		move_requested.emit()


func _paint() -> void:
	face.bind_action(_title, DASH_ART if is_dash else ART, selected, _available, _cost)


static func offers_dash(unit: BattleUnitState, controller: BattleController) -> bool:
	return unit != null and controller != null and unit.faction == BattleUnitState.Faction.PLAYER \
		and unit.dash_distance == 0 and unit.walk_range(controller.config) == 0


func bind_action(unit: BattleUnitState, controller: BattleController, interactive: bool, is_selected: bool) -> void:
	var dash := offers_dash(unit, controller)
	var reason := unavailable_reason(unit, controller, interactive)
	_available = reason.is_empty()
	_cost = unit.dash_cost(controller.config) if dash else -1
	set_selected(is_selected and not dash)
	if dash:
		_title = "疾跑"
		tooltip_text = "点击花费 %d AP，增加 %d 点移动距离并继续选格。" % [_cost, unit.dash_gain(controller.config)]
	else:
		_title = "移动 %d" % unit.walk_range(controller.config) if unit != null and controller != null else "移动"
		tooltip_text = "点击选格或拖到落点。移动距离用完后可疾跑一次。"
	if not _available:
		tooltip_text = reason
	tooltip_text += "\n右键 / F1 查看规则"
	_paint()


static func unavailable_reason(unit: BattleUnitState, controller: BattleController, interactive: bool) -> String:
	if unit == null or controller == null: return "等待行动单位"
	if not interactive: return "当前阶段不能行动"
	if not unit.can_start_voluntary_movement(): return "当前状态禁止主动移动"
	if offers_dash(unit, controller):
		if controller.can_dash(unit): return ""
		if unit.dash_gain(controller.config) == 0: return "当前移动距离不足以疾跑"
		if unit.current_ap < unit.dash_cost(controller.config): return "行动点不足"
		return "当前无法疾跑"
	if unit.walk_range(controller.config) <= 0: return "本回合已疾跑，移动距离已用完"
	if controller.get_movement_costs(unit).is_empty(): return "当前没有可到达的落点"
	return ""


func inspect() -> void:
	inspect_requested.emit()
