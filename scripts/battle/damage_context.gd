extends RefCounted
class_name DamageContext

const BattleDangerService = preload("res://scripts/adventure/adventure_battle_danger_service.gd")

var controller: BattleController
var source: BattleUnitState
var target: BattleUnitState
var amount: int = 0
var label: String = "伤害"
var prevented: bool = false
var prevented_by = null
var metadata: Dictionary = {}


static func create(new_controller: BattleController, new_source: BattleUnitState, new_target: BattleUnitState, new_amount: int, new_label: String = "伤害") -> DamageContext:
	var context := DamageContext.new()
	context.controller = new_controller
	context.source = new_source
	context.target = new_target
	context.amount = maxi(0, new_amount)
	context.label = new_label
	return context


func prevent(by_effect = null) -> void:
	prevented = true
	prevented_by = by_effect


func reduce_amount(value: int) -> int:
	var reduction := mini(amount, maxi(0, value))
	amount = maxi(0, amount - reduction)
	if amount <= 0:
		prevented = true
	return reduction


## 地表编号和伤害属性编号不通用。只有指定按元素造成伤害的效果才调用此映射。
static func element_kind(element: int) -> int:
	match element:
		BattleSurfaceState.Element.FIRE, BattleSurfaceState.Element.LAVA:
			return CardEnums.DamageKind.FIRE
		BattleSurfaceState.Element.WATER:
			return CardEnums.DamageKind.WATER
		BattleSurfaceState.Element.EARTH:
			return CardEnums.DamageKind.EARTH
		BattleSurfaceState.Element.AIR:
			return CardEnums.DamageKind.AIR
	return CardEnums.DamageKind.SPELL


## 最终属性只取一个。武器主副手各自解析，铺设地表的元素标签不参与推断。
static func resolve_kind(tags: Dictionary) -> int:
	if tags.has("damage_kind"):
		return tags.damage_kind
	var card := tags.get("source_card") as CardData
	if card != null:
		var override := card.inverted_damage_kind if tags.get("inverted", false) else card.damage_kind
		if override >= 0:
			return override
	var weapon := tags.get("damage_weapon") as EquipmentData
	if weapon != null and weapon.damage_kind >= 0:
		return weapon.damage_kind
	var fallback := card.damage_type if card != null else CardEnums.DamageType.STRENGTH
	var calculation := int(tags.get("resolved_damage_type", tags.get("damage_type", fallback)))
	return CardEnums.DamageKind.SPELL if calculation == CardEnums.DamageType.INTELLIGENCE else CardEnums.DamageKind.PHYSICAL


## 固定伤害跳过来源属性／增伤，仍走目标减伤、抵挡与护甲。
static func fixed_metadata(extra: Dictionary = {}) -> Dictionary:
	return extra.merged({"fixed_damage": true}, true)


## 结算与预览共享纯数值步骤，仅改变这份伤害上下文，不广播事件或消耗任何状态。
func apply_position_bonuses() -> void:
	if metadata.get("range_type", -1) == EquipmentData.WeaponRangeType.RANGED:
		if controller.surface_state.has_base(source.cell, BattleSurfaceState.Element.AIR):
			amount += 1
		if BattleElevation.downhill(controller, source.cell, target.cell):
			amount += 2
	amount += 2 * BastionCrossfire.stacks(controller, source, target)


## 空格预警与实战逐段使用相同的危险等级、诅咒和泄力修正。
static func scale_outgoing(value: int, attacker: BattleUnitState, tags: Dictionary = {}) -> int:
	value = BattleDangerService.scale_damage(value, attacker, tags)
	if attacker != null and attacker.has_status(AttackDefenseStatus.WEAKEN) and not tags.get("fixed_damage", false) and not tags.get("environmental", false):
		value = floori(value * 0.6)
	return value


func apply_battle_modifiers() -> void:
	amount = scale_outgoing(amount, source, metadata.merged({"target": target}))
	metadata["danger_scaled"] = source != null and source.enemy_state != null and source.enemy_state.danger_damage_bonus_percent > 0
	metadata.damage_kind = resolve_kind(metadata)
	if metadata.damage_kind == CardEnums.DamageKind.FIRE and amount > 0:
		amount += DruidTwinTreesEffect.fire_vulnerability(target)
		var surfaces: BattleSurfaceState = metadata.get("preview_surfaces", controller.surface_state)
		amount = surfaces.water_damage(target.cell, amount, metadata)


func apply_reduction() -> void:
	var reduction := target.get_damage_reduction({
		"controller": controller, "source": source, "target": target, "label": label, "amount": amount,
		"damage_context": self, "action_id": controller.get_current_action_id(),
	})
	if AttackDefenseStatus.is_attack(metadata) and not metadata.get("fixed_damage", false):
		reduction += int(metadata.get("action_reduction", AttackDefenseStatus.amount(target, AttackDefenseStatus.REDUCTION)))
	if reduction >= 0:
		reduce_amount(reduction)
	else:
		amount -= reduction
