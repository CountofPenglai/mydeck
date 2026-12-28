extends Node

## 直接校验按地图排队、固定槽位和二阶段数值，进战重试及存档回滚由精英入场诊断覆盖。
var failures := 0
const Service = preload("res://scripts/adventure/adventure_battle_danger_service.gd")


func _ready() -> void:
	_countdowns()
	_elites()
	_assignments()
	_rank_scaling()
	_damage()
	_preview()
	print("HEX_BATTLE_DANGER: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(0 if failures == 0 else 1)


func _countdowns() -> void:
	var floor := AdventureFloorState.new()
	var rng := RunRandomStreams.create(112).get_stream(&"enemies")
	AdventureDangerService.advance(floor, "", null, 24)
	_check(floor.curse_countdowns == PackedInt32Array([2, 2, 2, 2]), "cross four thresholds")
	_check(AdventureDangerService.countdown_text(floor) == "诅咒逼近 · 2", "public first label")
	var first := Service.lock_entry(floor, 1, AdventureEnums.EncounterTier.WEAK, ChapterOneEnemyCatalog.WEAK_ENCOUNTERS[1], rng)
	_check(first.curse_id == "" and first.bonus_percent == 60, "first battle after crossing")
	AdventureDangerService.enter_battle(floor)
	floor = AdventureFloorState.from_dict(JSON.parse_string(JSON.stringify(floor.to_dict())))
	_check(AdventureDangerService.countdown_text(floor) == "下一场战斗受到诅咒强化", "saved countdown")
	var boss := Service.lock_entry(floor, 1, AdventureEnums.EncounterTier.BOSS, {"enemies": ["abyss_scale"]}, rng)
	_check(boss.source == "boss" and boss.curse_id == "gluttony" and boss.empowered_slot == -1, "boss exclusive")
	for i in 4:
		var second := Service.lock_entry(floor, 1, AdventureEnums.EncounterTier.WEAK, ChapterOneEnemyCatalog.WEAK_ENCOUNTERS[1], rng)
		_check(second.source == "danger" and second.empowered_slot == 1, "harpoon slot and queue")
		AdventureDangerService.enter_battle(floor)
		_check(floor.curse_countdowns.size() == 3 - i, "one per entry")
	_check(AdventureDangerService.countdown_text(floor).is_empty() and not AdventureDangerService.due(AdventureFloorState.new()), "no leftover")


func _elites() -> void:
	var floor := AdventureFloorState.new()
	var rng := RunRandomStreams.create(451).get_stream(&"enemies")
	var twin := RunRandomStreams.create(451).get_stream(&"enemies")
	var entry: Dictionary = ChapterOneEliteSelection.POOL[1]
	var seen := {}
	for i in 60:
		var expected := AdventureCursePool.draw(1, twin, true) if twin.randi_range(0, 1) == 1 else ""
		var actual := Service.lock_entry(floor, 1, AdventureEnums.EncounterTier.ELITE, entry, rng)
		_check(actual.curse_id == expected and rng.state == twin.state, "elite roll at zero danger")
		seen[expected] = true
	_check(seen.size() == 7 and not seen.has("unrest"), "common, chapter and uncursed elite")
	floor.curse_countdowns = PackedInt32Array([1])
	var forced := Service.lock_entry(floor, 1, AdventureEnums.EncounterTier.ELITE, entry, rng)
	_check(forced.curse_id == AdventureCursePool.draw(1, twin, true) and rng.state == twin.state, "forced elite skips optional roll")


func _assignments() -> void:
	for chapter in [1, 2]:
		for tier in [AdventureEnums.EncounterTier.WEAK, AdventureEnums.EncounterTier.MIXED, AdventureEnums.EncounterTier.STRONG, AdventureEnums.EncounterTier.ELITE]:
			for seed in 12:
				var entry := EnemyCatalogRouter.pick_encounter(chapter, tier, seed)
				_check(Service.valid_lineup(entry, tier), "every lineup explicitly names a slot")
				var snap := Service.forecast(12, chapter, tier, entry, true)
				snap.curse_id = "blood"
				for i in entry.enemies.size():
					var enemy := EnemyCatalogRouter.create_enemy(chapter, StringName(entry.enemies[i]), 44)
					var rank: Vector2i = Service.RANK_BONUS.get(enemy.enemy_data.enemy_rank, Vector2i.ZERO)
					var base := enemy.get_max_health_with_danger(20 + rank.x)
					Service.apply_enemy(enemy, snap, i)
					Service.apply_enemy(enemy, snap, i)
					var bonus := int(Service.HEALTH[chapter]) if i == entry.empowered_slot else 0
					_check(enemy.get_max_health() == base + bonus, "flat health after percentage once")
					_check((enemy.battle_curse_id == "blood") == (bonus > 0), "one curse holder")
	for chapter in [1, 2]:
		var state := ChapterOneEnemyCatalog.create_enemy(&"bandit_blade", 12)
		state.fixed_max_health_override = 9 if chapter == 1 else 44
		var snap := {"chapter": chapter, "bonus_percent": 20, "empowered_slot": 0, "curse_id": "blood"}
		Service.apply_enemy(state, snap, 0)
		_check(state.get_max_health() == (17 if chapter == 1 else 63), "specified base health example")
		var transferred := EnemyState.new()
		Service.transfer_form(state, transferred)
		_check(transferred.curse_health_bonus == state.curse_health_bonus and transferred.battle_curse_id == "blood", "form keeps curse")
		Service.apply_enemy(state, snap, 0, true)
		_check(state.battle_curse_id == "" and state.curse_damage_bonus == 0 and state.danger_bonus_percent == 20, "reinforcement only scales")


func _rank_scaling() -> void:
	var c := EnemyReworkFixture.create([&"bandit_blade"])
	var source := c.current_unit
	for entry in [
		[1, "bandit_blade", 0, 0], [1, "fish_priest", 35, 15], [1, "fish_champion", 35, 15],
		[1, "fish_guard", 35, 15], [2, "standard_bearer", 35, 15], [2, "punishment_knight", 35, 15],
		[1, "phalanx", 50, 20], [2, "spectral_knight", 50, 20], [1, "abyss_scale", 60, 25],
		[2, "gray_bastion_paladin", 60, 25], [2, "military_god_remains", 60, 25],
	]:
		var enemy := EnemyCatalogRouter.create_enemy(entry[0], StringName(entry[1]), 7)
		var hp := enemy.get_max_health()
		var snap := {"chapter": entry[0], "bonus_percent": 10, "empowered_slot": -1}
		Service.apply_enemy(enemy, snap, 0)
		Service.apply_enemy(enemy, snap, 0)
		source.enemy_state = enemy
		_check(enemy.get_max_health() == ceili(hp * (110 + entry[2]) / 100.0), "rank health " + entry[1])
		_check(Service.scale_damage(20, source) == roundi(20 * (110 + entry[3]) / 100.0), "rank damage " + entry[1])
		_check(Service.scale_damage(20, source, DamageContext.fixed_metadata()) == 20, "fixed damage " + entry[1])
		if entry[1] == "punishment_knight":
			enemy.current_health = ceili(enemy.get_max_health() * 0.5) + 1
			_check(not PenitentRules.permits(source, &"penitent_blood"), "knight above half")
			enemy.current_health = floori(enemy.get_max_health() * 0.5)
			PenitentRules.check_health(source)
			_check(PenitentRules.permits(source, &"penitent_blood"), "knight half health scales")


func _damage() -> void:
	var c := EnemyReworkFixture.create([&"bandit_blade"])
	var u := c.current_unit
	var t := c.player_units[0]
	Service.apply_enemy(u.enemy_state, {"chapter": 2, "bonus_percent": 40, "empowered_slot": 0, "curse_id": "blood"}, 0)
	var hp := t.get_current_health()
	_check(c.apply_damage(u, t, 5) == 9, "direct damage scales then adds")
	t.set_current_health(hp)
	_check(c.apply_damage(u, t, 5, "fixed", DamageContext.fixed_metadata()) == 5, "fixed damage unchanged")
	t.set_current_health(hp)
	_check(c.apply_damage(u, t, 5, "environment", {"environmental": true}) == 5, "environmental damage unchanged")
	_check(Service.scale_damage(5, u, {"target": u}) == 5, "self damage unchanged")


func _preview() -> void:
	var run := AdventureRunLifecycle.build_run(8111, AdventureDefinition.new())
	var floor := run.floor_state
	floor.danger = 6
	floor.curse_countdowns = PackedInt32Array([1])
	for room in floor.rooms:
		if room.room_type != AdventureEnums.RoomType.NORMAL_BATTLE:
			continue
		room.content_revealed = true
		var before := run.random_streams.to_dict()
		var preview := AdventureEncounterPreviewService.describe(run, room)
		var index := int(room.runtime_data.encounter.empowered_slot)
		_check(preview.enemies[index].empowered and preview.danger_snapshot.curse_id == "", "preview shows slot without rolling curse")
		_check(before == run.random_streams.to_dict() and AdventureDangerService.due(floor), "preview is read only")
		return
	_check(false, "preview fixture")


func _check(value: bool, message: String) -> void:
	if value:
		return
	failures += 1
	printerr("HEX_BATTLE_DANGER: " + message)
