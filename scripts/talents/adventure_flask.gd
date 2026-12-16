extends RefCounted
class_name AdventureFlask

## 药瓶的内容由资源路径持久化。每战是否用过只记在战斗单位上，不修改物品资源。
const FLASKS: Array[ConsumableData] = [
	preload("res://resources/items/flask_blast.tres"),
	preload("res://resources/items/flask_stone.tres"),
	preload("res://resources/items/flask_insight.tres"),
	preload("res://resources/items/flask_giant.tres"),
	preload("res://resources/items/flask_small.tres"),
	preload("res://resources/items/flask_haste.tres"),
]


static func choices(run: PartyRunState, hero: CharacterState) -> Dictionary:
	var result := {}
	for recipe in AdventurePotionService.recipes_for(run, hero):
		if AdventurePotionService.CATALOG.consumables.has(recipe):
			result[recipe.recipe_id] = recipe.item_name
	return result


static func _filled(key: StringName) -> ConsumableData:
	for item in FLASKS:
		if item.recipe_id == key:
			return item
	return null


static func pending(run: PartyRunState, hero: CharacterState) -> StringName:
	return StringName(run.adventure_flags.get("pending_flask_" + hero.adventure_character_id, ""))


static func grant(run: PartyRunState, hero: CharacterState, key: StringName) -> bool:
	var item := _filled(key)
	if item == null or not choices(run, hero).has(key):
		return false
	# 先放进游侠的空栏，其次进共享背包。都满时保留已确认的配方。
	var slot := hero.consumable_slots.find(null)
	if slot >= 0:
		hero.consumable_slots[slot] = item
	elif not CharacterEquipmentModel.add_inventory_item(hero, item):
		run.adventure_flags["pending_flask_" + hero.adventure_character_id] = str(key)
		return true
	run.adventure_flags.erase("pending_flask_" + hero.adventure_character_id)
	return true


static func claim(s: AdventureSessionService, id: String) -> bool:
	if s._loadout_change_is_blocked() or s.pending_battle_scenario != null:
		return false
	return AdventureRunCommand.execute(s, func() -> bool:
		var hero := s._get_hero(id)
		return hero != null and hero.learned_talents.has("secret_recipes") \
			and grant(s.current_run, hero, pending(s.current_run, hero)) and pending(s.current_run, hero).is_empty())


## 令牌同时包含所在栏位或背包实例、原配方。换装或换药之后旧按钮失效。
static func locations(run: PartyRunState) -> Dictionary:
	var result := {}
	for member in run.party:
		for slot in member.consumable_slots.size():
			var item := member.consumable_slots[slot]
			if item != null and item.refillable:
				var key := "%s/%d/%s" % [member.adventure_character_id, slot, item.recipe_id]
				result[key] = {"owner": member, "slot": slot, "item": item, "label": member.get_character_name() + "·" + item.item_name}
	for stack in run.party[0].inventory:
		if stack.item_data is ConsumableData and stack.item_data.refillable:
			result["bag/" + stack.stack_id + "/" + str(stack.item_data.recipe_id)] = {
				"stack": stack, "item": stack.item_data, "label": "背包·" + stack.item_data.item_name}
	return result


static func replace(s: AdventureSessionService, id: String, token: String, key: StringName) -> bool:
	return AdventureRunCommand.execute(s, func() -> bool:
		var hero := s._get_hero(id)
		if not s._camp_is_available() or hero == null or not hero.learned_talents.has("secret_recipes"):
			return false
		var recipe := AdventurePotionService.find_recipe(key)
		var info: Dictionary = locations(s.current_run).get(token, {})
		var item := _filled(key)
		if info.is_empty() or item == null or item == info.item or not AdventurePotionService.can_pay(s.current_run, hero, recipe):
			return false
		if info.has("stack"):
			info.stack.item_data = item
		else:
			info.owner.consumable_slots[info.slot] = item
		for element in recipe.ingredients:
			hero.ranger_element_inventory[element] -= 1
		return true)
