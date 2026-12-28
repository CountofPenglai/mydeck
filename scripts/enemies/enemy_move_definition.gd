extends Resource
class_name EnemyMoveDefinition

## 一份公开招式可供多名敌人使用。资源只描述动作约束，不保存该场战斗的进度。
@export var move_id: StringName
@export var label: String
@export_multiline var description: String
@export var action_ids: PackedStringArray
@export var base_caps: PackedInt32Array
## -1 独立选目标，非负数指向前面实际发动的步骤（从 0 开始）。
@export var inherit_from: PackedInt32Array
## -1 不限，0 和 1 分别表示初始武器与备战武器。
@export_range(-1, 1) var weapon_index := -1
@export var stand_after := false
@export var allow_opening := true
## -1 使用常规预算，非负值限制本次起手可用的移动距离。
@export var opening_limit := -1
## 仅配置过的两费招式允许开场声明「疾跑＋一刀」。
@export var sprint_followup := false
## 非负值仅锁定高危区域，行动本身依然可以在执行时选人。
@export var high_risk_radius := -1
@export var warning_kind := EnemyIntentDeclaration.TargetKind.NONE


func display_summary() -> String:
	# 起始驻足已经禁止整回合自主移动，不能再叠加一条收尾提示。
	if not stand_after or description.contains("【起始·驻足】") or description.contains("【收尾·驻足】"):
		return description
	return description + "\n【收尾·驻足】"


func permits_weapon(state: EnemyState) -> bool:
	return weapon_index < 0 or state.active_weapon_index == weapon_index


func validate() -> String:
	if move_id.is_empty() or label.is_empty() or action_ids.is_empty():
		return "招式缺少标识、名称或步骤"
	if sprint_followup and (not allow_opening or action_ids.size() != 1 or base_caps != PackedInt32Array([2])):
		return "疾跑追击需要独立的两费招式"
	if base_caps.size() != action_ids.size() or inherit_from.size() != action_ids.size():
		return "步骤、预算与目标来源的数量不符"
	for i in action_ids.size():
		var id := StringName(action_ids[i])
		if not CardDefinitionIndex.PATHS.has(id) and not CardDefinitionIndex.DYNAMIC_IDS.has(id):
			return "未注册的行动 " + action_ids[i]
		var card := CardRegistry.get_card(id)
		if card == null or base_caps[i] < card.ap_cost or base_caps[i] > 4:
			return "行动超出基础预算 " + action_ids[i]
		if inherit_from[i] < -1 or inherit_from[i] >= i:
			return "目标来源必须是先前的步骤"
	return ""
