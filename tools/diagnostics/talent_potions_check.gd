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
	_camp(false)
	_camp(true)
	_use()
	_breath()
	var map := BattleMapData.new()
	for direction in 6:
		_check(BattleHexLines.fan(map, Vector2i(5, 4), direction, 4).size() == 12, "rotation symmetry")
	map.layout_rows = PackedStringArray(["......", ".#....", "......"])
	var fan := BattleHexLines.fan(map, Vector2i(0, 1), 0, 4)
	_check(not fan.has(Vector2i(2, 1)) and not fan.has(Vector2i(1, 1)), "solid blocks breath")
	print("TALENT_POTIONS: %d failures" % failures)
	get_tree().quit(failures)


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("TALENT_POTIONS: FAIL " + label)


func _new() -> BattleController:
	var c := EnemyReworkFixture.create([&"phalanx"])
	for u in c.player_units:
		if u.is_ranger():
			c.current_unit = u
			u.is_deployed = true
			u.set_hex_cell(Vector2i(2, 4), c.map_data)
			u.start_turn(c.config)
			u.prepare_battle_deck(c.rng)
	return c


func _camp(full: bool) -> void:
	var s := AdventureSessionService.new()
	var store := MemoryStore.new("potions")
	s.save_store = store
	var run := AdventureRunLifecycle.build_run(1302, AdventureDefinition.new())
	s.current_run = run
	var hero: CharacterState
	for member in run.party:
		if member.character_data.character_class == CardEnums.CardClass.RANGER:
			hero = member
	var id := hero.adventure_character_id
	hero.learned_talents = PackedStringArray(["kick", "initiative", "frenzy"])
	hero.gain_talent_progress("curse", 2)
	hero.ranger_element_inventory = {1: 3, 2: 4, 3: 4, 4: 4}
	var stone := AdventurePotionService.find_recipe(&"stone")
	var opt := {"recipe": "blast"}
	if full:
		hero.consumable_slots = [stone, stone]
		while hero.get_inventory_item_count() < hero.inventory_capacity:
			CharacterEquipmentModel.add_inventory_item(hero, stone)
	_check(not AdventurePotionService.can_brew(run, hero, AdventurePotionService.SECRET[0]), "locked recipe")
	_check(not AdventureTalentService.learn(s, id, 3, "secret_recipes", "curse", {"recipe": "breath"}), "ordinary only")
	_check(AdventureTalentService.learn(s, id, 3, "secret_recipes", "curse", opt), "learn")
	if full:
		_check(AdventureFlask.pending(run, hero) == &"blast" and not AdventureFlask.claim(s, id), "full bag")
		s.current_run = store._deserialize_run(JSON.parse_string(JSON.stringify(store.saved)))
		hero = s._get_hero(id)
		hero.consumable_slots[0] = null
		_check(AdventureFlask.claim(s, id) and not AdventureFlask.claim(s, id), "one pending claim after reload")
		s.free()
		return
	var mate := AdventureSalvageService.warrior(run)
	_check(hero.consumable_slots[0].refillable and hero.ranger_element_inventory[1] == 3, "free first fill")
	_check(s.change_potion_slot(id, 0), "backpack")
	var stack_id: String = mate.inventory.back().stack_id
	_check(s.change_potion_slot(mate.adventure_character_id, 0, stack_id), "transfer flask")
	var token: String = AdventureFlask.locations(run).keys()[0]
	_check(not AdventureFlask.replace(s, id, token, &"stone"), "camp only")
	run.adventure_flags["interfloor_camp"] = true
	store.reject = true
	_check(not AdventureFlask.replace(s, id, token, &"stone") and hero.ranger_element_inventory[3] == 4, "failed save")
	store.reject = false
	_check(AdventureFlask.replace(s, id, token, &"stone") and mate.consumable_slots[0].recipe_id == &"stone", "replace")
	_check(not AdventureFlask.replace(s, id, token, &"blast") and hero.ranger_element_inventory[3] == 4 - stone.ingredients.count(3), "stale request")
	_check(s.brew_potion(id, &"breath") and hero.ranger_element_inventory[1] == 0 and not run.adventure_flags.has("recipe_breath"), "secret craft only")
	s.free()


func _use() -> void:
	var c := _new()
	var u := c.current_unit
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	u.character_state.consumable_slots[0] = AdventureFlask._filled(&"stone")
	_check(ConsumableBattleService.use(c, u, 0), "flask used")
	u.start_turn(c.config)
	_check(u.character_state.consumable_slots[0] != null and not ConsumableBattleService.can_use(c, u, 0), "once per battle")
	u.character_state.consumable_slots[1] = AdventurePotionService.find_recipe(&"flight")
	_check(ConsumableBattleService.use(c, u, 1) and u.is_flying(), "flight")
	var card := u.hand.back() as CardData
	var cell := Vector2i(4, 4)
	_check(not c.play_card(u, card, [c.enemy_units[0].cell]), "occupied landing rejected")
	var before := u.current_ap
	_check(card.card_id == CardIds.SKY_STRIKE and c.play_card(u, card, [cell], {"equipment_slot":u.get_attack_weapon_options()[0].slot}), "sky strike")
	_check(u.cell == cell and c.resolution_runner.has_pending_unit_target_choice(), "choice only after landing")
	c.resolution_runner.submit_unit_target_choice()
	_check(u.current_ap == before and not u.hand.has(card), "skip without cost")
	var status := u.get_status("consumable_flight")
	for i in 2:
		u.start_turn(c.config)
		var count := u.hand.size()
		status.on_turn_start(u)
		status.on_turn_start(u)
		_check(u.hand.size() == count + 1, "one card")
		u.exile_expiring_temporary_cards(c)
		_check(u.hand.size() == count, "unplayed expires")
		status.on_turn_end(u)
	u.remove_expired_statuses()
	_check(not u.is_flying(), "flight expired")
	SecretPotionStatus.drink(c, u, AdventurePotionService.find_recipe(&"invisibility"))
	for i in 3:
		_check(u.is_stealthed(), "hidden")
		u.leave_stealth()
		u.get_status("consumable_invisibility").on_turn_end(u, {"controller": c})
		u.start_turn(c.config)
	u.remove_expired_statuses()
	_check(u.is_stealthed() and not u.has_status("consumable_invisibility"), "last stealth")


func _breath() -> void:
	var c := _new()
	var u := c.current_unit
	var e := c.enemy_units[0]
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	e.set_hex_cell(Vector2i(4, 4), c.map_data)
	var ally := c.player_units[0] if c.player_units[0] != u else c.player_units[1]
	ally.is_deployed = true
	ally.set_hex_cell(Vector2i(3, 4), c.map_data)
	var hp := e.get_current_health()
	var friend_hp := ally.get_current_health()
	SecretPotionStatus.drink(c, u, AdventurePotionService.find_recipe(&"breath"))
	var card := u.hand.back() as CardData
	_check(not card.reward_eligible and card.effect.preview_affected_cells({"controller":c, "user":u}, e.cell).has(ally.cell), "preview friendly fire")
	_check(c.play_card(u, card, [e.cell]), "play breath")
	_check(hp - e.get_current_health() >= 12 and friend_hp - ally.get_current_health() >= 12, "friendly fire")
	_check(c.surface_state.get_element(Vector2i(5, 4)) == BattleSurfaceState.Element.FIRE, "also empty cells")
