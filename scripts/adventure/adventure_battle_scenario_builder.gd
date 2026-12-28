extends RefCounted
class_name AdventureBattleScenarioBuilder

## Builds battle-local state from the already persisted encounter payload.
static func build(run: PartyRunState, payload: Dictionary) -> BattleScenario:
	var template := load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario
	if template == null:
		return null
	var scenario := template.duplicate(true) as BattleScenario
	scenario.scene_prototype = null
	scenario.players.clear()
	for hero in run.get_active_party():
		scenario.players.append(hero)
	scenario.enemies.clear()
	var tier := int(payload.get("encounter_tier", AdventureEnums.EncounterTier.WEAK))
	var archetypes: Variant = payload.get("enemy_archetypes")
	var configs: Variant = payload.get("enemy_configs")
	var enemy_chapter := int(payload.get("enemy_chapter", 0))
	if not AdventureEnemySnapshot.validate(archetypes, configs, enemy_chapter):
		return null
	var enemy_health_percent := clampi(
		int(payload.get("enemy_health_percent", run.enemy_health_percent)), 1, 1000
	)
	for record in configs:
		var enemy := AdventureEnemySnapshot.restore(enemy_chapter, record)
		if enemy == null:
			return null
		enemy.max_health_percent = enemy_health_percent
		enemy.current_health = enemy.get_max_health()
		scenario.enemies.append(enemy)
	scenario.seed = int(payload.get("battle_seed", run.run_seed))
	scenario.battle_id = str(payload.get("battle_id", ""))
	scenario.battle_rng_start = (payload.get("battle_rng_start", {}) as Dictionary).duplicate(true)
	if payload.has("battle_rng_start") and not BattleRandomContext.is_valid_snapshot(scenario.battle_rng_start):
		return null
	scenario.adventure_effects = (payload.get("adventure_effects", {}) as Dictionary).duplicate(true)
	scenario.danger_snapshot = (payload.get("danger_snapshot", {}) as Dictionary).duplicate(true)
	scenario.generate_battlefield_features = bool(payload.get("generate_battlefield_features", true))
	scenario.feature_chapter = enemy_chapter
	scenario.feature_encounter_tier = tier
	scenario.feature_seed = int(payload.get("battlefield_seed", scenario.seed))
	scenario.force_abyss_features = bool(payload.get("force_abyss_features", false))
	var generation: Variant = payload.get("battlefield_generation_version", 1)
	if not (generation is int or generation is float) or int(generation) != generation or int(generation) not in [1, 2]:
		return null
	if not scenario.battle_id.is_empty() and int(generation) != 2:
		return null
	if int(generation) == 2:
		if not payload.get("battlefield_layout") is Dictionary:
			return null
		var layout: Dictionary = payload.battlefield_layout
		scenario.map_data = BattleLayoutSnapshot.decode(layout)
		if scenario.map_data == null:
			return null
		scenario.authored_enemy_spawn_cells = BattleLayoutSnapshot.decode_enemy_cells(layout)
		if scenario.authored_enemy_spawn_cells.size() != scenario.enemies.size() or scenario.enemies.size() != archetypes.size() \
				or scenario.map_data.player_deployment_cells.size() < scenario.players.size():
			return null
		scenario.generate_battlefield_features = false
	if scenario.battle_config != null:
		scenario.battle_config = scenario.battle_config.duplicate(true) as BattleConfig
		scenario.battle_config.starting_hand_size += int(payload.get("starting_hand_bonus", 0))
	return scenario
