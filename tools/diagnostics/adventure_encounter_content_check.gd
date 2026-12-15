extends Node
var failures := 0

func _ready() -> void:
	_test_active_encounters()
	var path := "res://scripts/adventure/adventure_encounter_content.gd"
	if not ResourceLoader.exists(path):
		printerr("HEX_ENCOUNTER_CONTENT: fixed encounter allocation missing")
		get_tree().quit(1)
		return
	var content: Script = load(path)
	var floor := AdventureFloorState.new()
	floor.floor_seed = 67394
	floor.current_room_id = "start"
	for i in range(7):
		var room := AdventureRoomState.new()
		room.room_id = "start" if i == 0 else "room%d" % i
		room.cell = Vector2i(i,0)
		room.room_type = AdventureEnums.RoomType.START if i == 0 else AdventureEnums.RoomType.NORMAL_BATTLE
		floor.rooms.append(room)
	var event := AdventureRoomState.new()
	event.room_id = "event"
	event.cell = Vector2i(2,1)
	event.room_type = AdventureEnums.RoomType.EVENT
	event.content_id = "adventurer_remains"
	floor.rooms.append(event)
	content.populate(floor)
	for i in range(1,7):
		var encounter: Dictionary = floor.rooms[i].runtime_data.get("encounter", {})
		_check(not encounter.get("id","").is_empty() and not encounter.get("enemies",[]).is_empty(), "fixed real encounter")
		var expected_tier := AdventureEnums.EncounterTier.WEAK if i <= 2 else (AdventureEnums.EncounterTier.MIXED if i <= 4 else AdventureEnums.EncounterTier.STRONG)
		_check(encounter.get("tier", -1) == expected_tier, "preserve weak/mixed/strong progression in stable map order")
	var danger_encounter: Dictionary = event.runtime_data.get("danger_encounter",{})
	_check(not danger_encounter.is_empty() and danger_encounter.get("tier",-1) in [0,1,2], "placeholder ordinary encounter fixed early")
	var before := floor.to_dict()
	floor.danger = 24
	floor.rooms[1].content_revealed = true
	content.populate(floor)
	_check(floor.rooms[1].runtime_data == before.rooms[1].runtime_data, "reveal/danger never reroll enemies")
	var restored := AdventureFloorState.from_dict(floor.to_dict())
	content.populate(restored)
	_check(restored.rooms[1].runtime_data == floor.rooms[1].runtime_data, "save/load no reroll")
	print("HEX_ENCOUNTER_CONTENT: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(0 if failures == 0 else 1)

func _test_active_encounters() -> void:
	var excluded := [&"unclean_one", &"kraken", &"creation_shard", &"blood_construct", &"flesh_spawn", &"corrupt_heart_veil", &"triumph_statue"]
	var cards := [CardIds.ENEMY_OMEN_MELEE, CardIds.ENEMY_OMEN_RANGED, CardIds.MONSTER_GUARD_HISS,
			CardIds.MONSTER_EMPTY_EYE, CardIds.MONSTER_ENLIGHTENED_TUMOR, CardIds.MONSTER_IRRADIATED_GLAND,
			CardIds.ENEMY_CH1_VERDANT_STRIKE, CardIds.ENEMY_CH1_ROOTED_INSIGHT, CardIds.ENEMY_CH1_CANOPY_SHAPE,
			CardIds.ENEMY_CH1_WILD_SHAPE, CardIds.ENEMY_CH2_RALLY_LINE, CardIds.ENEMY_CH2_WATCHFUL_STANCE,
			CardIds.ENEMY_CH2_DARK_BARGAIN, CardIds.CURSE_INDUSTRY_UNIVERSAL_LOVE]
	var rng := RunRandomStreams.create(20261215).get_stream(&"enemies")
	for chapter in [1, 2]:
		var seen := {}
		for tier in AdventureEnums.EncounterTier.values():
			for i in range(32):
				var entry := EnemyCatalogRouter.pick_with_rng(chapter, tier, rng)
				_check(not entry.get("enemies", []).is_empty(), "no empty encounter after archiving")
				for id in entry.get("enemies", []):
					_check(not excluded.has(StringName(id)), "archived enemy in encounter: " + str(id))
					seen[id] = true
		# 验证全部可抽牌位，不能靠某次恰好没有抽到旧牌来断言下架。
		if chapter == 2:
			seen[&"military_god_remains"] = true
		for id in seen:
			var rule := EnemyCatalogRouter.create_deck_rule(chapter, StringName(id))
			if not EnemyMoveCatalog.ids(chapter, StringName(id)).is_empty():
				var data := EnemyCatalogRouter.create_enemy(chapter, StringName(id), 0).enemy_data
				_check(rule == null and not data.moves.is_empty(), "move pool instead of deck: " + str(id))
				for move in data.moves:
					for action in move.action_ids:
						_check(not cards.has(StringName(action)) and data.action_limits.has(StringName(action)), "available action: " + action)
				continue
			_check(rule != null and not rule.generate_deck(0, rng).is_empty(), "active deck: " + str(id))
			for stack in rule.fixed_cards + rule.random_pool:
				_check(not cards.has(stack.card_data.card_id), "archived fixed card: " + str(id))
			for slot in rule.category_slots:
				for candidate in slot.entries:
					_check(not cards.has(candidate.card.card_id), "archived random card: " + str(id))


func _check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		printerr("HEX_ENCOUNTER_CONTENT: "+message)
