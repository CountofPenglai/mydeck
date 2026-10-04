extends RefCounted
class_name EnemyTendencyRules

# 封装可复用性格标签的校验、条件与评分修正；只表达偏好，不直接选牌、移动或执行行动。
# 测试版平衡值：统一维护标签偏好，不在各敌人脚本中重复实现评分。
# 数组顺序对应 EnemyIntentCategory.Type：接近、防御、攻击、功能、施咒、逃离、收割。
const STYLES := ["aggressive", "defensive", "balanced"]
const MODIFIERS := {
	"aggressive": [3.0, -3.0, 4.0, 0.0, 0.0, -3.0, 2.0],
	"defensive": [-3.0, 5.0, -2.0, 1.0, 0.0, 2.0, -1.0],
	"balanced": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
	"ranged_press": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
	"ranged_hold": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
	"finisher": [0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 6.0],
	"keep_distance": [-3.0, 1.0, -2.0, 0.0, 0.0, 6.0, 0.0],
	"wounded_guard": [-2.0, 12.0, -4.0, 2.0, 0.0, 6.0, -2.0],
	"wounded_berserk": [3.0, -6.0, 10.0, 1.0, 0.0, -3.0, 12.0],
}
const LABELS := {"aggressive": "进攻型", "defensive": "防守型", "balanced": "均衡型",
	"ranged_press": "受阻前压", "ranged_hold": "据守强化", "finisher": "收割", "keep_distance": "避近", "wounded_guard": "残血固守", "wounded_berserk": "残血狂攻"}


static func tags(unit: BattleUnitState) -> PackedStringArray:
	return unit.enemy_state.enemy_data.intent_tags if unit != null and unit.enemy_state != null and unit.enemy_state.enemy_data != null else PackedStringArray()


static func scheme_mode_weights(unit: BattleUnitState) -> Vector2:
	if tags(unit).has("aggressive"):
		return Vector2(65, 35)
	if tags(unit).has("defensive"):
		return Vector2(45, 55)
	return Vector2(55, 45)


# 距离偏好独立于武器射程；仅显式配置的武器／状态切换才改变偏好。
static func distance_style(unit: BattleUnitState) -> StringName:
	var data := unit.enemy_state.enemy_data
	var value := data.distance_style
	var index := unit.enemy_state.active_weapon_index
	if index >= 0 and index < data.distance_style_by_weapon.size():
		value = data.distance_style_by_weapon[index]
	return StringName(EnemyBehaviorStateService.definition(unit).get("distance_style", value))


# 基础风格三选一；条件倾向可组合，同一标签重复配置只计算一份。
static func validate(values: PackedStringArray) -> PackedStringArray:
	var errors := PackedStringArray()
	var styles := 0
	var seen := {}
	for tag in values:
		if seen.has(tag):
			continue
		seen[tag] = true
		if not MODIFIERS.has(tag):
			errors.append("未知倾向：" + tag)
		if STYLES.has(tag):
			styles += 1
	if values.has("ranged_press") and values.has("ranged_hold"):
		errors.append("受阻前压与据守强化不能同时配置")
	if styles != 1:
		errors.append("必须且只能配置一种基础风格")
	return errors


# 战场对象按耐久比例参与残血判断，避免把 1／1 耐久的陷阱当成残血目标。
static func health_ratio(target: Variant) -> float:
	if target is BattleObjectState:
		return target.get_health_ratio()
	if target is BattleUnitState:
		return float(target.get_current_health()) / float(maxi(1, target.get_max_health()))
	return 1.0


static func target_modifier(unit: BattleUnitState, target: Variant) -> float:
	if not tags(unit).has("finisher"):
		return 0.0
	var ratio := health_ratio(target)
	# 50% 与 25% 两档互斥；进入更低一档时替换加分，不叠加。
	return 24.0 if ratio <= 0.25 else (12.0 if ratio <= 0.5 else 0.0)


# 只返回满足条件的标签加法修正；候选可用性由筛选器决定，修正不能激活不可用意图。
static func intent_modifier(controller: BattleController, unit: BattleUnitState, category: int, spatial_summary: Dictionary = {}) -> float:
	if not EnemyIntentCategory.is_valid(category):
		return 0.0
	var result := 0.0
	var seen := {}
	for tag in tags(unit):
		if seen.has(tag) or not MODIFIERS.has(tag):
			continue
		seen[tag] = true
		if tag.begins_with("wounded_") and health_ratio(unit) > 0.35:
			continue
		if tag == "finisher" and not has_wounded_opponent(controller, unit):
			continue
		if tag == "keep_distance" and nearest_distance(controller, unit, unit.cell) > 1:
			continue
		result += float(MODIFIERS[tag][category])
	if tags(unit).has("ranged_hold") and distance_style(unit) == &"ranged" \
			and spatial_summary.has("has_attack_evidence") and not spatial_summary.has_attack_evidence and category in [1, 3]:
		result += 6.0
	return result


static func has_wounded_opponent(controller: BattleController, unit: BattleUnitState) -> bool:
	for target in controller.get_hostile_target_candidates(unit):
		if health_ratio(target) <= 0.5:
			return true
	return false


static func nearest_distance(controller: BattleController, unit: BattleUnitState, cell: Vector2i) -> int:
	var distance := 999
	for target in controller.get_hostile_target_candidates(unit):
		distance = mini(distance, controller.map_data.get_distance(cell, target.cell))
	return distance


static func display(unit: BattleUnitState) -> String:
	var labels := PackedStringArray()
	for tag in tags(unit):
		var label := str(LABELS.get(tag, tag))
		if not labels.has(label):
			labels.append(label)
	return "、".join(labels)
