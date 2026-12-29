extends "res://scripts/cards/druid_weapon_spell.gd"
class_name DruidForcedDrainCardEffect


const ROOT_STATUS := preload("res://scripts/status/druid_root_status.gd")


func weapon_bonus(context: Dictionary) -> int:
	return 1 if context.card._is_inverted_context(context) else 3


func _after_spell(context: Dictionary, target: BattleUnitState) -> void:
	if target.is_alive():
		target.add_status(ROOT_STATUS.new())
	if context.card._is_inverted_context(context):
		context.controller.mark_played_card_to_mana(context)


func on_zone_owner_turn_start(owner: BattleUnitState, zone_card: CardData, context: Dictionary = {}) -> void:
	if owner == null or zone_card == null or str(context.get("zone_name", "")) != "mana":
		return
	var controller := context.get("controller") as BattleController
	if controller == null:
		return
	var total_lost := 0
	for unit in controller.units:
		var target := unit as BattleUnitState
		if target != null and target.is_alive() and target.faction != owner.faction and target.has_status("druid_root"):
			total_lost += controller.lose_life(owner, target, 1, "根系汲取")
	if total_lost > 0:
		controller.heal_unit(owner, owner, total_lost, "根系汲取")
