extends RangerWeaponCardEffect
class_name RangerFollowupShotCardEffect

# Fixed ranged component; the card owns knockback, the shared strike pipeline owns damage.
const RANGED_SLOT := "paired"


func get_fixed_equipment_slot(_context: Dictionary = {}) -> String:
	return RANGED_SLOT


func requires_weapon_choice(_context: Dictionary = {}) -> bool:
	return false


func can_play(context: Dictionary = {}) -> bool:
	var user := context.get("user") as BattleUnitState
	return user != null and _is_crossbow_slot(user, RANGED_SLOT) and user.can_use_attack_mode(RANGED_SLOT, context)


func play(context: Dictionary = {}, targets: Array = []) -> void:
	if targets.size() != 1 or not targets[0] is BattleUnitState:
		return
	var controller := context.get("controller") as BattleController
	var user := context.get("user") as BattleUnitState
	var target := targets[0] as BattleUnitState
	_enqueue_weapon_strike(context, target, "衔尾射击", 0, 1.0,
		{"after_strike_effect": Callable(self, "_push_survivor").bind(controller, user, target)}, effect_priority)


func _push_survivor(controller: BattleController, user: BattleUnitState, target: BattleUnitState) -> void:
	# Runs after all strike descendants. Zero damage still pushes; a dead target never moves.
	if controller != null and user != null and target != null and target.is_alive():
		controller.force_move_away(target, user.cell, 1, user)


func uses_queued_resolution_steps(_context: Dictionary = {}, _targets: Array = []) -> bool:
	return true
