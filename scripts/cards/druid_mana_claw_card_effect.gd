extends CardEffect
class_name DruidManaClawCardEffect

# 共鸣在出牌时统一支付；两面使用各自伤害体系，不增加新的资源或监听。
func _init() -> void:
	uses_strike = true

func requires_weapon_choice(context: Dictionary = {}) -> bool:
	return _inverse(context)

func uses_weapon_target_geometry(context: Dictionary = {}) -> bool:
	return _inverse(context)

func is_object_target_allowed(_context: Dictionary = {}, _target: BattleObjectState = null) -> bool:
	return false

func can_play(context: Dictionary = {}) -> bool:
	var u := context.get("user") as BattleUnitState
	return u != null and (not _inverse(context) or u.get_active_weapon_equipment() != null)

func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.get("controller") as BattleController
	var u := context.get("user") as BattleUnitState
	var card := context.get("card") as CardData
	if c == null or u == null or targets.size() != 1 or not targets[0] is BattleUnitState:
		return
	var target := targets[0] as BattleUnitState
	var empowered := bool(context.get("druid_resonance_paid", false))
	if _inverse(context):
		c.perform_unit_strike_with_options_and_after_effects(u, target, card, 4 if empowered else 0, 1.0,
			"灌魔爪", str(context.get("equipment_slot", "")), {}, Callable())
	else:
		var damage_context := context.merged({"source_card": card, "resolved_damage_type": CardEnums.DamageType.INTELLIGENCE}, true)
		c.apply_damage(u, target, 4 + (4 if empowered else 0) + u.get_damage_bonus(damage_context), "灵击", damage_context)

func _inverse(context: Dictionary) -> bool:
	var u := context.get("user") as BattleUnitState
	return int(context.get("druid_orientation", CardEnums.DruidOrientation.INVERTED if u != null and u.druid_transformed else CardEnums.DruidOrientation.UPRIGHT)) == CardEnums.DruidOrientation.INVERTED
