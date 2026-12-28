extends Node

## 两名精英通过实际声明入口协调，其行动先后和投矛是否破甲都可改变。
var failures := 0
var behavior := TacticalEnemyBehavior.new()


func _ready() -> void:
	_cycle()
	_sprint()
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
	_check(a.enemy_state.last_move_id == &"anchor_throw" and h.enemy_state.last_move_id == &"sprint_close", "net too far, anchor still throws")
	_check(_step(c, h) and h.cell != Vector2i(0, 0) and h.enemy_state.action_uses.is_empty(), "sprint without substitution")
	_advance(c)
	_check(a.enemy_state.last_move_id == &"anchor_call" and h.enemy_state.last_move_id == &"hunter_spear" and c.rng.state == before, "both members advance after sprint")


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
