extends Resource
class_name EnemyIntentDeclaration

# 保存公开的招式约束及其执行状态，不持有或预先消耗具体卡牌实体。
# 显式承诺、目标类型和来源互相独立；参考目标不写入此处的公开锁定字段。
enum Mode { NORMAL, CORE, WAIT }
enum TargetTiming { EXECUTION, DECLARATION_UNIT, DECLARATION_AREA }
enum TargetVisibility { IMPLICIT, EXPLICIT }
enum TargetKind { NONE, UNIT, AREA }
enum TargetSource { EXECUTION, DECLARATION, PREVIOUS_ACTUAL }

@export var target_visibility: int = TargetVisibility.IMPLICIT
@export var target_kind: int = TargetKind.NONE
@export var target_source: int = TargetSource.EXECUTION
@export var inherit_slot: int = -1
# 预警快照独立于卡牌选点。锁格保存整片地格，锁人只记 ID 并在读取时重算。
var high_risk_cells: Array[Vector2i] = []
var high_risk_center := BattleHexGrid.INVALID_CELL
var warning_cells: Array[Vector2i] = []
var warning_path: Array[Vector2i] = []
var warning_direction := -1
var charge_heading := Vector2i.ZERO # 出手时才记下实际轴向向量，供连段转弯使用。
var berserk := false # 声明当时的友伤许可
var warning_axis := Vector2.ZERO
var warning_origin := BattleHexGrid.INVALID_CELL
var actual_target_ids: PackedInt64Array = []
var actual_target_cells: Array[Vector2i] = []

@export var mode: int = Mode.WAIT
@export var category: int = -1
@export var behavior_id: StringName
@export var card_id: StringName
@export var card_label: String
@export var attack_mode: int = CardEnums.AttackMode.UNRESTRICTED
@export var any_card: bool = false
@export var target_selection_timing: int = TargetTiming.EXECUTION
@export var target_ids: PackedInt64Array = []
@export var target_cells: Array[Vector2i] = []
@export var coordination_id: StringName
@export var required_coordination_tag: StringName
@export var provided_coordination_tag: StringName
@export var provided_outcome: StringName = &"target_moved"
@export var declaration_serial: int = 0
@export var partner_id: int = -1
@export var partner_serial: int = -1
@export var planned_action_count: int = 1
var completed_action_count: int = 0
var status: StringName = &"pending"
var failure_reason: StringName


func mark_high_risk(center: Vector2i, cells: Array[Vector2i]) -> void:
	if high_risk_cells.is_empty():
		high_risk_center = center
		high_risk_cells.assign(cells)


func in_high_risk(unit: BattleUnitState) -> bool:
	for cell in unit.get_occupied_cells():
		if high_risk_cells.has(cell):
			return true
	return false


func get_label() -> String:
	var label := card_label if mode == Mode.CORE else ("任意牌" if any_card else EnemyIntentCategory.get_label(category))
	if status == &"failed":
		return "%s（失败：%s）" % [label, failure_reason]
	return label
