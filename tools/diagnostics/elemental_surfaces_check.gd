extends Node

## 验证预览与结算的共同规则。使用单行地图使滑行方向和费用唯一。
const E := BattleSurfaceState.Element
var failures := 0


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)


func _ready() -> void:
	_water()
	_reactions()
	_chain()
	_movement()
	_turns()
	print("ELEMENTAL_SURFACES: ", failures)
	get_tree().quit(int(failures > 0))


func _battle() -> BattleController:
	var c := BattleTemplateFixtures.make_controller(PackedStringArray(["............"]), Vector2i(1, 0), [Vector2i(11, 0)])
	c.battle_objects.clear()
	c.battle_round = 1
	c.current_unit.start_turn(c.config)
	return c


func _water() -> void:
	var c := _battle()
	var u := c.current_unit
	var path: Array[Vector2i] = [u.cell, Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0)]
	for i in range(1, path.size()):
		c.apply_base_surface_element(path[i], E.WATER)
	_check(c._get_path_movement_cost(u, path) == 3, "water has no movement tax")
	for i in range(1, path.size()):
		c.surface_state.set_base_element(path[i], E.EARTH)
	_check(c._get_path_movement_cost(u, path) == 4, "one surcharge per mud entry")
	c.surface_state.clear_elements(path[2])
	_check(c._get_path_movement_cost(u, path) == 5, "reentry pays again")
	c.map_data.high_ground.append(path[1])
	_check(c._get_path_movement_cost(u, path) == 6, "uphill and mud add")
	c.enemy_units[0].enemy_state.enemy_data.aquatic = true
	_check(c._get_path_movement_cost(c.enemy_units[0], path) == 6, "aquatic units also pay for mud")
	c.apply_base_surface_element(u.cell, E.WATER)
	_check(c.surface_state.water_damage(u.cell, 9, {"damage_kind": CardEnums.DamageKind.FIRE}) == 4 and c.surface_state.water_damage(u.cell, 8, {"explosion": true}) == 8, "water halves only fire")
	u.set_current_health(5)
	c.heal_unit(u, u, 5, "water")
	_check(u.get_current_health() == 12, "water rounds bonus healing down")
	c.surface_state.set_base_element(u.cell, E.WATER)
	c.apply_base_surface_element(u.cell, E.AIR)
	_check(not c.surface_state.is_water(u.cell) and c.surface_state.get_element(u.cell) == E.ICE, "ice covers permanent water")
	c.apply_base_surface_element(u.cell, E.FIRE)
	_check(c.surface_state.is_water(u.cell), "first fire melts ice")
	c.apply_base_surface_element(u.cell, E.FIRE)
	_check(not c.surface_state.is_water(u.cell) and c.surface_state.blocks_sight(u.cell, path[3]) and not c.surface_state.blocks_sight(path[1], u.cell), "steam sight and adjacency")
	c.surface_state.advance_round(2)
	_check(not c.surface_state.is_water(u.cell), "no restoration through steam")
	c.surface_state.advance_round(3)
	_check(c.surface_state.get_air_effect(u.cell) == E.STEAM, "steam lasts a third round")
	c.surface_state.advance_round(4)
	_check(c.surface_state.get_element(u.cell) == E.NONE, "spent map water never returns")


func _reactions() -> void:
	var c := _battle()
	var u := c.current_unit
	c.apply_base_surface_elements(u.cell, [E.EARTH, E.AIR])
	_check(u.has_status("ranger_blind"), "blind on creation")
	c.apply_base_surface_element(u.cell, E.WATER)
	_check(c.surface_state.has_base(u.cell, E.EARTH) and u.has_status("ranger_blind"), "settled dust keeps blind")
	c.apply_base_surface_element(u.cell, E.WATER)
	_check(u.has_status("poison"), "bog on creation")
	c.push_action_frame(BattleActionFrame.create(func():
		c.process_surface_entry(u, u.cell)
		c.process_surface_entry(u, u.cell)))
	_check(u.get_status("poison").stacks == 4, "poison limited per action")
	var before := u.get_current_health()
	u.get_status("poison").on_turn_end(u, {"controller": c})
	_check(before - u.get_current_health() == 4 and u.get_status("poison").stacks == 3, "poison loses life then decreases")
	c.apply_base_surface_element(u.cell, E.FIRE)
	_check(c.surface_state.get_element(u.cell) == E.FIRE, "bog ignites")


func _chain() -> void:
	var fan := _battle()
	var exposed := fan.current_unit
	var base_health := exposed.get_current_health()
	fan.surface_state.set_base_element(Vector2i(2, 0), E.EARTH)
	fan.apply_base_surface_elements(Vector2i.ZERO, [E.FIRE, E.AIR], {"direction": 0})
	_check(base_health - exposed.get_current_health() == 4 - exposed.get_damage_reduction(), "blaze and secondary ignition do not stack")
	var c := _battle()
	var u := c.current_unit
	for i in [2, 3, 4, 5, 7, 8, 9]:
		c.surface_state.set_base_element(Vector2i(i, 0), E.EARTH)
	var requests: Array[Dictionary] = [{"cell": Vector2i(2, 0), "elements": [E.FIRE]}, {"cell": Vector2i(9, 0), "elements": [E.FIRE]}]
	var before := u.get_current_health()
	var batch := BattleSurfaceService.preview(c, requests)
	_check(batch.ignitions.size() == 7 and batch.ignition_damage() == 6 and c.surface_state.has_base(Vector2i(2, 0), E.EARTH), "readonly multi-bomb prediction")
	c.push_action_frame(BattleActionFrame.create(func():
		for request in requests:
			c.apply_base_surface_elements(request.cell, request.elements)))
	_check(before - u.get_current_health() == 6 - u.get_damage_reduction(), "early victim uses final chain size without fire stacking")
	_check(c.surface_state.get_ground_effect(Vector2i(2, 0)) != E.LAVA, "ignition never generates lava")
	var volley := _battle()
	var victim := volley.current_unit
	for i in range(2, 10):
		volley.surface_state.set_base_element(Vector2i(i, 0), E.EARTH)
	var start := victim.get_current_health()
	volley.push_action_frame(BattleActionFrame.create(func():
		for point in [victim.cell, Vector2i(2, 0)]:
			volley.apply_environment_damage(victim, 4, "直接伤害", {"explosion": true})
			volley.apply_base_surface_element(point, E.FIRE, {"volley": true})))
	_check(start - victim.get_current_health() == 14 - 3 * victim.get_damage_reduction(), "fire first then medium chain: 4 + 4 + 6 without early generation")


func _movement() -> void:
	var c := _battle()
	var u := c.current_unit
	var ice := Vector2i(2, 0)
	c.apply_advanced_surface(ice, E.ICE)
	c.apply_advanced_surface(Vector2i(3, 0), E.ICE)
	_check(c.get_movement_costs(u).get(Vector2i(5, 0), 99) == 2, "preview free slide then walk")
	_check(c.move_unit_to_cell(u, Vector2i(5, 0)) and u.cell == Vector2i(5, 0) and u.movement_spent == 2, "slide keeps remaining movement")
	u.set_hex_cell(Vector2i(1, 0), c.map_data)
	c.force_move_away(u, Vector2i.ZERO, 3)
	_check(u.cell == Vector2i(6, 0), "push three plus two free slide steps")
	c.surface_state.set_base_element(u.cell, E.EARTH)
	var before := u.get_current_health()
	c.force_move_away(u, Vector2i.ZERO, 1)
	_check(u.cell == Vector2i(7, 0) and u.get_current_health() == before, "earth leaves forced movement unchanged")
	c.apply_transfer_to_cell(u, ice)
	_check(u.cell == ice, "transfer ignores ice")


func _turns() -> void:
	var c := _battle()
	var u := c.current_unit
	var base := u.get_move_distance(c.config)
	c.apply_base_surface_element(u.cell, E.AIR)
	c.process_surface_entry(u, u.cell)
	u.grant_dash(c.config)
	_check(u.remaining_movement(c.config) == base + floori(base * 0.5), "entering wind midturn does not add movement")
	u.start_turn(c.config)
	c._apply_surface_turn_start(u)
	_check(u.remaining_movement(c.config) == base + 1, "wind applies at turn start")
	c.surface_state.clear()
	var before := u.get_current_health()
	c.apply_base_surface_element(u.cell, E.FIRE)
	BattleSurfaceService.end_turn(c, u)
	_check(before - u.get_current_health() == 2 * maxi(0, 2 - u.get_damage_reduction()), "generation and turn end fire")
