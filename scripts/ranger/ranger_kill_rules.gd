extends RefCounted
class_name RangerKillRules

## 只处理统一死亡检查确认的击杀。战场物件不经过单位死亡入口。
static func on_confirmed_death(controller: BattleController, target: BattleUnitState, context: Dictionary) -> void:
	var source := context.get("source") as BattleUnitState
	if source == null or source.character_state == null or target.enemy_state == null or source.faction == target.faction:
		return
	var damage := context.get("damage_context") as DamageContext
	var metadata := damage.metadata if damage != null else {}
	var card := metadata.get("source_card") as CardData
	var component := str(metadata.get("equipment_slot", ""))
	if card != null and card.card_id == &"ranger_008" and component == "paired" and metadata.get("strike", false):
		controller.enter_ranger_stealth(source, "终猎宣告")
	if target.combat_tags.has("minion") or target.enemy_state.enemy_data.enemy_rank == EnemyEnums.EnemyRank.MINION:
		return
	var ranger := _party_ranger(controller, source)
	if ranger == null:
		return
	var present := {}
	for cell in controller.surface_state.get_all_active_cells():
		for element in controller.surface_state.get_readable_elements(cell):
			present[element] = true
	var candidates: Array[int] = []
	for element in BattleSurfaceState.BASE_ELEMENTS:
		if present.has(element):
			candidates.append(element)
	if candidates.is_empty():
		return
	var selected := candidates[controller.rng.randi_range(0, candidates.size() - 1)]
	var weapon := metadata.get("strike_equipment") as EquipmentData
	var doubled := component == "weapon" and bool(metadata.get("strike", false)) and _doubles_drop(weapon)
	var amount := ranger.ranger_state.add_element(selected, 2 if doubled else 1)
	ranger.sync_ranger_element_inventory()
	if amount > 0:
		controller._emit_log("%s 获得%s元素 ×%d。" % [ranger.get_display_name(), BattleSurfaceState.label(selected), amount])

## 打磨与战斗副本都可能没有资源路径，按打击当时武器的被动能力判断。
static func _doubles_drop(weapon: EquipmentData) -> bool:
	if weapon != null:
		for effect in weapon.trigger_effects:
			if effect is RangerPairedWeaponEffect and effect.weapon_kind == RangerPairedWeaponEffect.WeaponKind.SACRED_TREE:
				return true
	return false


## 同一次掉落只交给一人。优先击杀者，其次按队伍顺序找有空间的游侠。
static func _party_ranger(controller: BattleController, source: BattleUnitState) -> BattleUnitState:
	var first := source if source.is_ranger() else null
	if first != null and first.ranger_state.get_element_total() < RangerCombatState.ELEMENT_LIMIT:
		return first
	for unit in controller.player_units:
		if unit.character_state == null or unit.faction != source.faction or not unit.is_ranger():
			continue
		if first == null:
			first = unit
		if unit.ranger_state.get_element_total() < RangerCombatState.ELEMENT_LIMIT:
			return unit
	return first
