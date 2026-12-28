extends RefCounted
class_name AdventureReforge

## 重铸归属战士，效果随武器实例。转移只删重铸字段，保留两把武器原有的打磨。
const PRICE := 4
const NAMES := {"chain": "连锋", "quick": "迅捷", "counter": "反震"}
const EFFECTS := {
	"chain": "每个自身回合首次用本武器打击后，追击原目标一次。",
	"quick": "每个自身回合首次使用本武器打出攻击牌时，少消耗 1 AP。",
	"counter": "每个行动回合首次受到本武器范围内的敌人攻击后，对其反击一次。",
}


static func weapons(run: PartyRunState) -> Dictionary:
	var choices := {}
	for hero in run.party:
		for slot in ["weapon", "reserve_weapon"]:
			var gear := CharacterEquipmentModel.get_slot_equipment(hero, slot)
			var id := str(hero.equipment_instance_ids.get(slot, ""))
			if gear != null and gear.is_weapon() and not id.is_empty():
				var label := "当前" if slot == "weapon" else "备战"
				choices[id] = "%s · %s · %s" % [hero.get_character_name(), label, gear.item_name]
	for i in run.party[0].inventory.size():
		var stack := run.party[0].inventory[i]
		if stack.item_data is EquipmentData and stack.item_data.is_weapon():
			choices[stack.stack_id] = "背包第 %d 格 · %s" % [i + 1, stack.item_data.item_name]
	return choices


static func apply(run: PartyRunState, smith: CharacterState, id: String, effect: String, initial := false) -> bool:
	if smith == null or not NAMES.has(effect) or not weapons(run).has(id):
		return false
	if not initial and (not smith.learned_talents.has("forge") or run.scrap < PRICE):
		return false
	var mods := smith.equipment_adventure_modifiers
	var owner := smith.adventure_character_id
	var selected: Dictionary = mods.get(id, {})
	if selected.has("smith") and (selected.smith != owner or selected.get("reforge") == effect):
		return false
	for old_id in mods.keys():
		var old: Dictionary = mods[old_id]
		if old.get("smith") == owner:
			old.erase("smith")
			old.erase("reforge")
			if old.is_empty():
				mods.erase(old_id)
	selected["smith"] = owner
	selected["reforge"] = effect
	mods[id] = selected
	if not initial:
		run.scrap -= PRICE
	return true
