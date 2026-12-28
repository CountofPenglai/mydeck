extends RefCounted
class_name DruidLantern

## 每盏灯独立维护实际牌的先进先出顺序，游戏外区域可直接定位并清理临时牌。
static func fuel(runtime: EquipmentRuntimeState) -> Array:
	return runtime.get_data("fuel", [])


static func accepts(card: CardData) -> bool:
	return card.has_guidance(CardData.Guidance.DAWN) or card.has_guidance(CardData.Guidance.MOON)


static func store(u: BattleUnitState, runtime: EquipmentRuntimeState, card: CardData, ctx: Dictionary) -> bool:
	var cards := fuel(runtime)
	if cards.size() >= 3 or not accepts(card) or not u.store_outside_hand(card, cards, ctx):
		return false
	runtime.set_data("fuel", cards)
	u.gain_temporary_mana(2, ctx)
	return true


static func counter(u: BattleUnitState, runtime: EquipmentRuntimeState, ctx: Dictionary) -> void:
	var c := u.battle_controller
	var source := ctx.get("source") as BattleUnitState
	if source == null or source.faction == u.faction or not u.is_alive() or not u.is_druid_transformed():
		return
	if ctx.get("counterattack", false) or fuel(runtime).is_empty():
		return
	if c.druid_battle_rules.get_automatic_strike(u, source).is_empty() or not BattleReaction.claim(c, u, BattleReaction.COUNTER):
		return
	c.perform_unit_strike_with_options_and_after_effects(u, source, null, 0, 1.0, "不熄火灵", "weapon",
		{"equipment_automatic": true, "counterattack": true}, _burn.bind(u, runtime, source.cell))


static func _burn(u: BattleUnitState, runtime: EquipmentRuntimeState, cell: Vector2i) -> void:
	var c := u.battle_controller
	c.apply_base_surface_element(cell, BattleSurfaceState.Element.FIRE, {"source":u, "source_cell":u.cell})
	var cards := fuel(runtime)
	if not cards.is_empty():
		var oldest: CardData = cards.front()
		if u.remove_outside_card(oldest):
			u.add_card_to_discard(oldest, {"controller":c, "reason":"lantern_fuel"})
