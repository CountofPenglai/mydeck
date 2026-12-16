extends RefCounted
class_name AdventureSalvageService

## 营地回收与加工。界面只读报价，正式操作在 AdventureRunCommand 草稿上按实例重验。
const YIELDS := {
	CardEnums.Rarity.COMMON: 1, CardEnums.Rarity.RARE: 2,
	CardEnums.Rarity.EPIC: 4, CardEnums.Rarity.LEGENDARY: 6,
}
const SUPPLY_COST := 3
const POLISH_COST := 4


static func salvage_value(stack: InventoryStack, smith: CharacterState = null) -> int:
	if stack == null or stack.count != 1 or stack.stack_id.is_empty():
		return 0
	var equipment := stack.item_data as EquipmentData
	if equipment == null or not (equipment.is_weapon() or equipment.is_accessory()):
		return 0
	var amount := int(YIELDS.get(equipment.rarity, 0))
	return amount + 1 if amount > 0 and smith != null and smith.learned_talents.has("forge") else amount


static func warrior(run: PartyRunState) -> CharacterState:
	for hero in run.get_active_party():
		if hero.character_data.character_class == CardEnums.CardClass.WARRIOR:
			return hero
	return null


static func perform(run: PartyRunState, operation: StringName, instance_id: String) -> bool:
	var smith := warrior(run)
	if smith == null:
		return false
	if str(operation).begins_with("reforge_"):
		return AdventureReforge.apply(run, smith, instance_id, str(operation).trim_prefix("reforge_"))
	match operation:
		&"salvage":
			for stack in smith.inventory:
				if stack.stack_id != instance_id:
					continue
				var value := salvage_value(stack, smith)
				if value <= 0:
					return false
				smith.inventory.erase(stack)
				smith.equipment_adventure_modifiers.erase(instance_id)
				run.scrap += value
				return true
		&"supply":
			if run.scrap < SUPPLY_COST:
				return false
			run.scrap -= SUPPLY_COST
			run.camp_supplies += 1
			return true
		&"polish":
			if run.scrap < POLISH_COST or instance_id.is_empty():
				return false
			var mods := smith.equipment_adventure_modifiers.get(instance_id, {}) as Dictionary
			if mods.get("polished", false) or not _owns_weapon(run, instance_id):
				return false
			mods["polished"] = true
			smith.equipment_adventure_modifiers[instance_id] = mods
			run.scrap -= POLISH_COST
			return true
	return false


static func _owns_weapon(run: PartyRunState, instance_id: String) -> bool:
	for hero in run.party:
		for slot in ["weapon", "reserve_weapon"]:
			if hero.equipment_instance_ids.get(slot) == instance_id:
				var weapon := CharacterEquipmentModel.get_slot_equipment(hero, slot)
				return weapon != null and weapon.is_weapon()
	for stack in run.party[0].inventory:
		if stack.stack_id == instance_id and stack.item_data is EquipmentData:
			return (stack.item_data as EquipmentData).is_weapon()
	return false
