extends Resource
class_name EnemyIntentDeclaration

# 保存公开的招式约束及其执行状态，不持有或预先消耗具体卡牌实体。
# 目标时机与目标数据仍采用旧字段，显式／隐式声明的独立建模尚未实现。
enum Mode { NORMAL, CORE, WAIT }
enum TargetTiming { EXECUTION, DECLARATION_UNIT, DECLARATION_AREA }

@export var mode: int = Mode.WAIT
@export var category: int = -1
@export var behavior_id: StringName
@export var card_key: StringName
@export var card_label: String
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


# 旧合并模型必须同时匹配目标和协作约束，不能仅凭类别相同吞掉另一份承诺。
func compatible_with(other: EnemyIntentDeclaration) -> bool:
	return other != null and mode == other.mode and category == other.category \
		and card_key == other.card_key and behavior_id == other.behavior_id \
		and target_selection_timing == other.target_selection_timing \
		and target_ids == other.target_ids and target_cells == other.target_cells \
		and coordination_id == other.coordination_id \
		and required_coordination_tag == other.required_coordination_tag \
		and provided_coordination_tag == other.provided_coordination_tag \
		and provided_outcome == other.provided_outcome \
		and partner_id == other.partner_id and partner_serial == other.partner_serial


func get_label() -> String:
	var label := card_label if mode == Mode.CORE else EnemyIntentCategory.get_label(category)
	if status == &"failed":
		return "%s（失败：%s）" % [label, failure_reason]
	return label
