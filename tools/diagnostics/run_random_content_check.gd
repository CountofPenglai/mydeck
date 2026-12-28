extends Node

var failures := 0

func _ready() -> void:
	_test_rarity_progress()
	for fixture in [[1, "hungry_fish"], [2, "gray_shield_guard"], [2, "gray_bastion_paladin"], [2, "spectral_knight"]]:
		var records := AdventureEnemySnapshot.generate(fixture[0], [fixture[1]])
		var copy := AdventureEnemySnapshot.restore(fixture[0], records[0])
		_check(copy != null and copy.deck.is_empty() and copy.enemy_data.moves.size() == records[0].moves.size(), "restore moves " + fixture[1])
	for archived in ["blood_construct", "triumph_statue", "military_god_remains"]:
		_check(not AdventureEnemySnapshot.validate([archived], [{"archetype": archived, "cards": []}], 2), "reject retired roster " + archived)
	var run := AdventureRunLifecycle.build_run(7441, AdventureDefinition.new())
	_check(run != null, "build run")
	var twin := AdventureRunLifecycle.build_run(7441, AdventureDefinition.new())
	_check(run.floor_state.to_dict() == twin.floor_state.to_dict(), "same seed content")
	var room: AdventureRoomState
	var normal: AdventureRoomState
	for candidate in run.floor_state.rooms:
		if room == null and candidate.room_type == AdventureEnums.RoomType.ELITE_BATTLE:
			room = candidate
		if normal == null and candidate.room_type == AdventureEnums.RoomType.NORMAL_BATTLE:
			normal = candidate
	# 第一章精英在实际入场时抽选。普通遭遇仍须在生成地图时冻结招式。
	_check(room != null and ChapterOneEliteSelection.is_pending(run, room), "elite identity deferred until entry")
	var fixed := AdventureEncounterContent.get_encounter(normal)
	_check(AdventureEnemySnapshot.validate(fixed.get("enemies"), fixed.get("enemy_configs"), 1), "frozen ordinary move sets")
	var before := run.random_streams.to_dict()
	var service := AdventureRewardService.new()
	# 额外商店抽取不能改变本次卡牌／装备奖励的实际内容。
	for i in range(20):
		twin.random_streams.get_stream(&"shop").randi()
	var reward := service.create_battle_reward(run, room, AdventureEnums.EncounterTier.ELITE)
	var twin_reward := service.create_battle_reward(twin, twin.floor_state.get_room(room.room_id), AdventureEnums.EncounterTier.ELITE)
	_check(reward == twin_reward, "extra shop draws do not change actual rewards")
	var after := run.random_streams.to_dict()
	_check(before.streams.card_rewards != after.streams.card_rewards, "card stream consumed")
	_check(before.streams.equipment_rewards != after.streams.equipment_rewards, "equipment stream consumed")
	_check(before.streams.shop == after.streams.shop and before.streams.enemies == after.streams.enemies, "reward isolation")
	var store := AdventureSaveStore.new("rng_content_diagnostic")
	var encoded := store._serialize_run(run)
	var retired := encoded.duplicate(true)
	retired.version = 11
	_check(AdventureSaveSchema.get_payload_status(retired) == AdventureSaveSchema.PayloadStatus.UNSUPPORTED, "retired content version cannot restore obsolete snapshots")
	_check(AdventureSaveSchema.get_payload_status(encoded) == AdventureSaveSchema.PayloadStatus.CURRENT, "valid save contract")
	var restored := store._deserialize_run(JSON.parse_string(JSON.stringify(encoded)))
	_check(restored != null and restored.random_streams.to_dict() == run.random_streams.to_dict(), "run roundtrip")
	var broken := encoded.duplicate(true)
	for value in broken.floor.rooms:
		if value.runtime_data.has("encounter"):
			value.runtime_data.encounter.erase("enemy_configs")
			break
	_check(AdventureSaveSchema.get_payload_status(broken) == AdventureSaveSchema.PayloadStatus.CORRUPT, "missing frozen moves is corrupt, never rerolled")
	broken = encoded.duplicate(true)
	for value in broken.floor.rooms:
		if value.runtime_data.has("encounter"):
			value.runtime_data.erase("encounter")
			break
	_check(AdventureSaveSchema.get_payload_status(broken) == AdventureSaveSchema.PayloadStatus.CORRUPT, "missing entire combat encounter rejected")
	# 所有危险事件在低危险时也必须持有快照；加载不得补抽缺失内容。
	for event_id in AdventureEventVariantService.CARD_ONLY_EVENTS:
		for danger in [0, 18]:
			broken = encoded.duplicate(true)
			broken.floor.danger = danger
			for value in broken.floor.rooms:
				if int(value.type) == AdventureEnums.RoomType.EVENT:
					# A generated floor need not contain either of the two card-only events.
					value.content_id = event_id
					value.runtime_data.erase("danger_encounter")
					break
			_check(AdventureSaveSchema.get_payload_status(broken) == AdventureSaveSchema.PayloadStatus.CORRUPT, "missing danger encounter rejected: %s/%d" % [event_id, danger])
	broken = encoded.duplicate(true)
	for value in broken.floor.rooms:
		if value.runtime_data.has("encounter"):
			value.runtime_data.encounter.enemy_configs[0].moves[0] = "missing_move"
			break
	_check(AdventureSaveSchema.get_payload_status(broken) == AdventureSaveSchema.PayloadStatus.CORRUPT, "changed move rejected")
	room.content_revealed = true
	before = run.random_streams.to_dict()
	for i in range(3):
		AdventureEncounterPreviewService.describe(run, room)
	_check(run.random_streams.to_dict() == before, "encounter preview read only")
	var prepared := AdventureBattleSetupService.try_create_payload(run, room, AdventureEnums.EncounterTier.ELITE)
	_check(prepared.ok, "battle payload")
	_check(prepared.payload.has("enemy_configs"), "battle keeps enemy snapshots")
	var scenario := AdventureBattleScenarioBuilder.build(run, prepared.payload)
	_check(scenario != null and not scenario.get_enemy_states()[0].enemy_data.moves.is_empty(), "builder restores moves")
	run.begin_transaction(AdventureEnums.TransactionType.BATTLE, "check_battle", prepared.payload)
	broken = store._serialize_run(run)
	broken.pending.payload.erase("enemy_configs")
	_check(AdventureSaveSchema.get_payload_status(broken) == AdventureSaveSchema.PayloadStatus.CORRUPT, "missing pending battle moves rejected")
	var controller := BattleController.new()
	controller.setup(scenario)
	for i in range(scenario.enemies.size()):
		var unit := controller.enemy_units[i]
		_check(unit.enemy_state.deck.is_empty() and unit.hand.is_empty() and unit.draw_pile.is_empty(), "runtime has no enemy deck")
	controller = null
	var state_before := run.random_streams.to_dict()
	AdventureBattleScenarioBuilder.build(run, prepared.payload)
	_check(run.random_streams.to_dict() == state_before, "battle rebuild read only")
	_check(not reward.cards.is_empty(), "actual card rewards")
	print("RUN_RANDOM_CONTENT: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(0 if failures == 0 else 1)

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("RUN_RANDOM_CONTENT: FAIL " + message)


func _test_rarity_progress() -> void:
	var run := AdventureRunLifecycle.build_run(4217, AdventureDefinition.new())
	var twin := AdventureRunLifecycle.build_run(4217, AdventureDefinition.new())
	var service := AdventureRewardService.new()
	var rules := AdventureRewardService.CardRewardRules
	var types := [AdventureEnums.EncounterTier.WEAK, AdventureEnums.EncounterTier.MIXED, AdventureEnums.EncounterTier.STRONG, AdventureEnums.EncounterTier.ELITE, AdventureEnums.EncounterTier.BOSS]
	var before := run.random_streams.to_dict()
	for chapter in 2:
		run.floor_index = chapter
		for wins in 8:
			run.floor_state.battle_victories = wins
			var p := 6 * chapter + mini(6, wins)
			var expected := [Vector2i(4 + 2*p, p), Vector2i(7 + 2*p, p), Vector2i(12 + 2*p, 1+p), Vector2i(32 + 2*p, 4+p), Vector2i(85 - 2*p, 15 + 2*p)]
			for i in types.size():
				var count := Vector2i.ZERO
				var rates := rules.rates(run, types[i])
				for roll in 100:
					var rarity := rules.rarity(rates, roll)
					count.x += int(rarity == CardEnums.Rarity.RARE)
					count.y += int(rarity == CardEnums.Rarity.EPIC)
				_check(count == expected[i], "rarity boundaries chapter %d wins %d tier %d" % [chapter, wins, i])
	_check(run.random_streams.to_dict() == before, "reading chances is pure")
	run.floor_index = 0
	_check(service.generate_shop_stock(run, run.random_streams.get_stream(&"shop")) == service.generate_shop_stock(twin, twin.random_streams.get_stream(&"shop")), "victories never bias shop stock")
	_check(AdventureShopStockFactory.restock_item(run, run.random_streams.get_stream(&"shop")) == AdventureShopStockFactory.restock_item(twin, twin.random_streams.get_stream(&"shop")), "victories never bias restock")
	var room := AdventureRoomState.new()
	room.room_type = AdventureEnums.RoomType.NORMAL_BATTLE
	var start := run.random_streams.to_dict()
	var reward := service.create_cards_only_reward(run, room, AdventureEnums.EncounterTier.STRONG)
	_check(reward.cards.size() == 9, "ordinary candidate count")
	for player in run.party:
		var offered := {}
		for entry in reward.cards:
			if entry.hero_id == player.adventure_character_id:
				var card := CardRegistry.get_card(entry.card_id)
				_check(card.is_available_to_class(player.character_data.character_class), "offer matches its owner")
				offered[card.card_id] = true
		_check(offered.size() == 3, "three distinct cards for each member")
	run.random_streams = RunRandomStreams.from_dict(start)
	_check(reward.cards == service.create_battle_reward(run, room, AdventureEnums.EncounterTier.STRONG).cards, "danger event and battle use same curve")
	room.room_type = AdventureEnums.RoomType.BOSS_BATTLE
	run.floor_index = 1
	var boss := service.create_battle_reward(run, room, AdventureEnums.EncounterTier.BOSS)
	_check(boss.cards.size() == 9 and boss.cards.all(func(card): return card.rarity in [CardEnums.Rarity.RARE, CardEnums.Rarity.EPIC]), "boss gives three per hero with rare floor")
