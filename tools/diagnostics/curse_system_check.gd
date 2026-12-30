extends Node

## 通过正式打牌、战后提交和存读验证同名业与报的独立生命周期。
var _exit_code := 0


func _ready() -> void:
	_test_resources()
	_test_persistent_lifecycle()
	_test_battle_projection()
	_test_party_corruption()
	_test_curse_ui()
	print("CURSE_SYSTEM: %d failures" % _exit_code)
	get_tree().quit(_exit_code)


func _test_resources() -> void:
	var ids := {}
	for definition in CurseCatalog.load_definitions(false):
		if ids.has(definition.curse_id) or not definition.is_valid_definition():
			_fail("duplicate or invalid definition")
		ids[definition.curse_id] = true
		if not definition.effect is OrdinaryReportEffect or not definition.industry_card.effect is OrdinaryCurseEffect:
			_fail("wrong report or industry")
		if definition.curse_id != definition.industry_card.effect.curse_id or definition.curse_id != definition.effect.curse_id:
			_fail("definition and effects out of sync")
	if ids.size() != 11:
		_fail("ordinary pool incomplete")


func _test_persistent_lifecycle() -> void:
	var run := AdventureRunLifecycle.build_run(10157, AdventureDefinition.new())
	var hero := run.party[0]
	var a := hero.acquire_curse(CurseCatalog.find("blood"))
	var b := hero.acquire_curse(CurseCatalog.find("blood"))
	var store := AdventureSaveStore.new("persistent_curse_diag")
	if a.instance_id == b.instance_id or hero.create_industry_cards().size() != 2:
		_fail("same name merged")
	var broken := store._serialize_run(run)
	broken.party[0].curses[1].id = a.instance_id
	if store._deserialize_run(broken) != null:
		_fail("duplicate ID accepted")
	broken = store._serialize_run(run)
	broken.party[0].curses[0].report_active = true
	if store._deserialize_run(broken) != null:
		_fail("industry cannot already be active")
	var remote := hero.duplicate(true) as CharacterState
	remote.curse_instances.reverse()
	remote.curse_instances[0].transform_to_report()
	if remote.commit_curse_state_to(hero) != 1 or a.report_active or not b.report_active:
		_fail("wrong instance committed")
	run.adventure_flags.interfloor_camp = true
	var session := AdventureSessionService.new()
	session.save_store = DiagnosticArtifacts.chapter_store("persistent_curse_diag")
	session.current_run = run
	if not session.enter_next_floor() or not hero.find_curse_instance(b.instance_id).report_active:
		_fail("old report lost on next floor")
	session.save_store.delete_save()
	session.free()
	if hero.curse_progress != 0 or not TalentCatalog.ready(hero, "curse") or hero.get_active_curses().size() != 1 or hero.create_industry_cards().size() != 1:
		_fail("map changed ownership or progress")
	if remote.commit_curse_state_to(hero) != 0 or not hero.find_curse_instance(b.instance_id).report_active:
		_fail("old report counted twice or cleared")


func _test_battle_projection() -> void:
	var run := AdventureRunLifecycle.build_run(336, AdventureDefinition.new())
	run.floor_state.danger = 3
	var hero := run.party[0]
	hero.acquire_curse(CurseCatalog.find("scale"))
	hero.acquire_curse(CurseCatalog.find("scale"))
	var scenario := load("res://resources/battle/sample_battle_scenario.tres").duplicate(true) as BattleScenario
	scenario.players.assign([hero])
	var c := BattleController.new()
	c.setup(scenario)
	var u := c.player_units[0]
	c.current_unit = u
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	u.is_deployed = true
	u.current_ap = 4
	u.set_hex_cell(Vector2i(2, 4), c.map_data)
	u.prepare_battle_deck(c.rng)
	var cards := u.draw_pile.filter(func(card): return card.bound_curse_instance != null)
	if cards.size() != 2:
		_fail("missing battle copies")
		return
	var selected := cards[1] as CardData
	u.draw_pile.erase(selected)
	u.hand.append(selected)
	var agi := u.get_agility()
	if not c.play_card(u, selected, []) or u.curse_zone.size() != 1 or u.discard_pile.has(selected) or u.hand.has(selected):
		_fail("curse failed to enter zone")
		return
	if u.get_agility() != agi or hero.create_industry_cards().size() != 2 or run.corruption != 5:
		_fail("premature report or permanent mutation")
	if u.character_state.pending_talent_routes != PackedStringArray(["curse"]) or not hero.pending_talent_routes.is_empty():
		_fail("first layer belongs to battle copy")
	var second := cards[0] as CardData
	u.draw_pile.erase(second)
	u.hand.append(second)
	var earned := PackedStringArray(["curse", "curse"])
	if not c.play_card(u, second, []) or u.character_state.pending_talent_routes != earned or not u.character_state.learned_talents.is_empty():
		_fail("second curse queues second unlock without learning")
	if not hero.pending_talent_routes.is_empty() or run.corruption != 5:
		_fail("battle preview changed permanent progress")
	var restart := BattleController.new()
	restart.setup(scenario)
	if not restart.player_units[0].character_state.pending_talent_routes.is_empty():
		_fail("uncommitted unlock survived restart")
	if not AdventureBattlePartyCommit.apply(run, BattleResult.from_controller(c, true)):
		_fail("commit failed")
	if hero.pending_talent_routes != earned or hero.curse_progress != 0 or hero.get_agility() != agi - 4 or run.corruption != 7:
		_fail("report missing after battle")
	if run.floor_state.danger != 3 or not run.floor_state.danger_curses.is_empty():
		_fail("played curse crossed a danger threshold")
	if not AdventureBattlePartyCommit.apply(run, BattleResult.from_controller(c, true)) or run.corruption != 7 or hero.pending_talent_routes != earned:
		_fail("same report counted twice")
	var fresh := BattleController.new()
	fresh.setup(scenario)
	fresh.player_units[0].prepare_battle_deck(fresh.rng)
	if fresh.player_units[0].curse_zone.size() != 2 or fresh.player_units[0].get_curse_damage_reduction() != 2:
		_fail("report missing next battle")


func _test_party_corruption() -> void:
	var run := AdventureRunLifecycle.build_run(382, AdventureDefinition.new())
	var result := BattleResult.new()
	result.victory = true
	run.corruption = 9
	for hero in run.party:
		var id := hero.acquire_curse(CurseCatalog.find("blood")).instance_id
		var battle_hero := hero.duplicate(true) as CharacterState
		battle_hero.find_curse_instance(id).transform_to_report()
		result.hero_states.append(battle_hero)
	if not AdventureBattlePartyCommit.apply(run, result) or run.corruption != 10 or run.floor_state.danger != 0:
		_fail("party corruption did not cap at ten")
	for hero in run.party:
		if hero.curse_progress != 0 or not TalentCatalog.ready(hero, "curse"):
			_fail("cap blocked personal progress")


func _test_curse_ui() -> void:
	var scene := load("res://scenes/battle_scene.tscn") as PackedScene
	if scene == null:
		_fail("CURSE_SYSTEM: battle scene could not instantiate")
		return
	var battle_scene := scene.instantiate() as BattleScene
	add_child(battle_scene)
	var hud_root := battle_scene.get_node_or_null("%BattleHudRoot")
	var bottom_hud := hud_root.get_node_or_null("%BattleBottomHud") if hud_root != null else null
	if bottom_hud == null or bottom_hud.get_node_or_null("%HudCurseButton") == null:
		_fail("CURSE_SYSTEM: modular curse zone UI entry missing")
	battle_scene.queue_free()


func _fail(message: String) -> void:
	push_error(message)
	_exit_code = 1
