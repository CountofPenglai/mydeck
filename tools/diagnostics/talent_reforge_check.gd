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
	_adventure()
	_battle()
	print("TALENT_REFORGE: %d failures" % failures)
	get_tree().quit(failures)


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("TALENT_REFORGE: FAIL " + label)


func _adventure() -> void:
	var s := AdventureSessionService.new()
	var store := MemoryStore.new("reforge")
	s.save_store = store
	var run := AdventureRunLifecycle.build_run(1302, AdventureDefinition.new())
	s.current_run = run
	var hero := AdventureSalvageService.warrior(run)
	var id := hero.adventure_character_id
	hero.learned_talents = PackedStringArray(["kick", "muster", "wrath"])
	hero.gain_talent_progress("curse", 2)
	var ids := []
	for i in 2:
		CharacterEquipmentModel.add_inventory_item(hero, load("res://resources/items/iron_rock_pair.tres"))
		ids.append(hero.inventory.back().stack_id)
	var options := {"weapon": ids[0], "effect": "chain"}
	_check(not AdventureTalentService.learn(s, id, 3, "forge", "curse"), "selection required")
	_check(AdventureTalentService.learn(s, id, 3, "forge", "curse", options), "initial free")
	_check(not s.use_workbench(&"reforge_quick", ids[1]), "outside camp")
	run.adventure_flags["interfloor_camp"] = true
	run.scrap = 8
	_check(s.use_workbench(&"polish", ids[0]), "polish")
	_check(not s.use_workbench(&"reforge_chain", ids[0]) and run.scrap == 4, "same choice")
	store.reject = true
	_check(not s.use_workbench(&"reforge_quick", ids[1]) and run.scrap == 4, "rollback")
	store.reject = false
	_check(s.use_workbench(&"reforge_quick", ids[1]) and run.scrap == 0, "move")
	var mods := hero.equipment_adventure_modifiers
	_check(mods[ids[0]].get("polished") and not mods[ids[0]].has("reforge") and mods[ids[1]].get("reforge") == "quick", "distinct instances")
	_check(s.equip_inventory_item(id, ids[1], "weapon").ok, "equipped")
	var loaded := store._deserialize_run(JSON.parse_string(JSON.stringify(store.saved)))
	var actor := BattleUnitState.new()
	actor.setup_player(0, BattleController.new()._create_runtime_character_state(AdventureSalvageService.warrior(loaded)), 18.0)
	_check(BattleReforge.weapon_id(actor, "quick") == ids[1], "battle copy")
	CharacterEquipmentModel.swap_active_and_reserve_weapons(actor.character_state)
	_check(BattleReforge.weapon_id(actor, "quick") == "", "inactive")
	_check(s.equip_inventory_item(id, ids[0], "weapon").ok, "return to bag")
	_check(s.use_workbench(&"salvage", ids[1]) and run.scrap == 3 and not hero.equipment_adventure_modifiers.has(ids[1]), "bonus and cleanup")
	s.free()


func _battle() -> void:
	var f := WarriorWeaponTestFixture.create("iron_rock_pair")
	var c: BattleController = f.c
	var u: BattleUnitState = f.u
	var e: BattleUnitState = f.e
	u.character_state.equipment_instance_ids.weapon = "test"
	u.character_state.equipment_adventure_modifiers.test = {"reforge": "chain"}
	var hits := []
	c.basic_attack_triggered.connect(func(ctx): hits.append(ctx.strike_id))
	c.push_action_frame(BattleActionFrame.create(func(): c.perform_strike(u, e)))
	_check(hits.size() == 2 and hits[0] != hits[1], "two independent strikes")
	_check(u.get_equipment_runtime_state(f.weapon).get_counter(IronRockPairEffect.COMPLETED) == 1, "chain and both hands share the first attack action")
	c.push_action_frame(BattleActionFrame.create(func(): c.perform_strike(u, e)))
	_check(hits.size() == 3 and u.get_equipment_runtime_state(f.weapon).get_counter(IronRockPairEffect.COMPLETED) == 2, "second action unlocks switch without repeating chain")
	u.character_state.equipment_adventure_modifiers.test.reforge = "quick"
	var card := load("res://resources/cards/battle_charge.tres") as CardData
	_check(c.get_card_ap_cost(u, card) == 1 and c.get_card_ap_cost(u, card) == 1, "pure discount")
	u.notify_card_ap_cost_paid(card)
	_check(c.get_card_ap_cost(u, card) == 2, "consumed")
	u.start_turn(c.config)
	_check(c.get_card_ap_cost(u, card) == 1, "new turn")
	u.character_state.equipment_adventure_modifiers.test.reforge = "counter"
	hits.clear()
	c.current_unit = e
	c.push_action_frame(BattleActionFrame.create(func():
		c.apply_damage(e, u, 1, "test", {"attack": true})
		c.apply_damage(e, u, 1, "test", {"attack": true})))
	_check(hits.size() == 1, "one counter despite two attacks in the same turn")
	# 同一轮中开始一个新行动回合就要刷新，不能依赖 battle_round。
	c.active_turn_serial += 1
	c.push_action_frame(BattleActionFrame.create(func(): c.apply_damage(e, u, 1, "test", {"attack": true})))
	_check(hits.size() == 2, "counter refreshed on next turn")
