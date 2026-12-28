extends Node

## 同一声明分别以即时、正常、快速和减少动态执行，检查真实落点、事件与随机序列。
var checks := 0
var failures := 0
var behavior := TacticalEnemyBehavior.new()
var seen := {}
var cuts := {}
var trace := []
var mode := 0


func _ready() -> void:
	var atlas := CathedralPose.ATLAS.get_image()
	for i in 36:
		var used := atlas.get_region(Rect2i(CathedralPose.region(i))).get_used_rect()
		_expect(used.has_area() and used.position.x >= 3 and used.position.y >= 3 and used.end.x <= 333 and used.end.y <= 221, "pose %d" % i)
	var cases := [&"paladin_press", &"paladin_guard", &"paladin_verdict", &"paladin_double",
		&"blocked_double", &"blocked_wing", &"oracle", &"cut_off", &"broken"]
	cases.append_array(CathedralMoves.MIRACLES)
	var saved := FolioMotion.speed
	for id in cases:
		var baseline := _exercise(id, -1)
		for speed in [0, 1, 2]:
			var replay := _exercise(id, speed)
			_expect(baseline == replay, "%s mode %d changed outcome" % [id, speed])
	FolioMotion.speed = 0
	_expect(_opening(false) == _opening(true), "real cathedral turns and random state agree")
	FolioMotion.speed = saved
	print("CATHEDRAL_MOTION: %d checks, %d failures" % [checks, failures])
	get_tree().quit(int(failures > 0))


func _expect(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("CATHEDRAL_MOTION: " + detail)


## 真实遭遇按正常回合驱动，不指定行动。核对敌方决策、位移与交还控制权。
func _opening(animated: bool) -> Array:
	var run := AdventureRunLifecycle.build_run(1196, AdventureDefinition.new())
	var entry := EnemyReworkFixture.cathedral_entry(run)
	var scene := load("res://scenes/battle_scene.tscn").instantiate() as BattleScene
	scene.scenario = AdventureBattleScenarioBuilder.build(run, entry.payload)
	scene.animate_effects = animated
	add_child(scene)
	var c := scene.controller
	var result := []
	var presented := {}
	for unit in c.player_units:
		for cell in c.map_data.player_deployment_cells:
			if c.deploy_player_unit_at_cell(unit, cell):
				break
	c.cathedral_presented.connect(func(action, source, target, _declaration):
		result.append([action, source.cell, target.cell if target != null else BattleHexGrid.INVALID_CELL]))
	_expect(c.start_battle(), "deployed in cathedral")
	for i in 720:
		if c.turn_flow_state == BattleController.TurnFlowState.DISCARD_PENDING and c.resolution_runner.has_pending_hand_card_choice():
			# 本检查中玩家只结束回合，手牌超限时照常提交弃牌选择。
			var unit := c.current_unit
			var excess := unit.hand.size() - unit.get_hand_limit(c.config)
			_expect(c.resolution_runner.submit_hand_card_choice(unit.hand.slice(0, excess)), "discard excess hand")
		elif c.is_resolving_actions():
			if not animated:
				break
			var m := scene.effect_player.cathedral
			if m.caster != null:
				presented[m.action] = true
			scene.effect_player.advance(1.0 / 24.0)
		elif c.battle_round >= 3 or c.phase != BattleController.Phase.BATTLE:
			break
		else:
			c.end_current_turn()
	_expect(c.battle_round == 3 and not c.is_resolving_actions() and c.current_unit in c.player_units, "returns to player")
	_expect(not animated or not presented.is_empty(), "enemy motion visible during real turn")
	for unit in c.units:
		result.append([unit.unit_id, unit.cell, unit.get_current_health(), unit.current_ap, unit.get_armor_stacks()])
	result.append(c.rng.state)
	scene.free()
	return result


func _commit(c: BattleController, key: StringName) -> void:
	var u := c.current_unit
	u.current_ap = 4
	for move in u.enemy_state.enemy_data.moves:
		if move.move_id == key:
			u.enemy_state.intent_plan = EnemyMovePlanner.commit(c, u, move, 2)
			return
	_expect(false, "unknown move " + key)


func _drain(c: BattleController, fx: BattleEffectPlayer, label: String) -> void:
	var timing := c.resolution_runner.timing
	if mode < 0:
		_expect(not timing.is_waiting(), label + " instant")
		return
	var m := fx.cathedral
	for i in 241:
		if m.caster != null:
			_expect(mode != 2, label + " reduced motion")
			var god := m.caster.enemy_state.enemy_data.archetype_id == CathedralBattle.REMAINS
			var frame := CathedralPose.frame(m.caster, god, fx.figures.tracks.get(m.caster), m)
			cuts[frame] = true
			if m.action == CardIds.ENEMY_GOD_BLADES and not seen.has(m.action):
				var count := 3 if label in ["broken", "oracle"] else 4
				_expect(m.points.size() == count + 1 and not m.rays.is_empty(), "only live sword origins " + label)
				for pillar in c.cathedral.pillars:
					if not pillar.is_active():
						_expect(not m.points.has(c.map_data.cell_to_map(pillar.cell)), "broken source absent")
			seen[m.action] = true
			if m.action == CathedralBattle.AWAKENED and m.age < 0.01:
				var start := m.age
				timing.paused = true
				fx.advance(0.5)
				_expect(m.age == start, "pause holds both clocks")
				timing.paused = false
		if not c.is_resolving_actions() and m.caster == null:
			break
		fx.advance(1.0 / 60.0)
	_expect(not c.is_resolving_actions() and not c.resolution_runner.resolution_failed, label + " settles")


func _exercise(id: StringName, speed: int) -> Array:
	mode = speed
	FolioMotion.speed = maxi(0, speed)
	seen.clear()
	cuts.clear()
	trace = []
	var c := EnemyReworkFixture.create([CathedralBattle.PALADIN], 2)
	var u := c.current_unit
	var t := c.player_units[0]
	c.player_units.assign([t])
	c.units.assign([t, u])
	c._rebuild_turn_order()
	ChapterTwoEnemyRules.on_battle_started(c)
	c.battle_round = 1
	var fx := BattleEffectPlayer.new()
	var map := BattleMapView.new()
	if mode >= 0:
		add_child(map)
		add_child(fx)
		fx.bind(c, map)
		fx.set_process(false)
		c.resolution_runner.timing.speed = 2.0 if mode == 1 else 1.0
	c.step_presented.connect(func(w: BattleUnitState, before: Vector2i, forced: bool):
		trace.append([w.unit_id, before, w.cell, forced]))
	c.effect_presented.connect(func(e: BattleEffectEvent):
		if mode == 0 and id in [&"god_blades", &"broken"] and e.kind == BattleEffectEvent.Kind.STRIKE:
			var m := fx.cathedral
			_expect(m.action == CardIds.ENEMY_GOD_BLADES and absf(m.age - m.contact) < .02, "strike on blade contact")
		trace.append([e.kind, e.amount, e.source_position, e.target_position]))
	var key := id
	if id == &"blocked_double": key = &"paladin_double"
	if id == &"blocked_wing": key = &"god_wing"
	if id == &"broken": key = &"god_blades"
	if id == &"cut_off": key = &"god_fall"
	if key in CathedralMoves.MIRACLES:
		if id == &"broken":
			c.apply_object_damage(t, c.cathedral.pillars[1], 8)
		t.set_hex_cell(c.cathedral.altar.cell + Vector2i.DOWN, c.map_data)
		c.push_action_frame(BattleActionFrame.create(Callable(BattleDeathService, "request_execution"), [c, t, u]))
		if mode == 0 and id == &"broken":
			_expect(not fx.cathedral.emblems.has(1) and fx.cathedral.emblems.size() == 3, "only surviving crests")
		_drain(c, fx, "awakening " + id)
		u = c.enemy_units.back()
		c.current_unit = u
		if mode == 0:
			_expect(cuts.has(CathedralPose.Pose.ASLEEP) and cuts.has(CathedralPose.Pose.OPEN), "altar to wings " + id)
		t.set_hex_cell(u.cell + Vector2i.RIGHT, c.map_data)
		if CathedralMoves.MIRACLES.find(key) >= 4:
			c.apply_object_damage(t, c.cathedral.pillars[CathedralMoves.MIRACLES.find(key) % 4], 8)
	elif key == &"paladin_double":
		t.set_hex_cell(Vector2i(7,4), c.map_data)
	elif key == &"oracle":
		key = &"paladin_guard"
	elif key != &"paladin_press":
		t.set_hex_cell(u.cell + Vector2i.RIGHT, c.map_data)
	if id in [&"blocked_double", &"blocked_wing", &"god_strip"]:
		t.gain_armor(100)
	if id == &"cut_off":
		u.set_hex_cell(Vector2i(2,6), c.map_data)
		t.set_hex_cell(Vector2i(7,6), c.map_data)
		var trap := c.spawn_battle_object(BattleObjectDefinition.Kind.TRIPWIRE_TRAP, Vector2i(3,6))
		trap.owner = t
		trap.owner_faction = t.faction
		trap.is_trap = true
		trap.trap_endpoint = Vector2i(3,5)
	_commit(c, key)
	if id == &"cut_off":
		u.enemy_state.intent_plan.declarations[0].warning_direction = 0
	if id == &"oracle":
		c.push_action_frame(BattleActionFrame.create(func(): c.apply_object_damage(t, c.cathedral.pillars[0], 8)))
		_drain(c, fx, "reveal")
		var oracle := u.get_status("oracle") as OracleStatus
		oracle.on_turn_start(u, {"controller": c})
	for i in 4:
		var step := behavior.choose_action({"controller": c}, u)
		_drain(c, fx, id)
		if not step.action_started or not u.is_alive(): break
	if mode == 0:
		if key == &"paladin_double":
			_expect(cuts.has(CathedralPose.Pose.DASH) and cuts.has(CathedralPose.Pose.THROW) == (id == key), "throw conditional " + id)
		if key == &"god_wing":
			_expect(seen.has(CathedralBattle.WING_LANDED) and seen.has(CathedralBattle.WING_SLAM) == (id == key), "wing conditional " + id)
		if id == &"oracle":
			_expect(seen.has(CathedralBattle.ORACLE_REVEALED) and seen.has(CardIds.ENEMY_GOD_BLADES), "oracle before normal move")
		if id == &"cut_off": _expect(u.cell == Vector2i(3,6), "charge ends on real trap")
		if id == &"paladin_guard":
			_expect(CathedralPose.frame(u, false, null, fx.cathedral) == CathedralPose.Pose.BRACE, "guard persists")
		if key in CathedralMoves.MIRACLES:
			_expect(seen.has(CathedralMoves.CARDS[CathedralMoves.MIRACLES.find(key)]), "miracle " + key)
	trace.append([u.cell, t.cell, u.current_ap, u.get_current_health(), t.get_current_health(),
		u.get_armor_stacks(), t.get_armor_stacks(), c.rng.state])
	fx.free()
	map.free()
	return trace
