extends RefCounted
class_name BattleAttackCoverage

## 武器覆盖的统一查询。腕足只延伸至自身一圈，不继承本体完整射程。
## 固定半径法术／区域牌使用本体几何，不借腕足延长；查询不改变场景。
static func allows_extension(context: Dictionary) -> bool:
	if bool(context.get("body_only", false)):
		return false
	var card := context.get("card") as CardData
	return card == null or (card.effect != null and card.effect.uses_weapon_target_geometry(context) and not card.effect.validates_target_geometry(context))

static func arms(controller: BattleController, attacker: BattleUnitState) -> Array[BattleObjectState]:
	var result: Array[BattleObjectState] = []
	if controller == null or attacker == null or not attacker.is_alive():
		return result
	for object in controller.battle_objects:
		if object != null and object.is_active() and object.owner == attacker and object.definition.kind == BattleObjectDefinition.Kind.KRAKEN_ARM:
			result.append(object)
	return result

static func extended_cell(controller: BattleController, attacker: BattleUnitState, cell: Vector2i, context: Dictionary = {}) -> bool:
	if not allows_extension(context):
		return false
	for projected in context.get("projected_arm_cells", []):
		if controller.map_data.get_distance(projected, cell) <= 1:
			return true
	for arm in arms(controller, attacker):
		if controller.map_data.get_distance(arm.cell, cell) <= 1:
			return true
	return false

static func contains_cell(controller: BattleController, attacker: BattleUnitState, cell: Vector2i, context: Dictionary = {}) -> bool:
	if controller == null or attacker == null:
		return false
	var slot := str(context.get("equipment_slot", ""))
	var origin: Vector2i = context.get("targeting_origin", attacker.cell)
	var card := context.get("card") as CardData
	if card != null and card.attack_mode == CardEnums.AttackMode.THROWN and not context.has("range"):
		return AttackComponentRules.can_aim(controller, attacker, origin, cell, card.get_effective_range(attacker, slot, context), card.attack_mode)
	var radius := int(context.get("range", BattleTargetProjection.attack_range(controller, attacker, cell, slot, origin)))
	if extended_cell(controller, attacker, cell, context):
		return true
	var range_type := attacker.build_strike_profile_object(slot).primary_range_type
	if range_type == EquipmentData.WeaponRangeType.RANGED:
		radius = AttackComponentRules.cap_range(attacker, radius)
	var in_range := controller.map_data.get_distance(origin, cell) <= radius
	for alternate in attacker.get_alternate_range_origins(context):
		in_range = in_range or controller.map_data.get_distance(alternate, cell) <= radius
	if not in_range:
		return false
	var mode := card.attack_mode if card != null else CardEnums.AttackMode.UNRESTRICTED
	return not AttackComponentRules.needs_sight(mode, range_type, attacker) or controller.targeting.has_line_of_sight(origin, cell)

static func get_cells(controller: BattleController, attacker: BattleUnitState, context: Dictionary = {}) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if controller == null or attacker == null:
		return result
	for cell in controller.map_data.get_all_cells():
		if contains_cell(controller, attacker, cell, context):
			result.append(cell)
	return result
