extends RefCounted
class_name AdventurePotionService

## 材料归属于调制者，配方进度与成品背包归属于队伍。
const CATALOG: AdventureRewardCatalog = preload("res://resources/adventure_reward_catalog.tres")

const SECRET: Array[ConsumableData] = [
	preload("res://resources/items/potion_invisibility.tres"),
	preload("res://resources/items/potion_flight.tres"),
	preload("res://resources/items/potion_breath.tres"),
]


static func recipes_for(run: PartyRunState, hero: CharacterState) -> Array[ConsumableData]:
	var recipes: Array[ConsumableData] = []
	for item in CATALOG.consumables:
		if item.initially_known or run.adventure_flags.has("recipe_" + str(item.recipe_id)):
			recipes.append(item)
	if hero.learned_talents.has("secret_recipes"):
		recipes.append_array(SECRET)
	return recipes


static func find_recipe(key: StringName) -> ConsumableData:
	for item in CATALOG.consumables + SECRET:
		if item.recipe_id == key:
			return item
	return null


static func discover_recipes(run: PartyRunState) -> PackedStringArray:
	var learned := PackedStringArray()
	if run == null or run.party.is_empty():
		return learned
	for stack in run.party[0].inventory:
		if stack == null:
			continue
		var item := stack.item_data as ConsumableData
		if item == null or item.initially_known or not CATALOG.consumables.has(item):
			continue
		var flag := "recipe_" + str(item.recipe_id)
		if not run.adventure_flags.has(flag):
			run.adventure_flags[flag] = true
			learned.append(item.item_name)
	return learned


static func can_brew(run: PartyRunState, hero: CharacterState, item: ConsumableData) -> bool:
	return hero != null and hero.get_inventory_item_count() < hero.inventory_capacity and can_pay(run, hero, item)


static func can_pay(run: PartyRunState, hero: CharacterState, item: ConsumableData) -> bool:
	if run == null or hero == null or item == null or hero.character_data == null or hero.character_data.character_class != CardEnums.CardClass.RANGER:
		return false
	if not recipes_for(run, hero).has(item):
		return false
	for element in item.ingredients:
		if int(hero.ranger_element_inventory.get(element, 0)) < item.ingredients.count(element):
			return false
	return true


static func brew(run: PartyRunState, hero: CharacterState, key: StringName) -> bool:
	var item := find_recipe(key)
	if not can_brew(run, hero, item) or not CharacterEquipmentModel.add_inventory_item(hero, item):
		return false
	for element in item.ingredients:
		hero.ranger_element_inventory[element] -= 1
	return true


static func change_slot(hero: CharacterState, slot: int, stack_id: String) -> bool:
	if hero == null or slot < 0 or slot >= hero.consumable_slots.size():
		return false
	var old := hero.consumable_slots[slot]
	if stack_id.is_empty():
		if old == null or not CharacterEquipmentModel.add_inventory_item(hero, old):
			return false
		hero.consumable_slots[slot] = null
		return true
	for index in range(hero.inventory.size()):
		var stack := hero.inventory[index]
		if stack.stack_id != stack_id or not stack.item_data is ConsumableData:
			continue
		var selected := stack.item_data as ConsumableData
		# 先取出所选物品，满包时也可以原位交换。
		CharacterEquipmentModel.remove_inventory_item_at(hero, index)
		if old != null:
			CharacterEquipmentModel.add_inventory_item(hero, old)
		hero.consumable_slots[slot] = selected
		return true
	return false
