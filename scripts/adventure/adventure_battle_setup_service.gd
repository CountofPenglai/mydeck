extends RefCounted
class_name AdventureBattleSetupService

## Locks encounter identity, battlefield generation and danger before entering battle.
static func _create_legacy_payload(run: PartyRunState, room: AdventureRoomState, tier: int, extra: Dictionary = {}) -> Dictionary:
	var payload := extra.duplicate(true)
	# 自动探索与手动重试共用此入口，待定精英不能沿用普通战斗进度的tier。
	if room.room_type == AdventureEnums.RoomType.ELITE_BATTLE:
		tier = AdventureEnums.EncounterTier.ELITE
	elif room.room_type == AdventureEnums.RoomType.BOSS_BATTLE:
		tier = AdventureEnums.EncounterTier.BOSS
	var fixed := AdventureEncounterContent.get_encounter(room)
	if not fixed.is_empty() and (room.is_combat_room() or room.content_id in ["supper", "nail"]):
		tier = int(fixed.get("tier", tier))
	else:
		fixed = {}
	var seed := int(fixed.get("seed", AdventureMapGenerator.derive_seed(run.run_seed, "encounter", room.room_id.hash() + run.floor_index * 1000)))
	var chapter := EnemyCatalogRouter.chapter_for_floor(run.floor_index)
	var encounter := fixed
	if encounter.is_empty():
		if chapter == 1 and tier == AdventureEnums.EncounterTier.ELITE:
			encounter = ChapterOneEliteSelection.pick(ChapterOneEliteSelection.POOL, StringName(run.adventure_flags.get(ChapterOneEliteSelection.HISTORY_KEY, "")), run.random_streams.get_stream(&"enemies"))
			if encounter.is_empty():
				return {}
			run.adventure_flags[ChapterOneEliteSelection.HISTORY_KEY] = str(encounter.id)
		else:
			encounter = EnemyCatalogRouter.pick_with_rng(chapter, tier, run.random_streams.get_stream(&"enemies"))
	if not encounter.has("enemy_configs"):
		encounter["enemy_configs"] = AdventureEnemySnapshot.generate(chapter, encounter.get("enemies", []))
	if chapter == 1 and tier == AdventureEnums.EncounterTier.ELITE:
		encounter["tier"] = tier
		encounter["seed"] = seed
		room.runtime_data["encounter"] = encounter.duplicate(true)
		room.runtime_data.erase("encounter_pending")
	# 锁定奇物和下一场整备，重开同一场战斗时继续读取该快照。
	var effects := {"event": str(extra.get("event_id", "")), "powers": AdventureCurios.powers(run)}
	for key in ["camp_armor", "shadow_guard", "wage_debt", "cracked_pillar"]:
		if key == "cracked_pillar" and (chapter != 2 or tier != AdventureEnums.EncounterTier.BOSS):
			continue
		if run.adventure_flags.has(key):
			effects[key] = run.adventure_flags[key]
			run.adventure_flags.erase(key)
	payload.merge({
		"adventure_effects": effects,
		"room_id": room.room_id,
		"encounter_tier": tier,
		"battle_seed": seed,
		"enemy_chapter": chapter,
		"encounter_id": str(encounter.get("id", "")),
		"enemy_archetypes": (encounter.get("enemies", []) as Array).duplicate(),
		"enemy_configs": encounter.enemy_configs.duplicate(true),
		"enemy_health_percent": run.enemy_health_percent,
		"starting_hand_bonus": 1 if bool(run.adventure_flags.get("tactical_rehearsal", false)) else 0,
		"battlefield_seed": AdventureMapGenerator.derive_seed(seed, "battlefield_layout", 0),
		"battlefield_generation_version": 1,
		"generate_battlefield_features": tier != AdventureEnums.EncounterTier.BOSS,
	}, true)
	payload["force_abyss_features"] = roll_chapter_one_abyss(run, chapter, tier, int(payload.battlefield_seed))
	run.adventure_flags.erase("tactical_rehearsal")
	if not AdventureBattleDangerService.valid_lineup(encounter, tier):
		return {}
	payload["danger_snapshot"] = AdventureBattleDangerService.lock_entry(run.floor_state, chapter, tier, encounter, run.random_streams.get_stream(&"enemies"))
	return payload

static func roll_chapter_one_abyss(run: PartyRunState, chapter: int, tier: int, _battlefield_seed: int) -> bool:
	if run == null or chapter != 1 \
			or (tier != AdventureEnums.EncounterTier.STRONG \
			and tier != AdventureEnums.EncounterTier.ELITE):
		return false
	const MISS_KEY := "chapter_1_battlefield_abyss_misses"
	var misses := int(run.adventure_flags.get(MISS_KEY, 0))
	var generated := misses >= 2
	if not generated:
		var rng := run.random_streams.get_stream(&"battle")
		var chance := 75 if tier == AdventureEnums.EncounterTier.ELITE else 50
		generated = rng.randi_range(1, 100) <= chance
	run.adventure_flags[MISS_KEY] = 0 if generated else misses + 1
	return generated


static func create_payload(run: PartyRunState, room: AdventureRoomState, tier: int, extra: Dictionary = {}) -> Dictionary:
	return try_create_payload(run, room, tier, extra).payload


static func try_create_payload(run: PartyRunState, room: AdventureRoomState, tier: int, extra: Dictionary = {}) -> Dictionary:
	var failure := {"ok": false, "payload": {}, "errors": PackedStringArray()}
	if run == null or room == null:
		failure.errors.append("冒险或房间缺失")
		return failure
	if run.pending_transaction != null and run.pending_transaction.transaction_type == AdventureEnums.TransactionType.BATTLE:
		if str(run.pending_transaction.payload.get("room_id", "")) == room.room_id:
			return {"ok": true, "payload": run.pending_transaction.payload.duplicate(true), "errors": PackedStringArray()}
		failure.errors.append("仍有未完成战斗")
		return failure
	var original_room := room.runtime_data.duplicate(true)
	var original_flags := run.adventure_flags.duplicate(true)
	var original_random := run.random_streams.to_dict()
	var payload := _create_legacy_payload(run, room, tier, extra)
	var scenario := AdventureBattleScenarioBuilder.build(run, payload) if not payload.is_empty() else null
	if scenario == null or scenario.enemies.size() != payload.enemy_archetypes.size():
		failure.errors.append("遭遇中的敌人配置不完整")
	else:
		var rng := run.random_streams.get_stream(&"battle")
		var template := BattleMapTemplateService.select(int(payload.enemy_chapter), int(payload.encounter_tier), payload.enemy_archetypes, 0, rng)
		var is_boss := int(payload.encounter_tier) == AdventureEnums.EncounterTier.BOSS
		var use_scene_map := is_boss and template == null
		var map := BattleMapTemplateService.freeze_fixed_map(scenario.map_data) if use_scene_map else BattleMapTemplateService.build(template, 0, bool(payload.force_abyss_features), rng, int(payload.encounter_tier))
		# 有专属场地的首领依赖场地机制，模板错误时回滚入场，不以通用地图替代。
		if map == null and not is_boss:
			template = BattleMapTemplateService.get_template(&"compatibility_field")
			map = BattleMapTemplateService.build(template, 0, bool(payload.force_abyss_features), rng, int(payload.encounter_tier))
			payload["battlefield_fallback"] = true
		if map == null or map.player_deployment_cells.size() < run.get_active_party().size():
			failure.errors.append("地图构建失败或部署容量不足")
		else:
			var spawn := BattleMapTemplateService.plan_spawns(map, scenario.get_enemy_states(), 0, rng)
			if not spawn.ok:
				failure.errors.append_array(spawn.errors)
			else:
				payload["battlefield_generation_version"] = 2
				payload["battlefield_layout"] = BattleLayoutSnapshot.encode(map, &"fixed_boss" if use_scene_map else template.template_id, 1 if use_scene_map else template.version, spawn.cells)
				payload["generate_battlefield_features"] = false
				if not is_boss:
					AdventureDangerService.enter_battle(run.floor_state)
				_finish_random_snapshot(run, payload)
				return {"ok": true, "payload": payload, "errors": PackedStringArray()}
	room.runtime_data = original_room
	run.adventure_flags = original_flags
	run.random_streams = RunRandomStreams.from_dict(original_random)
	return failure


## 场地生成完成后才冻结运行起点；序号和快照随入场事务一起保存／回滚。
static func _finish_random_snapshot(run: PartyRunState, payload: Dictionary) -> void:
	var serial := int(run.adventure_flags.get("battle_serial", 0)) + 1
	run.adventure_flags["battle_serial"] = serial
	payload["battle_id"] = "battle_%d_%s_%d" % [run.floor_index, payload.room_id, serial]
	payload["battle_rng_start"] = BattleRandomContext.capture(run.random_streams.get_stream(&"battle"))
