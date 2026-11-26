extends StatusEffect
class_name RangerDissectionStatus

func _init() -> void:
	status_id = "ranger_dissection"
	display_name = "解剖"

func modify_incoming_damage(_unit: BattleUnitState, damage_context: DamageContext) -> void:
	if damage_context != null and damage_context.amount > 0:
		damage_context.amount += stacks

func on_turn_end(_unit: BattleUnitState, _context: Dictionary = {}) -> void:
	stacks = 0
