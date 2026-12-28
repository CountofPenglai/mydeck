extends Node

## 使用真实命令与出牌入口，在无画面、正常、倍速和减少动态下对比每步、命中、费用和随机序列。
const K := SiegeOrders.K
const H := SiegeOrders.H
const S := SiegeOrders.S
const B := SiegeOrders.B
var mode := 0
var checks := 0
var failures := 0
var fx: BattleEffectPlayer
var view: BattleMapView
var c: BattleController
var trace := []
var cuts := {}
var seen := {}
var shots := []
var motion_ids := {}


func _ready() -> void:
	var saved := FolioMotion.speed
	for key in [&"siege_execution", &"siege_breach", &"siege_earth", &"lost", &"blocked", &"siege_shoulder", &"siege_slam",
			&"siege_defense", &"siege_chase", &"healthy", &"siege_dance", &"siege_fragment", &"siege_escape",
			&"displaced_lance", &"spectral_charge", &"spectral_dance", &"spectral_rank", &"spectral_volley"]:
		var baseline := _run(key, -1)
		for speed in [0, 1, 2]:
			var outcome := _run(key, speed)
			_expect(outcome == baseline, "%s different result at %d" % [key, speed])
	for key in [CardIds.ENEMY_SIEGE_HAND, CardIds.ENEMY_SIEGE_THROAT, CardIds.ENEMY_SIEGE_LEFT, CardIds.ENEMY_SIEGE_RIGHT,
			CardIds.ENEMY_SIEGE_BREACH, CardIds.ENEMY_SIEGE_ROLL, CardIds.ENEMY_SIEGE_EARTH, CardIds.ENEMY_SIEGE_FIRE,
			CardIds.ENEMY_SIEGE_SHOULDER, CardIds.ENEMY_SIEGE_SLAM, CardIds.ENEMY_SIEGE_SHIELD, CardIds.ENEMY_SIEGE_BLADE,
			CardIds.ENEMY_SIEGE_CHASE, CardIds.ENEMY_SIEGE_DEFENSE, CardIds.ENEMY_SIEGE_FRAGMENT, CardIds.ENEMY_SIEGE_ESCAPE,
			CardIds.ENEMY_SPECTRAL_DANCE, CardIds.ENEMY_SPECTRAL_ORDER, CardIds.ENEMY_SPECTRAL_RANK, CardIds.ENEMY_SPECTRAL_VOLLEY,
			CardIds.ENEMY_SPECTRAL_CHARGE, EnemyActionCue.PLACE, CardIds.ENEMY_RELIC_LANCE, CardIds.ENEMY_RELIC_BOLT, CardIds.ENEMY_RELIC_SWORD, EnemyActionCue.WAKE, EnemyActionCue.RIPOSTE]:
		_expect(motion_ids.has(key), "no presentation " + key)
	FolioMotion.speed = 0
	_expect(_opening(false) == _opening(true), "deployed encounter preserves initiative, resources and random state")
	FolioMotion.speed = saved
	print("SIEGE_MOTION: %d checks, %d failures" % [checks, failures])
	get_tree().quit(int(failures > 0))


## 不指定任何军令，让完整的四人编队自行行动，直到第三轮交还控制权。
func _opening(animated: bool) -> Array:
	var scenario := load("res://resources/battle/sample_battle_scenario.tres").duplicate(true) as BattleScenario
	scenario.scene_prototype = null
	scenario.generate_battlefield_features = false
	scenario.feature_chapter = 2
	scenario.enemies.clear()
	for id in [K, H, S, B]:
		scenario.enemies.append(ChapterTwoEnemyCatalog.create_enemy(id, 34 + scenario.enemies.size()))
	scenario.map_data = BattleMapTemplateService.build(BattleMapTemplateService.get_template(&"bastion_gate"), 34, false)
	scenario.authored_enemy_spawn_cells.assign(BattleMapTemplateService.plan_spawns(scenario.map_data, scenario.get_enemy_states(), 4).cells)
	var scene := load("res://scenes/battle_scene.tscn").instantiate() as BattleScene
	scene.scenario = scenario
	scene.animate_effects = animated
	add_child(scene)
	var battle := scene.controller
	var result := []
	var actors := {}
	for unit in battle.player_units:
		for cell in battle.map_data.player_deployment_cells:
			if battle.deploy_player_unit_at_cell(unit, cell):
				break
	battle.enemy_action_presented.connect(func(id, unit, aim, _cells):
		result.append([id, unit.unit_id, unit.cell, aim]))
	_expect(battle.start_battle(), "squad encounter starts")
	for i in 1050:
		if battle.is_resolving_actions() and animated:
			for unit in scene.effect_player.actions:
				actors[unit.unit_id] = true
			scene.effect_player.advance(1.0 / 30.0)
		elif battle.battle_round >= 3 or battle.phase != BattleController.Phase.BATTLE or battle.is_resolving_actions():
			break
		else:
			battle.end_current_turn()
	_expect(battle.battle_round == 3 and battle.current_unit in battle.player_units and not battle.is_resolving_actions(), "returns to player")
	_expect(not animated or not actors.is_empty(), "squad performed")
	for unit in battle.units:
		result.append([unit.unit_id, unit.cell, unit.current_ap, unit.get_current_health(), unit.get_armor_stacks()])
	result.append(battle.rng.state)
	scene.free()
	return result


func _expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("SIEGE_MOTION: " + label)


func _run(key: StringName, speed: int) -> Array:
	mode = speed
	FolioMotion.speed = maxi(0, mode)
	seen.clear()
	shots.clear()
	cuts.clear()
	trace = []
	var ids: Array[StringName] = []
	match key:
		&"siege_execution": ids.assign([K, S])
		&"siege_breach", &"blocked": ids.assign([K, H])
		&"siege_earth", &"lost": ids.assign([K, B])
		&"siege_shoulder", &"siege_slam": ids.assign([H])
		&"siege_fragment", &"siege_escape": ids.assign([B])
		&"displaced_lance", &"spectral_charge", &"spectral_dance", &"spectral_rank", &"spectral_volley": ids.assign([&"spectral_knight"])
		_: ids.assign([S])
	c = EnemyReworkFixture.create(ids, 2)
	var player := c.player_units[0]
	c.player_units.assign([player])
	c.units.assign([player])
	c.units.append_array(c.enemy_units)
	c._rebuild_turn_order()
	ChapterTwoEnemyRules.on_battle_started(c)
	fx = BattleEffectPlayer.new()
	view = BattleMapView.new()
	if mode >= 0:
		add_child(view)
		add_child(fx)
		fx.bind(c, view)
		fx.set_process(false)
		c.resolution_runner.timing.speed = 2.0 if mode == 1 else 1.0
	c.step_presented.connect(func(unit, before, forced): trace.append([unit.unit_id, before, unit.cell, forced]))
	c.effect_presented.connect(func(e):
		trace.append([e.kind, e.amount, e.source_position, e.target_position])
		if mode == 0 and e.kind == BattleEffectEvent.Kind.HIT and e.attack_contact:
			var source: BattleUnitState = e.source_ref.get_ref() if e.source_ref != null else null
			if source != null and fx.actions.has(source):
				var m := fx.actions[source]
				if m.action in [CardIds.ENEMY_SIEGE_EARTH, CardIds.ENEMY_SIEGE_SLAM, CardIds.ENEMY_SIEGE_FIRE, CardIds.ENEMY_SIEGE_FRAGMENT]:
					_expect(absf(m.age - m.contact) < 0.018, "damage on visible contact " + m.action))
	c.enemy_action_presented.connect(func(id, unit, cell, cells):
		trace.append([id, unit.unit_id, cell, cells.duplicate()])
		if id == CardIds.ENEMY_SIEGE_FIRE:
			shots.append(cell))
	if ids[0] == &"spectral_knight":
		_relics(key, player)
	else:
		_siege(key, player)
	for unit in c.units:
		trace.append([unit.unit_id, unit.cell, unit.get_current_health(), unit.get_armor_stacks(), unit.current_ap])
	trace.append(c.rng.state)
	fx.clear()
	_expect(fx.actions.is_empty() and fx.figures.tracks.is_empty(), "reset " + key)
	fx.free()
	view.free()
	return trace


func _siege(key: StringName, player: BattleUnitState) -> void:
	var u := c.current_unit
	if key in [&"siege_slam", &"siege_dance", &"siege_escape"]:
		player.set_hex_cell(u.cell + Vector2i.RIGHT, c.map_data)
	if key == &"siege_chase":
		player.set_current_health(floori(player.get_max_health() * 0.45))
		player.gain_armor(20)
	if key == &"siege_execution":
		player.gain_armor(50)
	if c.enemy_units.size() == 2:
		var order_key := key
		if key == &"lost": order_key = &"siege_earth"
		if key == &"blocked": order_key = &"siege_breach"
		var order := SiegeStrategy.prepare(c, SiegeOrders.team(c), order_key)
		for unit in c.enemy_units:
			SiegeOrders.assign(c, unit, order)
		if key == &"lost":
			order.target = -1
		if key == &"blocked":
			c.enemy_units[1].set_hex_cell(Vector2i(4, 5), c.map_data)
	else:
		var order := SiegeStrategy.independent(c, u)
		order.id = &"siege_chase" if key == &"healthy" else key
		SiegeOrders.assign(c, u, order)
	c.battle_round = 1
	c._rebuild_turn_order()
	var before := trace.size()
	EnemyIntentPresentation.area_warnings(c)
	_expect(fx.actions.is_empty() and trace.size() == before, "preview is read-only")
	if key == &"siege_execution":
		c.turn_order.assign([u, c.enemy_units[1], player])
		c.current_turn_index = 0
		c.turn_flow_state = BattleController.TurnFlowState.START_PENDING
		BattleTurnPhaseService.begin_turn(c, u)
		_drain()
		_expect(c.current_unit == player and c.suspended_actor == null, "execution hands control back")
	else:
		for unit in c.enemy_units:
			if key in [&"blocked", &"lost"] and unit == u:
				continue
			_act(unit)
	if mode != 0:
		return
	match key:
		&"blocked": _expect(not seen.has(CardIds.ENEMY_SIEGE_ROLL), "displaced hammer cannot rush")
		&"lost": _expect(shots.size() == 2, "no tracking a missing target")
		&"siege_earth": _expect(shots.size() == 3, "three valid throws")
		&"siege_execution": _expect(cuts.has(SiegePose.Pose.HAUL) and cuts.has(SiegePose.Pose.BASH) and cuts.has(SiegePose.Pose.CUT) and cuts.has(SiegePose.Pose.THRUST), "execution poses")
		&"siege_chase": _expect(cuts.has(SiegePose.Pose.RAISE), "wounded foe receives a second cut")
		&"healthy": _expect(not cuts.has(SiegePose.Pose.RAISE), "healthy foe cannot trigger follow-up")


func _relics(key: StringName, player: BattleUnitState) -> void:
	var k := c.current_unit
	var data := k.enemy_state.enemy_data
	var displaced := key == &"displaced_lance"
	if displaced:
		key = &"spectral_charge"
	if key == &"spectral_charge":
		SpectralRelics.throw_lance(c, k, Vector2i(2, 1), Vector2i(3, 1))
	var weights := data.move_weights
	data.move_weights = {key: 10}
	c._lock_enemy_intent(k)
	data.move_weights = weights
	c.battle_round = 1
	c._rebuild_turn_order()
	k.turn_serial += 1
	if mode == 0 and key != &"spectral_rank":
		_expect(fx.actions.size() == k.enemy_state.intent_plan.command_units.size() and fx.actions.size() >= 2, "independent wake effects")
	_drain()
	_act(k)
	if key == &"spectral_rank":
		return
	var child := c.enemy_units[1]
	child.current_ap = 4
	if displaced:
		var cell := SpectralRelics.nearest(c, child.cell)
		child.set_hex_cell(cell, c.map_data)
		_act(child)
		_expect(child.is_alive() and child.cell == cell and not seen.has(CardIds.ENEMY_RELIC_LANCE), "displaced lance remains awake")
		return
	_act(child)
	if key == &"spectral_dance":
		_expect(child.is_alive() and child.has_status("opportunity"), "sword guards first")
		child.set_hex_cell(Vector2i(4, 4), c.map_data)
		player.set_hex_cell(Vector2i(6, 4), c.map_data)
		c.current_unit = player
		c.turn_order.assign([child, player])
		c.push_action_frame(BattleActionFrame.create(func():
			OpportunityStatus.interrupt(c, player, Vector2i(7, 4), {}, func(): pass)))
		_drain()
	_expect(not child.is_alive(), "weapon sleeps after attack " + key)


func _act(u: BattleUnitState) -> void:
	c.current_unit = u
	for i in 5:
		if not u.is_alive() or not u.enemy_state.enemy_data.behavior.choose_action({"controller": c}, u).action_started:
			return
		_drain()
	_expect(false, "action did not stop")


func _drain() -> void:
	var timing := c.resolution_runner.timing
	if mode < 0:
		_expect(not timing.is_waiting(), "instant has no delay")
		return
	for i in 420:
		for m: EnemyActionMotion in fx.actions.values():
			_expect(mode != 2, "reduced motion")
			motion_ids[m.action] = true
			if not seen.has(m.action):
				var age := m.age
				timing.paused = true
				fx.advance(0.5)
				_expect(m.age == age, "pause")
				timing.paused = false
			seen[m.action] = true
			if SiegeOrders.member(m.caster):
				var art := BattleFigureArt.for_unit(m.caster)
				var frame := SiegePose.frame(m.caster, art.style, fx.figures.tracks.get(m.caster), m)
				_expect(int(frame / 8) == SiegePose.ROW[art.style], "wrong sheet " + m.action)
				cuts[frame] = true
		if not c.is_resolving_actions() and fx.actions.is_empty() and not timing.is_waiting():
			break
		fx.advance(1.0 / 60.0)
	_expect(not c.is_resolving_actions() and not c.resolution_runner.resolution_failed and fx.actions.is_empty(), "settles")
