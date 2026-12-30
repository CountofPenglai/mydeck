extends Node

## 直接校验按地图叠加、固定槽位和二阶段数值，进战重试及存档回滚由精英入场诊断覆盖。
var failures := 0
const Service = preload("res://scripts/adventure/adventure_battle_danger_service.gd")


func _ready() -> void:
	_thresholds()
	_elites()
	_assignments()
	_rank_scaling()
	_damage()
	_passives()
	_first_strike()
	_shared_block()
	_crossing()
	_preview()
	print("HEX_BATTLE_DANGER: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(0 if failures == 0 else 1)


func _thresholds() -> void:
	var floor := AdventureFloorState.new()
	var streams := RunRandomStreams.create(112)
	var rng := streams.get_stream(&"enemies")
	var twin := RunRandomStreams.create(112).get_stream(&"enemies")
	var before := streams.to_dict()
	AdventureDangerService.advance(floor, rng, 3)
	_check(streams.to_dict() == before, "before threshold no roll")
	AdventureDangerService.advance(floor, rng, 13)
	var expected := PackedStringArray()
	for i in 4:
		expected.append(AdventureCursePool.draw(1, twin, false, expected))
	_check(floor.danger_curses == expected and rng.state == twin.state, "cross four thresholds")
	for id in expected:
		_check(expected.count(id) == 1 and AdventureCursePool.is_ordinary(1, id), "unique and chapter legal")
	floor = AdventureFloorState.from_dict(JSON.parse_string(JSON.stringify(floor.to_dict())))
	var first := Service.lock_entry(floor, 1, AdventureEnums.EncounterTier.WEAK, ChapterOneEnemyCatalog.WEAK_ENCOUNTERS[1], rng)
	_check(first.danger_curses == Array(expected) and first.empowered_slot == 1 and Service.drops(first, floor) == Array(expected), "all active on first fight")
	floor.offered_curse_count = 4
	var second := Service.lock_entry(floor, 1, AdventureEnums.EncounterTier.WEAK, ChapterOneEnemyCatalog.WEAK_ENCOUNTERS[1], rng)
	_check(first == second and Service.drops(second, floor).is_empty(), "effects without repeated drops")
	var boss := Service.lock_entry(floor, 1, AdventureEnums.EncounterTier.BOSS, {"enemies": ["abyss_scale"]}, rng)
	_check(boss.empowered_slot == 0 and boss.danger_curses == Array(expected) and Service.drops(boss, floor) == ["gluttony"], "boss gets effects and unique drop")
	_check(rng.state == twin.state, "no draw when entering ordinary or boss fight")


func _elites() -> void:
	var floor := AdventureFloorState.new()
	var rng := RunRandomStreams.create(451).get_stream(&"enemies")
	var twin := RunRandomStreams.create(451).get_stream(&"enemies")
	var entry: Dictionary = ChapterOneEliteSelection.POOL[1]
	for danger in [0, 16]:
		AdventureDangerService.advance(floor, rng, danger)
		twin.state = rng.state
		for i in 3:
			var expected := AdventureCursePool.draw(1, twin, true, floor.danger_curses) if twin.randi_range(0, 1) == 1 else ""
			var actual := Service.lock_entry(floor, 1, AdventureEnums.EncounterTier.ELITE, entry, rng)
			_check(actual.curse_id == expected and rng.state == twin.state and expected != "unrest", "independent elite roll")
			_check(actual.danger_curses == Array(floor.danger_curses) and not floor.danger_curses.has(expected), "elite distinct from floor curses")


func _assignments() -> void:
	for chapter in [1, 2]:
		var floor := AdventureFloorState.new()
		floor.floor_index = chapter - 1
		AdventureDangerService.advance(floor, RunRandomStreams.create(7).get_stream(&"enemies"), 8)
		for tier in [AdventureEnums.EncounterTier.WEAK, AdventureEnums.EncounterTier.MIXED, AdventureEnums.EncounterTier.STRONG, AdventureEnums.EncounterTier.ELITE]:
			var entry := EnemyCatalogRouter.pick_encounter(chapter, tier, 99)
			_check(Service.valid_lineup(entry, tier), "core slot")
			var snap := Service.forecast(8, chapter, tier, entry, floor)
			for i in entry.enemies.size():
				var enemy := EnemyCatalogRouter.create_enemy(chapter, StringName(entry.enemies[i]), 44)
				var rank: Vector2i = Service.RANK_BONUS.get(enemy.enemy_data.enemy_rank, Vector2i.ZERO)
				var base := enemy.get_max_health_with_danger(20 + rank.x)
				Service.apply_enemy(enemy, snap, i)
				Service.apply_enemy(enemy, snap, i)
				_check(enemy.get_max_health() == base, "no extra fixed health")
				_check(enemy.danger_curses.size() == (2 if i == entry.empowered_slot else 0), "exactly one core")
				Service.apply_enemy(enemy, snap, -1, true)
				_check(enemy.danger_curses.is_empty() and enemy.battle_curse_id.is_empty(), "reinforcement only scales")


func _passives() -> void:
	var c := EnemyReworkFixture.create([&"bandit_blade", &"bandit_bow"])
	var u := c.current_unit
	var ally := c.enemy_units[1]
	var target := c.player_units[0]
	u.enemy_state.danger_curses = PackedStringArray(["blood", "unrest", "scale", "cripple"])
	EnemyCurseRules.show_passive(u)
	EnemyCurseRules.show_passive(u)
	_check(u.has_status("tenacity") and u.get_status("tenacity").stacks == 1, "opening tenacity once")
	c._queue_unit_status_effects("on_turn_start", u)
	c.resolution_runner.resolve_effect_queue()
	_check(u.get_armor_stacks() == 4, "scale grants armor")
	var hp := u.get_max_health()
	u.set_current_health(hp - 7)
	for i in 2:
		c.apply_damage(u, target, 4)
		c.resolution_runner.resolve_effect_queue()
	_check(u.get_current_health() == hp - 4, "blood heals once")
	u.notify_after_strike({"target": target, "controller": c})
	c.resolution_runner.resolve_effect_queue()
	_check(target.has_status("cripple"), "cripple applied")
	var speed := ally.get_move_distance(c.config)
	ally.enemy_state.danger_curses = PackedStringArray(["alms", "ascension", "judgment", "martyrdom"])
	EnemyCurseRules.show_passive(ally)
	_check(ally.has_status("block") and ally.get_move_distance(c.config) == speed + 1, "opening block and wings")
	_check(Service.scale_damage(4, ally) == 4, "judgment does not affect non-strikes")
	var healer_hp := ally.get_current_health()
	c._queue_unit_status_effects("on_turn_start", ally)
	c.resolution_runner.resolve_effect_queue()
	_check(u.get_current_health() == hp and ally.get_current_health() == healer_hp, "alms heals ally at no cost")
	var d := EnemyReworkFixture.create([&"bandit_blade", &"bandit_bow"])
	u = d.current_unit
	target = d.player_units[0]
	u.enemy_state.danger_curses = PackedStringArray(["possession", "isolation", "drowning"])
	EnemyCurseRules.show_passive(u)
	_check(Service.scale_damage(5, u, {"target": target}) == 7, "isolation only, adjacent enemy does not grant possession")
	var warning := {"owner": u, "card_id": CardIds.ENEMY_GOD_BLADES, "cells": [target.cell, Vector2i(5, 4)]}
	var isolated := BattleWarningDamage.amounts(d, warning)
	var base := isolated[Vector2i(5, 4)]
	_check(isolated[target.cell] == base + 2, "only occupied isolated cell gets isolation")
	d.player_units[1].is_deployed = true
	d.player_units[1].set_hex_cell(Vector2i(8, 4), d.map_data)
	d.enemy_units[1].set_hex_cell(Vector2i(0, 1), d.map_data)
	_check(BattleWarningDamage.amounts(d, warning)[target.cell] == base, "two tiles avoid possession and isolation")
	d.player_units[1].set_hex_cell(Vector2i(7, 4), d.map_data)
	_check(BattleWarningDamage.amounts(d, warning)[target.cell] == base + 3, "adjacent hero adds possession")
	_check(Service.scale_damage(5, u, {"target": target}) == 5, "possession never boosts ordinary non-strike damage")
	var reduction := u.get_damage_reduction()
	_check(not d.surface_state.is_water(u.cell), "drowning waits for battle start")
	EnemyRuleDispatcher.on_battle_started(d)
	d.resolution_runner.resolve_effect_queue()
	_check(d.surface_state.is_water(u.cell) and u.get_damage_reduction() == reduction + 2, "drowning floods spawn")
	d.surface_state.clear_elements(u.cell)
	d._queue_unit_status_effects("on_turn_start", u)
	d.resolution_runner.resolve_effect_queue()
	_check(not d.surface_state.is_water(u.cell) and u.get_damage_reduction() == reduction, "drowning water does not return")


func _first_strike() -> void:
	var c := EnemyReworkFixture.create([&"bandit_blade"])
	var u := c.current_unit
	var target := c.player_units[0]
	var partner := c.player_units[1]
	var alone := c.player_units[2]
	partner.is_deployed = true
	partner.set_hex_cell(Vector2i(7, 4), c.map_data)
	alone.is_deployed = true
	alone.set_hex_cell(Vector2i(10, 4), c.map_data)
	var context := {"controller": c, "user": u, "card": null}
	var normal := BattleDamagePreview.weapon(context, target).hits[0]
	u.enemy_state.danger_curses = PackedStringArray(["possession", "judgment"])
	EnemyCurseRules.show_passive(u)
	var rng_before := c.rng.state
	var preview := BattleDamagePreview.weapon(context, target)
	_check(preview.hits == [normal + 6] and BattleWarningDamage.intent(c, u, null, target).x == normal + 6, "first hit includes both curses in preview and warning")
	_check(c.rng.state == rng_before and EnemyCurseRules.ready(u, "judgment"), "preview cannot spend first strike or RNG")
	var events: Array[BattleEffectEvent] = []
	c.effect_presented.connect(func(e: BattleEffectEvent):
		if e.kind == BattleEffectEvent.Kind.STRIKE:
			events.append(e))
	var hp := target.get_current_health()
	var distant_hp := alone.get_current_health()
	var distant_preview := BattleDamagePreview.weapon(context, alone)
	c.strike_resolver.perform_area_strike(context, [target, alone], 0, "首击")
	c.resolution_runner.resolve_effect_queue()
	_check(hp - target.get_current_health() == normal + 6 and alone.get_current_health() == distant_preview.health and distant_hp - distant_preview.health == normal + 3, "area shares first strike, checks each victim")
	_check(events.size() == 2 and events[0].shadow_ref != null and events[0].shadow_ref.get_ref() == partner and events[1].shadow_ref == null, "one shadow, no extra hit")
	_check(not EnemyCurseRules.ready(u, "judgment") and BattleDamagePreview.weapon(context, target).hits == [normal], "later strike normal")
	u.start_turn(c.config)
	_check(EnemyCurseRules.ready(u, "judgment"), "next turn restores sword")
	partner.set_hex_cell(Vector2i(8, 4), c.map_data)
	target.add_status(BlockStatus.new())
	_check(c.perform_strike(u, target) == 0, "blocked first hit")
	partner.set_hex_cell(Vector2i(7, 4), c.map_data)
	_check(c.perform_strike(u, target) == normal, "block and non-adjacency both spend first opportunity")


func _shared_block() -> void:
	var c := EnemyReworkFixture.create([&"bandit_blade", &"bandit_bow"])
	var owner := c.current_unit
	var ally := c.enemy_units[1]
	var attacker := c.player_units[0]
	owner.enemy_state.danger_curses = PackedStringArray(["martyrdom"])
	EnemyCurseRules.show_passive(owner)
	var shared := {}
	var a := BattleDamagePreview.Result.new(ally, shared)
	var b := BattleDamagePreview.Result.new(owner, shared)
	a.apply(DamageContext.create(c, attacker, ally, 5))
	b.apply(DamageContext.create(c, attacker, owner, 5))
	_check(a.hits == [0] and b.hits == [5] and owner.has_status("block"), "one shared shield, read-only preview")
	owner.add_status(BlockStatus.new())
	ally.add_status(BlockStatus.new())
	_check(c.apply_damage(attacker, ally, 5) == 0 and owner.get_status("block").stacks == 2, "ally uses personal shield first")
	_check(c.apply_damage(attacker, ally, 5) == 0 and owner.get_status("block").stacks == 1, "ally consumes shared shield")
	_check(c.apply_damage(attacker, ally, 5) == 5 and c.apply_damage(attacker, owner, 5) == 0, "extra shield private")
	var d := EnemyReworkFixture.create([&"bandit_blade", &"bandit_bow"])
	d.current_unit.enemy_state.danger_curses = PackedStringArray(["martyrdom"])
	EnemyCurseRules.show_passive(d.current_unit)
	d.enemy_units[1].set_hex_cell(Vector2i(1, 4), d.map_data)
	_check(d.apply_damage(d.player_units[0], d.enemy_units[1], 3) == 3, "out of shield range")
	_check(d.apply_damage(d.player_units[0], d.current_unit, 3) == 0, "owner can consume shield")


func _crossing() -> void:
	var c := EnemyReworkFixture.create([&"bandit_blade"])
	var u := c.current_unit
	c.map_data = BattleTemplateFixtures.map_from_rows(PackedStringArray([".~~.#.."]))
	c.surface_state.setup(c.map_data)
	u.set_hex_cell(Vector2i.ZERO, c.map_data)
	c.player_units[0].set_hex_cell(Vector2i(6, 0), c.map_data)
	var goal := Vector2i(3, 0)
	_check(c.get_movement_path(u, goal).is_empty(), "grounded before ascension")
	u.enemy_state.danger_curses = PackedStringArray(["ascension"])
	EnemyCurseRules.show_passive(u)
	var path := c.get_movement_path(u, goal)
	var costs := EnemyMovementCosts.new(c, u)
	_check(not u.is_flying() and path.size() == 4 and costs.get_ap_cost(goal) >= 0, "planning crosses two gaps without flight")
	_check(costs.get_ap_cost(Vector2i(1, 0)) < 0 and c.get_movement_path(u, Vector2i(5, 0)).is_empty(), "no landing on gap or wall crossing")
	var result := BattleCardPathMovement.execute(c, u, path, "升天")
	_check(result.reached and result.steps == 3 and u.cell == goal, "ascension pays for all traversed cells")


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
		_check(enemy.get_max_health() == floori(hp * (110 + entry[2]) / 100.0), "rank health " + entry[1])
		_check(Service.scale_damage(20, source) == floori(20 * (110 + entry[3]) / 100.0), "rank damage " + entry[1])
		_check(Service.scale_damage(20, source, DamageContext.fixed_metadata()) == 20, "fixed damage " + entry[1])
		if entry[1] == "punishment_knight":
			enemy.current_health = ceili(enemy.get_max_health() * 0.5) + 1
			_check(not PenitentRules.permits(source, &"penitent_blood"), "knight above half")
			enemy.current_health = floori(enemy.get_max_health() * 0.5)
			_check(not PenitentRules.permits(source, &"penitent_blood"), "half health alone never triggers frenzy")


func _damage() -> void:
	var c := EnemyReworkFixture.create([&"bandit_blade"])
	var u := c.current_unit
	var t := c.player_units[0]
	Service.apply_enemy(u.enemy_state, {"chapter": 2, "bonus_percent": 40, "empowered_slot": 0, "curse_id": "blood"}, 0)
	var hp := t.get_current_health()
	_check(c.apply_damage(u, t, 5) == 7, "no flat bonus")
	t.set_current_health(hp)
	_check(c.apply_damage(u, t, 5, "fixed", DamageContext.fixed_metadata()) == 5, "fixed damage unchanged")
	t.set_current_health(hp)
	_check(c.apply_damage(u, t, 5, "environment", {"environmental": true}) == 5, "environmental damage unchanged")
	_check(Service.scale_damage(5, u, {"target": u}) == 5, "self damage unchanged")


func _preview() -> void:
	var run := AdventureRunLifecycle.build_run(8111, AdventureDefinition.new())
	var floor := run.floor_state
	AdventureDangerService.advance(floor, run.random_streams.get_stream(&"enemies"), 7)
	for room in floor.rooms:
		if room.room_type != AdventureEnums.RoomType.NORMAL_BATTLE:
			continue
		room.content_revealed = true
		var before := run.random_streams.to_dict()
		var preview := AdventureEncounterPreviewService.describe(run, room)
		var index := int(room.runtime_data.encounter.empowered_slot)
		_check(preview.enemies[index].empowered and preview.danger_snapshot.danger_curses == Array(floor.danger_curses) and "新增" in preview.text, "preview known effects and new roll hint")
		_check(before == run.random_streams.to_dict() and floor.offered_curse_count == 0, "preview is read only")
		return
	_check(false, "preview fixture")


func _check(value: bool, message: String) -> void:
	if value:
		return
	failures += 1
	printerr("HEX_BATTLE_DANGER: " + message)
