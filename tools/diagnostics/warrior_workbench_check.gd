extends Node

class MemoryStore extends AdventureSaveStore:
	var reject := false
	var saved := {}
	func save_run(run: PartyRunState) -> Error:
		if reject:
			return ERR_FILE_CANT_WRITE
		saved = _serialize_run(run)
		return OK if AdventureSaveSchema.get_payload_status(saved) == AdventureSaveSchema.PayloadStatus.CURRENT else ERR_INVALID_DATA


var failures := 0


func _ready() -> void:
	var session := AdventureSessionService.new()
	var store := MemoryStore.new("workbench_check")
	session.save_store = store
	var run := AdventureRunLifecycle.build_run(1302, AdventureDefinition.new())
	session.current_run = run
	var hero := AdventureSalvageService.warrior(run)
	var gear := load("res://resources/items/iron_rock_pair.tres") as EquipmentData
	var ids := PackedStringArray()
	for i in range(4):
		_check(CharacterEquipmentModel.add_inventory_item(hero, gear), "add same-name gear")
		ids.append(hero.inventory.back().stack_id)
	_check(not session.use_workbench(&"salvage", ids[0]), "outside camp")
	run.adventure_flags["interfloor_camp"] = true
	var before := store._serialize_run(run)
	store.reject = true
	_check(not session.use_workbench(&"salvage", ids[0]) and before == store._serialize_run(run), "failed save rolls back item and scrap")
	store.reject = false
	var view := AdventureWorkbenchView.new()
	view.configure(session)
	view._confirm(ids[0], gear.item_name, 2)
	_check(run.scrap == 0, "confirmation does not consume")
	view._submit(&"salvage", ids[0])
	view.free()
	_check(run.scrap == 2 and not session.use_workbench(&"salvage", ids[0]), "one salvage per item")
	_check(not session.use_workbench(&"polish", ids[2]), "insufficient scrap")
	_check(session.use_workbench(&"salvage", ids[1]) and run.scrap == 4, "two rare items yield four")
	_check(session.use_workbench(&"polish", ids[2]) and run.scrap == 0, "polish bag weapon")
	for index in [2, 3]:
		var slot := "weapon" if index == 2 else "reserve_weapon"
		_check(session.equip_inventory_item(hero.adventure_character_id, ids[index], slot).ok, "equip " + slot)
	_check(not session.use_workbench(&"salvage", ids[2]), "cannot salvage equipped")
	run.scrap = 5
	_check(not session.use_workbench(&"polish", ids[2]), "cannot polish twice")
	var supplies := run.camp_supplies
	_check(session.use_workbench(&"supply") and run.scrap == 2 and run.camp_supplies == supplies + 1, "craft supplies")
	var restored := store._deserialize_run(JSON.parse_string(JSON.stringify(store.saved)))
	_check(restored.scrap == 2, "restore scrap")
	var saved := AdventureSalvageService.warrior(restored)
	var unit := BattleController.new()._create_runtime_character_state(saved)
	var profile := unit.build_strike_profile_object()
	_check(profile.primary_base_damage == 4 and profile.offhand_base_damage == 3, "only main hand boosted")
	_check(unit.reserve_weapon_equipment.base_damage == 3 and gear.base_damage == 3 and saved.weapon_equipment.base_damage == 3, "independent same-name weapon and template")
	var both := gear.duplicate(false) as EquipmentData
	both.back_face = gear
	var panel := both.with_adventure_modifiers({"polished": true})
	_check(panel.back_face.base_damage == 4 and both.back_face.base_damage == 3, "both faces isolated")
	_check(session.unequip_item(hero.adventure_character_id, "weapon").ok, "unequip polished")
	_check(session.use_workbench(&"salvage", ids[2]) and run.scrap == 4 and not hero.equipment_adventure_modifiers.has(ids[2]), "salvage clears modifiers")
	_check(session.use_workbench(&"polish", ids[3]) and run.scrap == 0, "can polish equipped reserve")
	session.free()
	if failures == 0:
		print("warrior_workbench_check PASS")
	get_tree().quit(1 if failures else 0)


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error("FAIL " + label)
		failures += 1
