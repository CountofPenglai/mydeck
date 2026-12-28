extends Node

# 真实卡牌、状态、场景和投影接入；--capture-battle-effects 才启用真实截图及总计 10 次性能冒烟抽样。
var failures: Array[String] = []
var checks := 0
var facts: Array[Dictionary] = []

class StrikeOrderStatus extends StatusEffect:
	var trace: Array[String] = []
	func _init() -> void:
		status_id = "vfx_strike_order"
		stacks = 1
	func on_after_strike(_unit: BattleUnitState, _context: Dictionary = {}) -> void:
		trace.append("trigger")


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		FolioMotion.effects = false
	var instant := _run_sequence(false, 1.0)
	var normal := _run_sequence(true, 1.0)
	var fast := _run_sequence(true, 4.0)
	_expect(instant == normal and normal == fast, "identical actions preserve results, event order and battle RNG at all speeds")
	_expect(_tri_phase(false) == _tri_phase(true), "paced three-strike loop preserves strike completion boundaries and results")
	var baseline := _enemy_rounds(false)
	var observed := _enemy_rounds(true)
	_expect(baseline == observed, "presentation preserves enemy paths, effect order, health, AP and random state")
	_test_removed_targets()
	await _test_scene()
	if OS.get_cmdline_user_args().has("--fullscreen-battle-effects") and DisplayServer.get_name() != "headless":
		await _test_fullscreen()
	for failure in failures:
		push_error("BATTLE_EFFECT_INTEGRATION: " + failure)
	print("BATTLE_EFFECT_INTEGRATION: %d checks, %d failures" % [checks, failures.size()])
	get_tree().quit(0 if failures.is_empty() else 1)


## 真实回合涵盖普通移动、疾跑、群体喷吐和潜伏。对照同一场景无表现时钟的逐项结果。
func _enemy_rounds(animated: bool) -> Array:
	var scenario := load("res://resources/battle/sample_battle_scenario.tres").duplicate(true) as BattleScenario
	scenario.scene_prototype = null
	scenario.generate_battlefield_features = false
	scenario.feature_chapter = 1
	scenario.enemies.clear()
	for id in [&"hungry_fish", &"fish_champion", &"harpoon_fish"]:
		scenario.enemies.append(ChapterOneEnemyCatalog.create_enemy(id, 34 + scenario.enemies.size()))
	scenario.map_data = BattleMapTemplateService.build(BattleMapTemplateService.get_template(&"reef_pass"), 34, false)
	scenario.authored_enemy_spawn_cells.assign(BattleMapTemplateService.plan_spawns(scenario.map_data, scenario.get_enemy_states(), 4).cells)
	var scene := load("res://scenes/battle_scene.tscn").instantiate() as BattleScene
	scene.scenario = scenario
	scene.animate_effects = animated
	add_child(scene)
	var c := scene.controller
	var trace := []
	var visible := {}
	for unit in c.player_units:
		for cell in c.map_data.player_deployment_cells:
			if c.deploy_player_unit_at_cell(unit, cell):
				break
	# 两个场景的引擎对象编号不同。用本场战斗的单位编号对齐攻击者与目标。
	var ids := {}
	for unit in c.units:
		ids[unit.get_instance_id()] = unit.unit_id
	c.step_presented.connect(func(u: BattleUnitState, previous: Vector2i, forced: bool):
		trace.append([u.unit_id, previous, u.cell, forced]))
	c.effect_presented.connect(func(event: BattleEffectEvent):
		trace.append([event.kind, ids.get(event.source_id), ids.get(event.target_id), event.target_position, event.amount, event.is_trigger]))
	_expect(c.start_battle(), "start enemy comparison")
	for i in 640:
		if c.resolution_runner.has_pending_hand_card_choice():
			var choice = c.resolution_runner.get_pending_hand_card_choice()
			var chosen: Array[CardData] = []
			chosen.assign(choice.get_live_cards().slice(0, choice.min_count))
			_expect(c.resolution_runner.submit_hand_card_choice(chosen), "discard to hand limit")
		elif c.is_resolving_actions():
			if not animated:
				break
			if c.current_unit != null and c.current_unit.faction == BattleUnitState.Faction.ENEMY and not visible.has(c.current_unit):
				scene._refresh()
				var hud := scene.battle_hud_root.bottom_hud as BattleBottomHud
				var panel := hud.get_node("%EnemyTurn")
				_expect(panel.visible and panel.threat.source == c.current_unit and not hud.movement_card.is_visible_in_tree(), "enemy turn has matching public intent and no player commands")
				visible[c.current_unit] = true
			scene.effect_player.advance(0.05)
		elif c.battle_round >= 3 or c.phase != BattleController.Phase.BATTLE:
			break
		else:
			c.end_current_turn()
	_expect(c.battle_round == 3 and not c.is_resolving_actions(), "enemy turns return to player")
	_expect(not animated or visible.size() == 3, "three enemy turns visible with presentation enabled")
	for unit in c.units:
		trace.append([unit.unit_id, unit.cell, unit.get_current_health(), unit.get_armor_stacks(), unit.current_ap])
	trace.append(c.rng.state)
	scene.free()
	return trace


func _scenario() -> BattleScenario:
	var scenario := (load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario).duplicate(true) as BattleScenario
	scenario.scene_prototype = null
	scenario.map_data = BattleMapTemplateService.build(BattleMapTemplateService.get_template(&"reef_pass"), 34, false)
	scenario.authored_enemy_spawn_cells.assign(BattleMapTemplateService.plan_spawns(scenario.map_data, scenario.get_enemy_states(), 4).cells)
	return scenario


func _prepare(controller: BattleController) -> void:
	for unit in controller.units:
		unit.ensure_initialized(controller.config, controller.rng)
		unit.statuses.clear()
	for unit in controller.player_units:
		for cell in controller.map_data.player_deployment_cells:
			if controller.get_unit_at_cell(cell) == null and controller.get_battle_object_at_cell(cell) == null:
				controller.deploy_player_unit_at_cell(unit, cell)
				break
	var owner := controller.player_units[0]
	var target := controller.enemy_units[0]
	var placed := false
	for cell in controller.map_data.get_all_cells():
		if controller.get_unit_at_cell(cell) != null or controller.get_battle_object_at_cell(cell) != null:
			continue
		for neighbor in BattleHexGrid.neighbors(cell):
			if controller.map_data.is_valid_cell(neighbor) and controller.get_unit_at_cell(neighbor) == null and controller.get_battle_object_at_cell(neighbor) == null:
				owner.set_hex_cell(cell, controller.map_data)
				target.set_hex_cell(neighbor, controller.map_data)
				placed = true
				break
		if placed:
			break
	_expect(placed, "fixture places actual attacker beside target")
	target.enemy_state.fixed_max_health_override = 200
	target.set_current_health(200)
	controller.phase = BattleController.Phase.BATTLE
	controller.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	controller.current_unit = owner
	owner.current_ap = 30
	owner.hand.clear()
	controller.effect_presented.connect(_on_fact)


func _on_fact(event: BattleEffectEvent) -> void:
	facts.append({"kind": event.kind, "amount": event.amount, "trigger": event.is_trigger, "position": event.target_position})


func _card(path: String, owner: BattleUnitState) -> CardData:
	var card := (load("res://resources/cards/" + path + ".tres") as CardData).duplicate(true) as CardData
	owner.hand.append(card)
	return card


func _drain(controller: BattleController) -> int:
	var waits := 0
	for attempt in 100:
		if not controller.is_resolving_actions():
			break
		controller.resolution_runner.advance_presentation(0.25 / controller.resolution_runner.timing.speed)
		waits += 1
	_expect(not controller.is_resolving_actions(), "bounded sequence drains completely")
	return waits


func _run_sequence(timed: bool, speed: float) -> Dictionary:
	var controller := BattleController.new()
	controller.setup(_scenario())
	_prepare(controller)
	facts.clear()
	var timing := controller.resolution_runner.timing
	timing.enabled = timed
	timing.speed = speed
	var owner := controller.player_units[0]
	var target := controller.enemy_units[0]
	var defense := _card("defensive_stance", owner)
	_expect(controller.play_card(owner, defense, [owner]), "real defensive card is accepted")
	_expect(facts.any(func(fact: Dictionary): return fact.kind == BattleEffectEvent.Kind.SHIELD), "real defense emits shield gain")
	if timed:
		_expect(owner.hand.has(defense) and controller.is_resolving_actions(), "card remains in flight during last result interval")
		controller.end_current_turn()
		_expect(controller.current_unit == owner and controller.turn_flow_state == BattleController.TurnFlowState.ACTIVE, "end turn cannot pass an animation wait")
	_drain(controller)
	_expect(owner.discard_pile.has(defense), "card finalizes after interval")
	var stun := StunStatus.new()
	stun.stacks = 3
	owner.add_status(stun)
	var dance := _card("attack_defense_dance", owner)
	var before := target.get_current_health()
	_expect(controller.play_card(owner, dance, [target], {"equipment_slot": "weapon"}), "real multi-step attack is accepted")
	_expect(target.get_current_health() < before, "first hit applies before first wait")
	if timed:
		_expect(stun.stacks == 3, "AP stun finalization stays behind all effects")
	var waits := _drain(controller)
	if timed:
		_expect(waits >= 2, "multi-step card presents separate intervals")
	_expect(stun.stacks == 3, "AP actions do not consume stun")
	# Defensive stance now reduces one entire attack. Block remains a separate, single-hit effect.
	owner.add_status(BlockStatus.new())
	controller.push_action_frame(BattleActionFrame.create(func():
		controller.enqueue_effect(Callable(controller, "apply_damage"), [target, owner, 4, "blocked fixture"])
	))
	_drain(controller)
	_expect(facts.any(func(fact: Dictionary): return fact.kind == BattleEffectEvent.Kind.BLOCK), "actual blocked damage emits shield impact")
	var result := {"health": target.get_current_health(), "owner_health": owner.get_current_health(), "ap": owner.current_ap,
		"armor": owner.get_armor_stacks(), "rng": controller.rng.state, "facts": facts.duplicate(true), "stun": stun.stacks}
	controller.effect_presented.disconnect(_on_fact)
	return result


func _tri_phase(timed: bool) -> Dictionary:
	var controller := BattleController.new()
	controller.setup(_scenario())
	_prepare(controller)
	var warrior := controller.player_units[0]
	var owner := controller.player_units[1]
	var target := controller.enemy_units[0]
	var cell := owner.cell
	owner.set_hex_cell(warrior.cell, controller.map_data)
	warrior.set_hex_cell(cell, controller.map_data)
	controller.current_unit = owner
	owner.current_ap = 30
	owner.hand.clear()
	var trace: Array[String] = []
	var status := StrikeOrderStatus.new()
	status.trace = trace
	owner.add_status(status)
	controller.effect_presented.connect(func(event: BattleEffectEvent):
		if event.kind == BattleEffectEvent.Kind.HIT and event.target_ref.get_ref() == target:
			trace.append("hit")
	)
	controller.resolution_runner.timing.enabled = timed
	var card := _card("ranger_tri_phase_dissection", owner)
	_expect(controller.play_card(owner, card, [target], {"equipment_slot": "weapon"}), "real three-strike card is accepted")
	if timed:
		_expect(trace == ["hit"], "first of three hits is visible alone")
		controller.resolution_runner.advance_presentation(0.25)
		_expect(trace == ["hit", "trigger", "hit"], "second hit occurs after one interval, the previous strike subtree has completed")
		controller.resolution_runner.advance_presentation(0.25)
		_expect(trace == ["hit", "trigger", "hit", "trigger", "hit"], "third hit has a separate interval")
		controller.resolution_runner.advance_presentation(0.25)
	_expect(trace == ["hit", "trigger", "hit", "trigger", "hit", "trigger"], "each strike subtree settles before the next strike")
	_expect(not controller.is_resolving_actions(), "three-strike action settles completely")
	return {"trace": trace, "health": target.get_current_health(), "rng": controller.rng.state}


func _test_scene() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1920, 1080)
	viewport.gui_embed_subwindows = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var scene := (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate() as BattleScene
	scene.scenario = _scenario()
	viewport.add_child(scene)
	var controller := scene.controller
	_prepare(controller)
	var player := scene.effect_player
	player.set_process(false)
	var owner := controller.player_units[0]
	var target := controller.enemy_units[0]
	var defense := _card("defensive_stance", owner)
	controller.play_card(owner, defense, [owner])
	scene._refresh()
	await _settle()
	await _capture(viewport, "shield-1920x1080")
	scene._set_battle_menu_visible(true)
	var remaining := controller.resolution_runner.timing.remaining
	player.advance(1.0)
	_expect(is_equal_approx(remaining, controller.resolution_runner.timing.remaining), "real menu pauses local presentation")
	scene._set_battle_menu_visible(false)
	player.advance(0.25)
	player.clear()
	var slam := _card("battle_slam", owner)
	controller.play_card(owner, slam, [target], {"equipment_slot": "weapon"})
	scene._refresh()
	player.advance(0.07)
	var revision := scene.map_view.terrain_renderer.static_revision
	await _settle()
	await _capture(viewport, "slash-hit-1920x1080")
	for extent in [Vector2i(1280, 720), Vector2i(2560, 1080)]:
		viewport.size = extent
		await _settle()
		scene.map_view._zoom_at(scene.map_view.size * 0.5, 1.2)
		scene.map_view.view_offset += Vector2(18, -12)
		scene.map_view.queue_redraw()
		await _capture(viewport, "slash-pan-zoom-%dx%d" % [extent.x, extent.y])
	_expect(scene.map_view.terrain_renderer.static_revision == revision, "animation/camera frames do not rebuild static 3D terrain")
	scene.map_view.queue_redraw()
	await _settle()
	player.advance(0.25)
	_expect(not controller.is_resolving_actions(), "procedural feedback completes without external textures")
	# Start another real result interval so teardown below still tests suspended work.
	slam = _card("battle_slam", owner)
	controller.play_card(owner, slam, [target], {"equipment_slot": "weapon"})
	var rng_state := controller.rng.state
	var burst_targets: Array[RefCounted] = []
	for index in 150:
		var event := BattleEffectEvent.new()
		event.kind = BattleEffectEvent.Kind.HIT
		var anchor := RefCounted.new()
		burst_targets.append(anchor)
		event.target_ref = weakref(anchor)
		event.target_position = owner.position + Vector2(index, 0)
		player.play(event)
	_expect(player._active.size() <= player.MAX_ACTIVE and player.peak_active <= player.MAX_ACTIVE, "visual work remains bounded under a burst")
	if OS.get_cmdline_user_args().has("--capture-battle-effects") and not OS.get_cmdline_user_args().has("--skip-performance-smoke") and DisplayServer.get_name() != "headless":
		var samples: Array[int] = []
		for sample in 10:
			var start := Time.get_ticks_usec()
			player.advance(0.005)
			await RenderingServer.frame_post_draw
			samples.append(Time.get_ticks_usec() - start)
		var report := {"samples_us": samples, "sample_count": 10, "peak_visuals": player.peak_active, "sprite_bytes": 0, "texture_rgba_bytes": 0}
		var file := FileAccess.open(DiagnosticArtifacts.path("logs/battle-vfx/performance-smoke.json"), FileAccess.WRITE)
		file.store_string(JSON.stringify(report, "\t"))
		print("BATTLE_EFFECT_PERFORMANCE: ", JSON.stringify(report))
	_expect(controller.rng.state == rng_state, "visual burst never consumes gameplay RNG")
	# Remove the scene during a real card wait: no old callback or retained visual may survive.
	var player_ref: WeakRef = weakref(player)
	viewport.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_expect(player_ref.get_ref() == null and not controller.is_resolving_actions(), "scene exit releases player and cancels old wait")
	controller.resolution_runner.advance_presentation(100.0)
	_expect(controller.resolution_runner.queue_scopes.size() == 1 and controller.resolution_runner.action_queue.is_empty(), "no stale scene continuation after exit")


func _settle() -> void:
	for frame in 5:
		await get_tree().process_frame


func _capture(viewport: Viewport, name: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture-battle-effects") or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var directory := "screenshots/battle-strike-vfx/integration/" if OS.get_cmdline_user_args().has("--strike-vfx-output") else "screenshots/battle-vfx/"
	_expect(viewport.get_texture().get_image().save_png(DiagnosticArtifacts.path(directory + name + ".png")) == OK, "save real-render capture " + name)


func _test_removed_targets() -> void:
	var controller := BattleController.new()
	controller.setup(_scenario())
	_prepare(controller)
	var events: Array[BattleEffectEvent] = []
	controller.effect_presented.connect(func(event: BattleEffectEvent): events.append(event))
	var owner := controller.player_units[0]
	var target := controller.enemy_units[0]
	var impact := target.position
	controller.apply_damage(owner, target, 999, "lethal feedback fixture")
	_expect(not target.is_alive() and not events.is_empty(), "lethal damage still publishes actual hit before removal")
	var hit: BattleEffectEvent = events[0]
	target.position += Vector2(200, 100)
	_expect(hit.live_position() == impact, "dead target feedback retains captured impact position")
	var count := events.size()
	controller.perform_strike(owner, target)
	_expect(events.size() == count, "invalid dead target does not emit a fabricated strike")
	var object := BattleObjectState.create(9100, BattleObjectDefinition.Kind.WATER_CISTERN, target.cell)
	controller.battle_objects.append(object)
	events.clear()
	controller.apply_object_damage(owner, object, 999)
	_expect(object.destroyed and not events.is_empty() and events[0].target_position == controller.map_data.cell_to_map(object.cell), "destroyed object feedback retains its map anchor")


func _test_fullscreen() -> void:
	var window := get_window()
	var old_mode := window.mode
	window.mode = Window.MODE_FULLSCREEN
	await _settle()
	var scene := (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate() as BattleScene
	scene.scenario = _scenario()
	add_child(scene)
	_prepare(scene.controller)
	scene.effect_player.set_process(false)
	var owner := scene.controller.player_units[0]
	var target := scene.controller.enemy_units[0]
	var card := _card("battle_slam", owner)
	scene.controller.play_card(owner, card, [target], {"equipment_slot": "weapon"})
	scene._refresh()
	await _settle()
	_expect(window.mode == Window.MODE_FULLSCREEN and scene.size.x > 1000, "actual fullscreen scene uses live viewport geometry")
	scene.effect_player.advance(0.07)
	await _capture(window, "slash-hit-fullscreen")
	scene.queue_free()
	await get_tree().process_frame
	window.mode = old_mode


func _expect(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures.append(label)
