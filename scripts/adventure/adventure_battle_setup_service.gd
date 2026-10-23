extends RefCounted
class_name AdventureBattleSetupService

## Locks encounter identity, battlefield generation and danger before entering battle.
static func _create_legacy_payload(run: PartyRunState, room: AdventureRoomState, tier: int, extra: Dictionary = {}) -> Dictionary:
	var payload := extra.duplicate(true)
	var cards_only := str(extra.get("reward_mode", "")) == "cards_only"
	var fixed := AdventureEncounterContent.get_encounter(room, cards_only)
	if not fixed.is_empty() and (room.is_combat_room() or cards_only):
		tier = int(fixed.get("tier", tier))
	else:
		fixed = {}
	var seed := int(fixed.get("seed", AdventureMapGenerator.derive_seed(run.run_seed, "encounter", room.room_id.hash() + run.floor_index * 1000)))
	var chapter := EnemyCatalogRouter.chapter_for_floor(run.floor_index)
	var encounter := fixed if not fixed.is_empty() else EnemyCatalogRouter.pick_with_rng(chapter, tier, run.random_streams.get_stream(&"enemies"))
	if not encounter.has("enemy_configs"):
		encounter["enemy_configs"] = AdventureEnemySnapshot.generate(chapter, encounter.get("enemies", []), run.random_streams.get_stream(&"enemies"))
	payload.merge({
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
	var scenario := AdventureBattleScenarioBuilder.build(run, payload)
	if scenario != null:
		var danger := run.floor_state.danger if run.floor_state != null else 0
		var enemies: Array[EnemyState] = []
		for resource in scenario.enemies:
			if resource is EnemyState:
				enemies.append(resource)
		payload["danger_snapshot"] = AdventureBattleDangerService.create_snapshot(
			danger, chapter, enemies, AdventureMapGenerator.derive_seed(seed, "danger", 0), run.random_streams.get_stream(&"enemies")
		)
	return payload

static func roll_chapter_one_abyss(run: PartyRunState, chapter: int, tier: int, battlefield_seed: int) -> bool:
	if run == null or chapter != 1 \
			or (tier != AdventureEnums.EncounterTier.STRONG \
			and tier != AdventureEnums.EncounterTier.ELITE):
		return false
	const MISS_KEY := "chapter_1_battlefield_abyss_misses"
	var misses := int(run.adventure_flags.get(MISS_KEY, 0))
	var generated := misses >= 2
	if not generated:
		var rng := RandomNumberGenerator.new()
		rng.seed = AdventureMapGenerator.derive_seed(battlefield_seed, "abyss_roll", misses)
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
	var original_flags := run.adventure_flags.duplicate(true)
	var original_random := run.random_streams.to_dict()
	var payload := _create_legacy_payload(run, room, tier, extra)
	if int(payload.encounter_tier) == AdventureEnums.EncounterTier.BOSS:
		return {"ok": true, "payload": payload, "errors": PackedStringArray()}
	var scenario := AdventureBattleScenarioBuilder.build(run, payload)
	if scenario == null or scenario.enemies.size() != payload.enemy_archetypes.size():
		failure.errors.append("遭遇中的敌人配置不完整")
	else:
		var seed := int(payload.battle_seed)
		var template_seed := AdventureMapGenerator.derive_seed(seed, "battlefield_template", 0)
		var feature_seed := AdventureMapGenerator.derive_seed(seed, "battlefield_features_v2", 0)
		var spawn_seed := AdventureMapGenerator.derive_seed(seed, "battlefield_spawns_v2", 0)
		var template := BattleMapTemplateService.select(int(payload.enemy_chapter), int(payload.encounter_tier), payload.enemy_archetypes, template_seed)
		var map := BattleMapTemplateService.build(template, feature_seed, bool(payload.force_abyss_features))
		if map == null:
			template = BattleMapTemplateService.get_template(&"compatibility_field")
			map = BattleMapTemplateService.build(template, feature_seed, bool(payload.force_abyss_features))
			payload["battlefield_fallback"] = true
		if map == null or map.player_deployment_cells.size() < run.get_active_party().size():
			failure.errors.append("地图构建失败或部署容量不足")
		else:
			var spawn := BattleMapTemplateService.plan_spawns(map, scenario.get_enemy_states(), spawn_seed)
			if not spawn.ok:
				failure.errors.append_array(spawn.errors)
			else:
				payload["battlefield_generation_version"] = 2
				payload["battlefield_template_seed"] = template_seed
				payload["battlefield_feature_seed"] = feature_seed
				payload["battlefield_spawn_seed"] = spawn_seed
				payload["battlefield_layout"] = BattleLayoutSnapshot.encode(map, template.template_id, template.version, spawn.cells)
				payload["generate_battlefield_features"] = false
				return {"ok": true, "payload": payload, "errors": PackedStringArray()}
	run.adventure_flags = original_flags
	run.random_streams = RunRandomStreams.from_dict(original_random)
	return failure
