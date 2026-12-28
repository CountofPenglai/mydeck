extends StatusEffect
class_name RangerRootedStatus

var expires_on_turn_serial: int = -1


func _init() -> void:
	status_id = "ranger_rooted"
	display_name = "定身"


func can_start_voluntary_movement(_unit: BattleUnitState) -> bool:
	return false


func on_turn_end(unit: BattleUnitState, _context: Dictionary = {}) -> void:
	if unit != null and expires_on_turn_serial >= 0 and unit.turn_serial >= expires_on_turn_serial:
		stacks = 0


## 陷阱与诅咒共用持续时间。重复定身只刷新至更晚的到期回合。
static func apply(controller: BattleController, target: BattleUnitState, through_next_turn := false) -> void:
	var rooted := RangerRootedStatus.new()
	rooted.expires_on_turn_serial = target.turn_serial if not through_next_turn and controller.current_unit == target else target.turn_serial + 1
	var existing := target.get_status(rooted.status_id) as RangerRootedStatus
	if existing != null:
		rooted.expires_on_turn_serial = maxi(rooted.expires_on_turn_serial, existing.expires_on_turn_serial)
	target.remove_status(rooted.status_id)
	target.add_status(rooted)
