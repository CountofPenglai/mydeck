extends StatusEffect
class_name ConsumableTimedStatus

var kind: StringName
var expires_turn: int
var pending_ap := false

func configure(new_kind: StringName, unit: BattleUnitState) -> void:
	kind = new_kind
	status_id = "consumable_" + str(kind)
	display_name = {&"giant": "变巨", &"small": "缩小", &"haste": "加速"}.get(kind, "药水")
	expires_turn = unit.turn_serial + 1
	pending_ap = kind == &"haste"

func get_damage_bonus(_unit: BattleUnitState, context: Dictionary = {}) -> int:
	var equipment := context.get("equipment") as EquipmentData
	if equipment == null:
		return 0
	if kind == &"giant" and equipment.range_type == EquipmentData.WeaponRangeType.MELEE:
		return 3
	return -2 if kind == &"small" else 0

func get_damage_reduction(_unit: BattleUnitState, _context: Dictionary = {}) -> int:
	return 2 if kind == &"small" else 0

func modify_attack_range(_unit: BattleUnitState, current_range: int, context: Dictionary = {}) -> int:
	return current_range + 1 if kind == &"giant" and int(context.get("range_type", -1)) == EquipmentData.WeaponRangeType.MELEE else current_range

func modify_move_distance_per_ap(_unit: BattleUnitState, current_distance: int, _context: Dictionary = {}) -> int:
	return current_distance + 1 if kind == &"haste" else current_distance

func on_turn_start(unit: BattleUnitState, _context: Dictionary = {}) -> void:
	if kind == &"haste" and pending_ap:
		unit.current_ap += 1
		pending_ap = false

func on_turn_end(unit: BattleUnitState, _context: Dictionary = {}) -> void:
	if unit.turn_serial >= expires_turn:
		stacks = 0
