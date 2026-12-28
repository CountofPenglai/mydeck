extends StatusEffect
class_name BreachStatus

var applied_by: BattleUnitState
var expires_on_source_turn: int = 0
var damage_multiplier: float = 1.5


func _init() -> void:
	status_id = "breach"
	display_name = "破绽"


func modify_incoming_damage(_unit: BattleUnitState, damage_context: DamageContext) -> void:
	if applies_to(damage_context):
		damage_context.amount = adjusted_damage(damage_context.amount)
		damage_context.metadata["breach_status"] = self
		stacks = 0


func adjusted_damage(amount: int) -> int:
	return maxi(0, floori(float(amount) * damage_multiplier))


func applies_to(damage_context: DamageContext) -> bool:
	return stacks > 0 and damage_context != null and damage_context.amount > 0 and applied_by != null \
		and damage_context.source != null and damage_context.source.faction == applied_by.faction \
		and applied_by.turn_serial < expires_on_source_turn


func should_remove() -> bool:
	return stacks <= 0 or applied_by == null or applied_by.turn_serial >= expires_on_source_turn
