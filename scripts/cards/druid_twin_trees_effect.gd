extends CardEffect
class_name DruidTwinTreesEffect

const E := BattleSurfaceState.Element
const MAX_GROWTH := 5


func play(context: Dictionary = {}, _targets: Array = []) -> void:
	var owner: BattleUnitState = context.user
	var card: CardData = context.card
	# 只在牌的战斗实例上记录成长。换形不翻转已打出的附魔，离开附魔区由通用流程清理。
	var state := owner.get_card_runtime_state(card)
	state.tree_face = context.druid_orientation
	state.growth = 1
	owner.move_hand_card_to_enchant(card, context)


func on_zone_owner_turn_end(owner: BattleUnitState, zone_card: CardData, context: Dictionary = {}) -> void:
	if not owner.enchant_zone.has(zone_card):
		return
	var c: BattleController = context.controller
	var state := owner.get_card_runtime_state(zone_card, false)
	var rooted := c.druid_battle_rules.get_rooted_units(owner)
	if state.tree_face == CardEnums.DruidOrientation.INVERTED:
		for unit in rooted:
			if unit.faction != owner.faction:
				c.apply_base_surface_element(unit.cell, E.FIRE, {"source": owner, "source_card": zone_card, "source_cell": owner.cell})
		return
	for unit in rooted:
		if c.surface_state.is_water(unit.cell) or c.surface_state.has_base(unit.cell, E.AIR):
			state.growth = mini(MAX_GROWTH, state.growth + 1)


## 光环实时读取阵营、根系与每张附魔的锁定牌面，无需在所有受益者身上复制状态。
static func _strength(unit: BattleUnitState, ashes: bool) -> int:
	if unit == null or unit.battle_controller == null or not unit.has_status("druid_root"):
		return 0
	var value := 0
	for owner in unit.battle_controller.units:
		if not owner.is_deployed or not owner.is_alive() or (owner.faction != unit.faction) != ashes:
			continue
		for card in owner.enchant_zone:
			if card.card_id != CardIds.DRUID_TWIN_TREES:
				continue
			var state := owner.get_card_runtime_state(card, false)
			if ashes and state.tree_face == CardEnums.DruidOrientation.INVERTED:
				value += 1
			elif not ashes and state.tree_face == CardEnums.DruidOrientation.UPRIGHT:
				value += state.growth
	return value


static func damage_bonus(unit: BattleUnitState) -> int:
	return _strength(unit, false) - 2 * _strength(unit, true)


static func fire_vulnerability(unit: BattleUnitState) -> int:
	return 3 * _strength(unit, true)


static func collect_healing(c: BattleController, unit: BattleUnitState) -> void:
	if not unit.has_status("druid_root"):
		return
	for owner in c.units:
		if not owner.is_alive() or not owner.is_deployed or owner.faction != unit.faction:
			continue
		for card in owner.enchant_zone:
			if card.card_id != CardIds.DRUID_TWIN_TREES:
				continue
			var state := owner.get_card_runtime_state(card, false)
			if state.tree_face == CardEnums.DruidOrientation.UPRIGHT:
				c.enqueue_trigger(c.heal_unit, [owner, unit, state.growth, "生命之树"], BattleEffectPriority.BENEFIT, "生命之树")
