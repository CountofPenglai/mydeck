extends "res://scripts/cards/druid_weapon_spell.gd"
class_name DruidForcedDrainCardEffect


const DRAIN_PER_ENEMY := 2


func performs_weapon_strike(context: Dictionary = {}) -> bool:
	if context.has("druid_orientation"):
		return context.druid_orientation == CardEnums.DruidOrientation.INVERTED
	var user := context.get("user") as BattleUnitState
	return user != null and user.is_druid_transformed()


func play(context: Dictionary = {}, targets: Array = []) -> void:
	if performs_weapon_strike(context):
		super.play(context, targets)
	else:
		# 正位只借用武器射程，跳过整次打击及其派生效果。
		_after_spell(context, targets[0])


func _after_spell(context: Dictionary, target: BattleUnitState) -> void:
	if target.is_alive():
		target.add_status(DruidRootStatus.new())
	context.controller.mark_played_card_to_mana(context)


func on_zone_owner_turn_start(owner: BattleUnitState, zone_card: CardData, context: Dictionary = {}) -> void:
	if owner == null or zone_card == null or str(context.get("zone_name", "")) != "mana":
		return
	var controller := context.get("controller") as BattleController
	if controller == null:
		return
	var total_lost := 0
	for target in controller.druid_battle_rules.get_rooted_units(owner):
		if target.faction != owner.faction:
			total_lost += controller.lose_life(owner, target, DRAIN_PER_ENEMY, "根系汲取")
	if total_lost > 0:
		controller.heal_unit(owner, owner, total_lost, "根系汲取")
