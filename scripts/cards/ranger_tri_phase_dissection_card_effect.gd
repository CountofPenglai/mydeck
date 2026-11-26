extends CardEffect
class_name RangerTriPhaseDissectionCardEffect

const DAGGER_SLOT := "weapon"
const DISSECTION_STATUS := preload("res://scripts/status/ranger_dissection_status.gd")

@export_range(1, 9, 1) var strike_count: int = 3
@export_range(0, 99, 1) var replacement_base_damage: int = 1


func can_play(context: Dictionary = {}) -> bool:
	var user: BattleUnitState = context.get("user") as BattleUnitState
	return user != null and user.is_ranger() and _has_dagger(user)


func are_targets_valid(context: Dictionary = {}, _targets: Array = [], _write_log: bool = true) -> bool:
	var user: BattleUnitState = context.get("user") as BattleUnitState
	return user != null and _has_dagger(user)


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var controller: BattleController = context.get("controller") as BattleController
	var user: BattleUnitState = context.get("user") as BattleUnitState
	var card: CardData = context.get("card") as CardData
	if controller == null or user == null or card == null or targets.size() != 1:
		return
	var target: BattleUnitState = targets[0] as BattleUnitState
	if target == null:
		return

	var steps: Array[Callable] = []
	for strike_index in range(strike_count):
		steps.append(Callable(self, "_resolve_strike").bind(controller, user, target, card, strike_index))
	controller.resolution_runner.enqueue_inline_steps(steps, "三相解剖：连续打击", context)


func _resolve_strike(controller: BattleController, user: BattleUnitState, target: BattleUnitState, card: CardData, strike_index: int) -> void:
	if not user.is_alive():
		controller.resolution_runner.timing.skip_current_interval()
		return
	controller.perform_unit_strike_with_options_and_after_effects(
		user, target, card, 0, 1.0,
		"三相解剖（%d/%d）" % [strike_index + 1, strike_count],
		DAGGER_SLOT, {"primary_base_damage_override": replacement_base_damage, "allow_pending_death_target": true},
		Callable(self, "_apply_dissection").bind(target)
	)


func _apply_dissection(target: BattleUnitState) -> void:
	var status := target.get_status("ranger_dissection")
	if status == null:
		status = DISSECTION_STATUS.new()
		target.add_status(status)
	else:
		status.add_stacks(1)


func uses_queued_resolution_steps(_context: Dictionary = {}, _targets: Array = []) -> bool:
	return true


func _has_dagger(user: BattleUnitState) -> bool:
	var profile: StrikeProfile = user.build_strike_profile_object(DAGGER_SLOT)
	return profile.primary_equipment != null and profile.primary_range_type == EquipmentData.WeaponRangeType.MELEE
