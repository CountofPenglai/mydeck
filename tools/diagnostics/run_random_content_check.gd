extends Node

var failures := 0

func _ready() -> void:
	_check(load("res://scripts/enemies/enemy_catalog_router.gd").has_method("create_deck_rule"), "snapshot-only deck rule entry point")
	for fixture in [[1, "hungry_fish"], [2, "gray_shield_guard"], [2, "blood_construct"], [2, "triumph_statue"]]:
		var first_rng := RunRandomStreams.create(9123).get_stream(&"enemies")
		var second_rng := RunRandomStreams.create(9123).get_stream(&"enemies")
		var records := AdventureEnemySnapshot.generate(fixture[0], [fixture[1]], first_rng)
		var enemy := EnemyCatalogRouter.create_enemy(fixture[0], StringName(fixture[1]), 0, second_rng)
		var copy := AdventureEnemySnapshot.restore(fixture[0], records[0])
		_check(copy != null, "snapshot restores including passive empty-deck enemies: " + fixture[1])
		if copy != null:
			_check(_deck_ids(copy.deck) == _deck_ids(enemy.deck) and first_rng.state == second_rng.state, "deck-only generation keeps recipe and RNG consumption: " + fixture[1])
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
	# 第一章精英在实际入场时抽选。普通遭遇仍须在生成地图时冻结真实牌组。
	_check(room != null and ChapterOneEliteSelection.is_pending(run, room), "elite identity deferred until entry")
	var fixed := AdventureEncounterContent.get_encounter(normal)
	_check(AdventureEnemySnapshot.validate(fixed.get("enemies"), fixed.get("enemy_configs"), 1), "frozen ordinary enemy decks")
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
	_check(AdventureSaveSchema.get_payload_status(broken) == AdventureSaveSchema.PayloadStatus.CORRUPT, "missing frozen deck is corrupt, never rerolled")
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
				if value.runtime_data.has("danger_encounter"):
					value.content_id = event_id
					value.runtime_data.erase("danger_encounter")
					break
			_check(AdventureSaveSchema.get_payload_status(broken) == AdventureSaveSchema.PayloadStatus.CORRUPT, "missing danger encounter rejected: %s/%d" % [event_id, danger])
	broken = encoded.duplicate(true)
	for value in broken.floor.rooms:
		if value.runtime_data.has("encounter") and not value.runtime_data.encounter.enemy_configs[0].get("cards", []).is_empty():
			value.runtime_data.encounter.enemy_configs[0].cards[0].count = 1.5
			break
	_check(AdventureSaveSchema.get_payload_status(broken) == AdventureSaveSchema.PayloadStatus.CORRUPT, "fractional deck count rejected")
	room.content_revealed = true
	before = run.random_streams.to_dict()
	for i in range(3):
		AdventureEncounterPreviewService.describe(run, room)
	_check(run.random_streams.to_dict() == before, "encounter preview read only")
	var prepared := AdventureBattleSetupService.try_create_payload(run, room, AdventureEnums.EncounterTier.ELITE)
	_check(prepared.ok, "battle payload")
	_check(prepared.payload.has("enemy_configs"), "battle keeps enemy snapshots")
	var scenario := AdventureBattleScenarioBuilder.build(run, prepared.payload)
	_check(scenario != null and scenario.get_enemy_states()[0].adventure_deck_locked, "builder restores locked deck")
	run.begin_transaction(AdventureEnums.TransactionType.BATTLE, "check_battle", prepared.payload)
	broken = store._serialize_run(run)
	broken.pending.payload.erase("enemy_configs")
	_check(AdventureSaveSchema.get_payload_status(broken) == AdventureSaveSchema.PayloadStatus.CORRUPT, "missing pending battle deck rejected")
	var controller := BattleController.new()
	controller.setup(scenario)
	for i in range(scenario.enemies.size()):
		_check(_deck_ids(controller.units.filter(func(u): return u.enemy_state != null)[i].enemy_state.deck) == _deck_ids(scenario.enemies[i].deck), "runtime keeps exact deck multiset")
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

func _deck_ids(deck: Array) -> Dictionary:
	var result := {}
	for stack in deck:
		result[str(stack.card_data.card_id)] = int(result.get(str(stack.card_data.card_id), 0)) + stack.count
	return result
