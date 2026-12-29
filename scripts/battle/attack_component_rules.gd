extends RefCounted
class_name AttackComponentRules

## 只读组件解析：卡牌效果／显式选择优先；未指定才取武器默认模式。
## 近远程描述组件和视线，力量／敏捷／智力仍由该组件独立决定。
static func resolve(user: BattleUnitState, card: CardData, context: Dictionary = {}) -> Dictionary:
	if user == null:
		return _failure("missing_user")
	var slot := str(context.get("equipment_slot", ""))
	if card != null and card.effect != null:
		var fixed := card.effect.get_fixed_equipment_slot(context)
		if not fixed.is_empty():
			slot = fixed
	var mode := card.attack_mode if card != null else CardEnums.AttackMode.UNRESTRICTED
	# 投掷修饰攻击方式，武器仍提供自身的面板与伤害类型。
	var cast := card.effect.spell_mode(context) if card != null and card.effect != null else CardEnums.AttackMode.UNRESTRICTED
	var thrown := mode == CardEnums.AttackMode.THROWN or is_ranged(cast)
	if thrown:
		mode = CardEnums.AttackMode.UNRESTRICTED
	var root := user.get_active_weapon_equipment()
	var paired := root != null and root.paired_component != null and root.paired_attack_mode == EquipmentData.PairedAttackMode.SELECT_ONE
	if slot.is_empty():
		var requested := mode
		if requested == CardEnums.AttackMode.UNRESTRICTED and paired:
			requested = root.default_attack_mode
		slot = "weapon" if root != null else "unarmed"
		if paired and requested != CardEnums.AttackMode.UNRESTRICTED and not _matches(root, requested):
			slot = "paired"
	var component := root
	if slot == "paired":
		if not paired:
			return _failure("missing_paired_component")
		component = root.paired_component
	elif slot == "reserve" and user.enemy_state != null:
		component = user.enemy_state.get_weapon_for_slot(slot)
	elif slot not in ["", "weapon", "main", "off", "weapon_alt", "unarmed"]:
		return _failure("unknown_attack_slot")
	if mode != CardEnums.AttackMode.UNRESTRICTED and not _matches(component, mode):
		return _failure("attack_mode_mismatch")
	if not user.can_use_attack_mode(slot, context):
		return _failure("attack_component_unavailable")
	var reach_type := component.range_type if component != null else EquipmentData.WeaponRangeType.MELEE
	return {"ok": true, "slot": slot, "range_type": EquipmentData.WeaponRangeType.RANGED if thrown else reach_type, "error": &""}

## 投掷仍使用远程射程。实际进行武器打击才要求组件可用；
## 只借用射程的爆瓶和自带射程的消耗品不消耗弹药，也不登记武器打击。
static func has_ranged_attachment(user: BattleUnitState) -> bool:
	if user == null or not user.is_ranger():
		return false
	var paired := user.character_state.get_equipment_for_attack_slot("paired", user.get_active_weapon_face_index())
	return paired != null and paired.range_type == EquipmentData.WeaponRangeType.RANGED


static func requires_usable_component(card: CardData) -> bool:
	return card != null and card.attack_mode != CardEnums.AttackMode.UNRESTRICTED and card.effect != null and card.effect.uses_strike


static func is_ranged(mode: int) -> bool:
	return mode in [CardEnums.AttackMode.RANGED, CardEnums.AttackMode.THROWN]


## 使用当前武器面板施法，基础距离不含地表，避免远程武器重复计算风与高台。
static func spell_reach(context: Dictionary, cell: Vector2i) -> int:
	var u: BattleUnitState = context.user
	var card: CardData = context.card
	var origin: Vector2i = context.get("targeting_origin", u.cell)
	var base := u.get_attack_range_for_targeting(context.get("equipment_slot", ""), {"base_reach_only": true, "target_cell": cell})
	var bonus := card.inverted_range_modifier if card._is_inverted_context(context) else card.range_modifier
	return ranged_reach(context.controller, u, origin, cell, base + bonus)


## 投掷只豁免视线。射程加成只加给瞄准距离，不能扩张爆炸范围。
static func ranged_reach(c: BattleController, user: BattleUnitState, origin: Vector2i, cell: Vector2i, reach: int) -> int:
	var total := reach + c.surface_state.wind_range_bonus(origin) + int(BattleElevation.downhill(c, origin, cell))
	var boost := user.get_status("recoil_reach")
	return cap_range(user, total + (boost.stacks if boost != null else 0))


static func cap_range(user: BattleUnitState, reach: int) -> int:
	var blind := user.get_status("ranger_blind") as RangerBlindStatus
	return mini(reach, blind.maximum_range) if blind != null else reach


static func can_aim(c: BattleController, user: BattleUnitState, origin: Vector2i, cell: Vector2i, reach: int, mode: int) -> bool:
	return cell_in_range(c, origin, cell, ranged_reach(c, user, origin, cell, reach), mode)


static func needs_sight(attack_mode: int, range_type: int, user: BattleUnitState = null) -> bool:
	if BattleTalentRules.has(user, "hunt_goddess"):
		return false
	return range_type == EquipmentData.WeaponRangeType.RANGED and attack_mode != CardEnums.AttackMode.THROWN


## 爆瓶伤害按远程攻击结算；只有武器打击入口会登记打击。
static func thrown_attack_metadata(extra: Dictionary = {}) -> Dictionary:
	var metadata := {"attack": true, "range_type": EquipmentData.WeaponRangeType.RANGED}
	metadata.merge(extra, true)
	return metadata


static func cell_in_range(c: BattleController, origin: Vector2i, cell: Vector2i, reach: int, mode: int) -> bool:
	return c.map_data.is_valid_cell(cell) and c.map_data.get_distance(origin, cell) <= reach and (
		not needs_sight(mode, EquipmentData.WeaponRangeType.RANGED) or c.targeting.has_line_of_sight(origin, cell))


static func _matches(component: EquipmentData, mode: int) -> bool:
	var range_type := component.range_type if component != null else EquipmentData.WeaponRangeType.MELEE
	return range_type == (EquipmentData.WeaponRangeType.RANGED if mode in [CardEnums.AttackMode.RANGED, CardEnums.AttackMode.THROWN] else EquipmentData.WeaponRangeType.MELEE)

static func _failure(reason: StringName) -> Dictionary:
	return {"ok": false, "slot": "", "range_type": -1, "error": reason}
