extends StatusEffect
class_name BreachStatus

var applied_by: BattleUnitState
var expires_on_source_turn: int = 0
const ID := "breach"
var axis := Vector2.ZERO
var full := false


## 施加时锁定朝向。之后只根据当前攻守双方的位置判断夹角。
static func expose(target: BattleUnitState, source: BattleUnitState, direction: Vector2, all_sides := false) -> void:
	var weak := BreachStatus.new()
	weak.applied_by = source
	weak.expires_on_source_turn = source.turn_serial + 1
	weak.axis = direction.normalized()
	weak.full = all_sides
	target.remove_status(ID)
	target.add_status(weak)


func _init() -> void:
	status_id = ID
	display_name = "破绽"


func modify_incoming_damage(_unit: BattleUnitState, hit: DamageContext) -> void:
	if should_remove() or hit.source == null or hit.source.faction == hit.target.faction:
		return
	if not (hit.metadata.get("strike", false) or hit.metadata.get("attack", false)):
		return
	var map := hit.controller.map_data
	var bearing := map.cell_to_map(hit.source.cell) - map.cell_to_map(hit.target.cell)
	if full or absf(axis.angle_to(bearing)) <= PI / 3.0 + 0.0001:
		hit.amount *= 2


func should_remove() -> bool:
	return stacks <= 0 or applied_by == null or applied_by.turn_serial >= expires_on_source_turn
