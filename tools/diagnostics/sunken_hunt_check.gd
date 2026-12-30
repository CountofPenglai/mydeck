extends Node

## 两名精英通过实际声明入口协调，其行动先后和投矛是否破甲都可改变。
var failures := 0
var behavior := TacticalEnemyBehavior.new()


func _ready() -> void:
	_cycle()
	_tracking()
	_sprint()
	_formation()
	_clear_throw_lane()
	_throw_boundary()
	_broken()
	_solo()
	print("SUNKEN_HUNT: %d failures" % failures)
	get_tree().quit(failures)


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("SUNKEN_HUNT: FAIL " + label)


func _new() -> BattleController:
	var c := EnemyReworkFixture.create([&"drowned_hunter", &"sunken_anchor"])
	var h := c.enemy_units[0]
	var a := c.enemy_units[1]
	a.set_hex_cell(Vector2i(3, 4), c.map_data)
	h.set_hex_cell(Vector2i(6, 6), c.map_data)
	_check(SunkenHuntCoordination.declaration_order(c.enemy_units)[0] == a, "anchor declares first")
	c._lock_all_enemy_intents()
	return c


func _step(c: BattleController, u: BattleUnitState) -> bool:
	c.current_unit = u
	u.current_ap = 4
	u.enemy_state.intent_plan.opening_movement_started = true
	return behavior.choose_action({"controller": c}, u).action_started


func _advance(c: BattleController) -> void:
	for u in c.enemy_units:
		c._lock_enemy_intent(u)


func _tracking() -> void:
	var c := _new()
	var a := c.enemy_units[1]
	var t := c.player_units[0]
	var d := a.enemy_state.intent_plan.declarations[0]
	t.set_hex_cell(Vector2i(6, 2), c.map_data)
	var preview := EnemyMoveWarning.cells(c, a, d)
	_check(preview.target == t and preview.center == t.cell, "anchor directly tracks off-axis target")
	var line := SunkenHuntCoordination.trajectory(c, a, t)
	var blocker := c.player_units[1]
	blocker.is_deployed = true
	blocker.set_hex_cell(line.path.back(), c.map_data)
	preview = EnemyMoveWarning.cells(c, a, d)
	_check(preview.center == blocker.cell and preview.target == t, "intercept changes impact, not the original lock")
	var hp := t.get_current_health()
	var other := blocker.get_current_health()
	_check(_step(c, a) and other - blocker.get_current_health() == hp - t.get_current_health() + 6, "interceptor takes direct hit, named target takes splash")


func _cycle() -> void:
	var c := _new()
	var h := c.enemy_units[0]
	var a := c.enemy_units[1]
	var t := c.player_units[0]
	var hp := t.get_current_health()
	_check(a.enemy_state.last_move_id == &"anchor_throw" and h.enemy_state.last_move_id == &"hunter_net", "first pair")
	_check(h.enemy_state.intent_plan.declarations[0].target_ids.has(t.unit_id) and a.enemy_state.intent_plan.declarations[0].target_ids.has(t.unit_id), "shared lock")
	_check(_step(c, h) and t.has_status("ranger_rooted") and t.get_current_health() == hp and h.current_ap == 2, "net only roots")
	c._lock_enemy_intent(h)
	_check(h.enemy_state.intent_plan.is_finished() and h.enemy_state.last_move_id == &"hunter_net", "wait for partner")
	_check(_step(c, a) and a.current_ap == 1 and hp - t.get_current_health() == 12, "impact damage %d" % (hp - t.get_current_health()))
	var obj := SunkenHuntCoordination.anchor(c, a)
	_check(obj != null and obj.cell == Vector2i(5, 4) and obj.current_health == 12 and c.surface_state.is_water(t.cell), "anchor and water")
	c._lock_enemy_intent(a)
	_check(a.enemy_state.last_move_id == &"anchor_call" and h.enemy_state.last_move_id == &"hunter_spear", "second pair")
	_check(a.enemy_state.intent_plan.declarations[0].warning_cells.size() == 37, "radius three")
	t.set_current_health(hp)
	_check(_step(c, h) and SunkenHuntCoordination.skewered(c, h) == t, "spear hit")
	t.set_current_health(hp)
	_check(_step(c, a) and hp - t.get_current_health() == 12 and SunkenHuntCoordination.anchor(c, a) == obj, "wet call damage %d" % (hp - t.get_current_health()))
	c._lock_enemy_intent(a)
	c._lock_enemy_intent(h)
	_check(a.enemy_state.last_move_id == &"anchor_recall" and h.enemy_state.last_move_id == &"hunter_extract", "third pair")
	var d := a.enemy_state.intent_plan.declarations[0]
	var zone := SunkenHuntCoordination.sweep(c, a, d.warning_direction)
	_check(zone.outer.has(Vector2i(5, 4)) and zone.outer.size() == 5, "outer arc with boundaries")
	t.set_current_health(hp)
	t.set_hex_cell(Vector2i(6, 1), c.map_data)
	_check(_step(c, h) and SunkenHuntCoordination.skewered(c, h) == null and t.cell.y == 3, "extract without range limit")
	_check(_step(c, a) and SunkenHuntCoordination.anchor(c, a) == null and not a.enemy_state.intent_plan.anchor_sweep, "collected without switching")
	t.set_hex_cell(Vector2i(6, 4), c.map_data)
	_advance(c)
	_check(a.enemy_state.last_move_id == &"anchor_throw" and h.enemy_state.last_move_id == &"hunter_net", "loop")


func _sprint() -> void:
	var c := EnemyReworkFixture.create([&"drowned_hunter", &"sunken_anchor"])
	var h := c.enemy_units[0]
	var a := c.enemy_units[1]
	h.set_hex_cell(Vector2i(0, 0), c.map_data)
	c.player_units[0].set_hex_cell(Vector2i(11, 8), c.map_data)
	var before := c.rng.state
	c._lock_all_enemy_intents()
	_check(a.enemy_state.last_move_id == &"sprint_close" and h.enemy_state.last_move_id == &"sprint_close", "hold opening pair while out of reach")
	var start := a.cell
	_check(_step(c, h) and h.cell != Vector2i(0, 0) and h.enemy_state.action_uses.is_empty(), "hunter closes")
	_check(_step(c, a) and a.cell != start and SunkenHuntCoordination.anchor(c, a) == null, "anchor closes without throwing")
	a.set_hex_cell(Vector2i(3, 4), c.map_data)
	h.set_hex_cell(Vector2i(6, 6), c.map_data)
	c.player_units[0].set_hex_cell(Vector2i(6, 4), c.map_data)
	_advance(c)
	_check(a.enemy_state.last_move_id == &"anchor_throw" and h.enemy_state.last_move_id == &"hunter_net" and c.rng.state == before, "resume pair after approach")


## 猎手先行动，原先能用一次疾跑从 6 格外直接贴身。队友离场后不再等人。
func _formation() -> void:
	for paired in [true, false]:
		var c := EnemyReworkFixture.create([&"drowned_hunter", &"sunken_anchor"])
		var h := c.enemy_units[0]
		var a := c.enemy_units[1]
		var t := c.player_units[0]
		a.set_hex_cell(Vector2i(1, 4), c.map_data)
		t.set_hex_cell(Vector2i(9, 4), c.map_data)
		c._lock_all_enemy_intents()
		_check(h.enemy_state.last_move_id == &"sprint_close", "hunter starts out of anchor reach")
		a.is_deployed = paired
		var before := c.rng.state
		_check(behavior.choose_action({"controller": c}, h).action_started, "advance on a movement turn")
		_check(c.rng.state == before, "formation scoring consumes no random numbers")
		if not paired:
			_check(h.cell_distance_to(t) == 1 and h.current_ap == 2, "solo chase uses real dash cost")
			continue
		_check(h.cell_distance_to(a) <= 3 and h.cell_distance_to(t) >= 3 and h.current_ap == 4, "hunter advances with the anchor without wasting a dash")
		_check(_step(c, a) and a.cell_distance_to(t) < 8, "anchor still closes")
		_advance(c)
		_check(a.enemy_state.last_move_id == &"anchor_throw" and h.enemy_state.last_move_id == &"hunter_net", "formation advances into the pair")


func _clear_throw_lane() -> void:
	var c := EnemyReworkFixture.create([&"drowned_hunter", &"sunken_anchor"])
	var h := c.enemy_units[0]
	var a := c.enemy_units[1]
	var t := c.player_units[0]
	a.set_hex_cell(Vector2i(2, 4), c.map_data)
	h.set_hex_cell(Vector2i(3, 5), c.map_data)
	t.set_hex_cell(Vector2i(9, 4), c.map_data)
	c._lock_all_enemy_intents()
	_check(h.enemy_state.last_move_id == &"hunter_net", "net at the outer edge of the shockwave")
	# 7 格间距，出手时必须离开 3 格队形。投网后再按实时位置收尾。
	_check(behavior.choose_action({"controller": c}, h).action_started and h.cell_distance_to(t) <= 3, "net range before spacing")
	_check(not SunkenHuntCoordination.pending_throw_lane(c, a).has(h.cell), "opening leaves an anchor lane")
	_check(behavior.choose_action({"controller": c}, h).action_started and t.has_status("ranger_rooted"), "net reaches named target")
	behavior.choose_action({"controller": c}, h)
	_check(not SunkenHuntCoordination.pending_throw_lane(c, a).has(h.cell), "closing leaves an anchor lane")
	_check(SunkenHuntCoordination.trajectory(c, a, t).area.has(t.cell), "hunter does not block the planned hit")


func _throw_boundary() -> void:
	# 5 格投掷加 2 格震荡。用真实投掷落点判定，不能只看与目标的距离。
	for blocked in [false, true]:
		var c := EnemyReworkFixture.create([&"drowned_hunter", &"sunken_anchor"])
		var a := c.enemy_units[1]
		a.set_hex_cell(Vector2i(2, 4), c.map_data)
		c.enemy_units[0].set_hex_cell(Vector2i(5, 4) if blocked else Vector2i(6, 6), c.map_data)
		c.player_units[0].set_hex_cell(Vector2i(9, 4), c.map_data)
		c._lock_all_enemy_intents()
		var expected := &"sprint_close" if blocked else &"anchor_throw"
		_check(a.enemy_state.last_move_id == expected, "splash edge with obstruction: " + str(blocked))


func _broken() -> void:
	for mode in ["miss", "call", "sweep"]:
		var c := _new()
		var h := c.enemy_units[0]
		var a := c.enemy_units[1]
		var t := c.player_units[0]
		if mode != "miss":
			_step(c, a)
		_advance(c)
		var obj := SunkenHuntCoordination.anchor(c, a)
		if mode == "call" and obj != null:
			c.apply_object_damage(t, obj, 99, "拆锚")
			_check(c.surface_state.is_water(t.cell), "water remains")
		if mode != "sweep":
			_check(not _step(c, a) and a.current_ap == 4, "no call on lost anchor")
		t.gain_armor(30)
		_check(_step(c, h) and SunkenHuntCoordination.skewered(c, h) == null, "blocked spear")
		_advance(c)
		if mode == "sweep" and obj != null:
			_check(not a.enemy_state.intent_plan.anchor_sweep, "arc before destruction")
			c.apply_object_damage(t, obj, 99, "拆锚")
		_check(a.enemy_state.intent_plan.anchor_sweep and h.enemy_state.last_move_id == &"hunter_stab", "sweep and stab")
		t.set_hex_cell(Vector2i(4, 4), c.map_data)
		var armor := t.get_armor_stacks()
		_check(_step(c, a) and t.get_armor_stacks() < armor, "sweep hits adjacent")


func _solo() -> void:
	for dead in [0, 1]:
		var c := _new()
		var a := c.enemy_units[1]
		var u := c.enemy_units[1 - dead]
		var victim := c.enemy_units[dead]
		_step(c, a)
		c.push_action_frame(BattleActionFrame.create(func(): c.lose_life(victim, victim, 999)))
		_check(SunkenHuntCoordination.anchor(c, a) == null, "death collects anchor")
		c._lock_enemy_intent(u)
		_check(u.enemy_state.last_move_id == (&"anchor_call" if dead == 0 else &"hunter_spear"), "solo opening")
		if dead == 0:
			_check(u.enemy_state.intent_plan.declarations[0].warning_origin == u.cell and _step(c, u), "solo centered call")
		c._lock_enemy_intent(u)
		_check(u.enemy_state.last_move_id == (&"anchor_recall" if dead == 0 else &"hunter_stab"), "solo follow-up")
