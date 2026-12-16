extends CardEffect
class_name DruidRootGuardCardEffect

# 根系铺设和互斥的打击后收益；打击前快照不会被本次施根反向触发。
func _init() -> void:
	uses_strike = true

func requires_weapon_choice(context: Dictionary = {}) -> bool:
	return _inverse(context)

func uses_weapon_target_geometry(context: Dictionary = {}) -> bool:
	return _inverse(context)

func is_unit_target_allowed(context: Dictionary = {}, target: BattleUnitState = null) -> bool:
	var u := context.get("user") as BattleUnitState
	return u != null and target != null and (target.faction != u.faction if _inverse(context) else target != u)

func is_object_target_allowed(_context: Dictionary = {}, _target: BattleObjectState = null) -> bool:
	return false

func can_play(context: Dictionary = {}) -> bool:
	var u := context.get("user") as BattleUnitState
	return u != null and (not _inverse(context) or u.get_active_weapon_equipment() != null)

func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.get("controller") as BattleController
	var u := context.get("user") as BattleUnitState
	if c == null or u == null or targets.size() != 1 or not targets[0] is BattleUnitState:
		return
	var target := targets[0] as BattleUnitState
	if not _inverse(context):
		target.add_status(DruidRootStatus.new())
		for ally in c.druid_battle_rules.get_rooted_units(u):
			if ally.faction == u.faction:
				ally.gain_armor(2, context)
		return
	var rooted := target.has_status("druid_root")
	c.perform_unit_strike_with_options_and_after_effects(u, target, context.get("card"), 2 if rooted else 0,
		1.0, "循根击", str(context.get("equipment_slot", "")), {},
		Callable(self, "_after_strike").bind(context, target, rooted))

func _after_strike(context: Dictionary, target: BattleUnitState, rooted: bool) -> void:
	var u := context.get("user") as BattleUnitState
	if rooted:
		u.gain_temporary_mana(1, context)
	elif target.is_alive():
		target.add_status(DruidRootStatus.new())

func _inverse(context: Dictionary) -> bool:
	var u := context.get("user") as BattleUnitState
	return int(context.get("druid_orientation", CardEnums.DruidOrientation.INVERTED if u != null and u.druid_transformed else CardEnums.DruidOrientation.UPRIGHT)) == CardEnums.DruidOrientation.INVERTED
