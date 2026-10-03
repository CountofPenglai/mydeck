extends Node

var _exit_code := 0

func _ready() -> void:
	_test_back_landing_and_budget()
	_test_illegal_landing_does_not_pay()
	_test_zero_move()
	_test_range_blocker_and_death()
	_test_long_charge()
	_test_detour_counts_real_steps()
	_test_nonlethal_path_interruption()
	await _test_scene_selection()
	if _exit_code == 0:
		print("CHARGE_LANDING: PASS")
	get_tree().quit(_exit_code)

# All geometry is on an empty odd-row hex map: (2,4) -> target (4,4)
# needs three steps to reach the back-side neighbor (4,5) without crossing it.
func _fixture() -> Dictionary:
	var scenario := (load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario).duplicate(true)
	var c := BattleController.new()
	c.setup(scenario)
	c.map_data = BattleMapData.new()
	c.battle_objects.clear()
	c.surface_state = BattleSurfaceState.new()
	c.surface_state.setup(c.map_data)
	for unit in c.player_units + c.enemy_units:
		unit.is_deployed = false
	var u := c.player_units[0] as BattleUnitState
	var target := c.enemy_units[0] as BattleUnitState
	u.is_deployed = true
	target.is_deployed = true
	u.statuses.clear()
	target.statuses.clear()
	u.set_hex_cell(Vector2i(2, 4), c.map_data)
	target.set_hex_cell(Vector2i(4, 4), c.map_data)
	u.current_ap = 10
	c.current_unit = u
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	var card := (load("res://resources/cards/battle_charge.tres") as CardData).duplicate(true)
	u.hand.assign([card])
	return {"controller": c, "user": u, "target": target, "card": card, "equipment_slot": "weapon"}

func _test_back_landing_and_budget() -> void:
	var f := _fixture()
	var effect := f.card.effect as ChargeCardEffect
	_expect(f.controller.can_play_card_with_mode(f.user, f.card, CardEnums.CardPlayMode.NORMAL), "hand card is selectable before choosing landing")
	# Test radius 2 independently from the warrior's movement-stat formula.
	effect.move_ap_budget = 0
	effect.target_range_bonus = 2
	var cells := effect.get_landing_target_cells(f, [f.target])
	_expect(cells.has(Vector2i(4, 5)), "R+1 path permits landing behind the target")
	_expect(not cells.has(Vector2i(5, 4)), "R+2 detour around occupied target is excluded")
	_expect(f.user.cell == Vector2i(2, 4) and f.user.current_ap == 10, "preview does not move or pay")
	var hp: int = f.target.get_current_health()
	_expect(f.controller.play_card(f.user, f.card, [f.target], {"equipment_slot": "weapon", "landing_cell": Vector2i(4, 5)}), "back landing plays")
	_expect(f.user.cell == Vector2i(4, 5), "selected back landing is respected")
	_expect(f.user.current_ap == 8 and f.target.get_current_health() < hp, "charge costs two AP and strikes")

func _test_illegal_landing_does_not_pay() -> void:
	var f := _fixture()
	_expect(not f.controller.play_card(f.user, f.card, [f.target], {"landing_cell": Vector2i(10, 8)}), "non-adjacent landing rejected")
	_expect(f.user.current_ap == 10 and f.user.hand.has(f.card), "invalid landing spends nothing")

func _test_zero_move() -> void:
	var f := _fixture()
	f.target.set_hex_cell(Vector2i(3, 4), f.controller.map_data)
	_expect(f.card.effect.get_landing_target_cells(f, [f.target]).has(Vector2i(2, 4)), "adjacent charge may stay in place")
	_expect(f.controller.play_card(f.user, f.card, [f.target], {"landing_cell": Vector2i(2, 4)}), "zero-step charge plays")
	_expect(f.user.cell == Vector2i(2, 4) and f.user.current_ap == 8, "zero-step charge keeps position and pays card AP")

func _test_range_blocker_and_death() -> void:
	var f := _fixture()
	var effect := f.card.effect as ChargeCardEffect
	effect.move_ap_budget = 0
	effect.target_range_bonus = 2
	f.target.set_hex_cell(Vector2i(5, 4), f.controller.map_data)
	_expect(effect.get_landing_target_cells(f, [f.target]).is_empty(), "target outside R is rejected even when a landing is near")
	f.target.set_hex_cell(Vector2i(4, 4), f.controller.map_data)
	var blocker := f.controller.player_units[1] as BattleUnitState
	blocker.is_deployed = true
	blocker.set_hex_cell(Vector2i(4, 5), f.controller.map_data)
	_expect(not effect.get_landing_target_cells(f, [f.target]).has(Vector2i(4, 5)), "occupied landing is rejected")
	blocker.is_deployed = false
	var path: Array[Vector2i] = f.controller.get_movement_path(f.user, Vector2i(4, 5))
	f.controller.surface_state.create_advanced_surface(path[1], BattleSurfaceState.Element.LAVA, 1)
	f.user.clear_armor(f)
	f.user.set_current_health(1)
	var hp: int = f.target.get_current_health()
	_expect(f.controller.play_card(f.user, f.card, [f.target], {"landing_cell": Vector2i(4, 5)}), "charge into lava submits")
	_expect(not f.user.is_alive() and f.user.cell == path[1], "lethal intermediate surface stops movement")
	_expect(f.target.get_current_health() == hp, "dead charger does not strike")

func _test_long_charge() -> void:
	var f := _fixture()
	f.target.set_hex_cell(Vector2i(8, 4), f.controller.map_data)
	f.card.effect.move_ap_budget = 0
	f.card.effect.target_range_bonus = 9
	var profile: StrikeProfile = f.user.build_strike_profile_object("weapon")
	var base := profile.primary_base_damage + profile.primary_damage_bonus
	var hp: int = f.target.get_current_health()
	_expect(f.controller.play_card(f.user, f.card, [f.target], {"equipment_slot": "weapon", "landing_cell": Vector2i(9, 4)}), "long charge plays")
	_expect(hp - f.target.get_current_health() == base + 3, "actual long path grants exactly +3")

func _test_detour_counts_real_steps() -> void:
	var f := _fixture()
	f.target.set_hex_cell(Vector2i(5, 4), f.controller.map_data)
	f.card.effect.move_ap_budget = 0
	f.card.effect.target_range_bonus = 9
	var wall := [Vector2i(3, 3), Vector2i(3, 4), Vector2i(3, 5)]
	var next := 0
	for unit in f.controller.units:
		if unit == f.user or unit == f.target or next >= wall.size():
			continue
		unit.is_deployed = true
		unit.set_hex_cell(wall[next], f.controller.map_data)
		next += 1
	var landing := Vector2i(6, 4)
	var path: Array[Vector2i] = f.controller.get_movement_path(f.user, landing, true)
	_expect(next == 3 and path.size() - 1 > 5, "wall fixture requires more than five actual steps")
	_expect(f.controller.map_data.get_distance(f.user.cell, landing) == 4, "detour endpoints are only four hexes apart")
	var profile: StrikeProfile = f.user.build_strike_profile_object("weapon")
	var expected := profile.primary_base_damage + profile.primary_damage_bonus + 3
	var hp: int = f.target.get_current_health()
	_expect(f.controller.play_card(f.user, f.card, [f.target], {"equipment_slot": "weapon", "landing_cell": landing}), "detour charge plays")
	_expect(f.user.cell == landing and hp - f.target.get_current_health() == expected, "actual path, not endpoint distance, grants long-charge +3")

func _test_nonlethal_path_interruption() -> void:
	var f := _fixture()
	f.target.set_hex_cell(Vector2i(8, 4), f.controller.map_data)
	var path: Array[Vector2i] = [Vector2i(2, 4), Vector2i(3, 4), Vector2i(4, 4), Vector2i(5, 4)]
	# Simulate a stopping surface introduced after path selection.
	f.controller.surface_state.create_advanced_surface(path[1], BattleSurfaceState.Element.ICE, 1)
	var result := BattleCardPathMovement.execute(f.controller, f.user, path, "中断诊断")
	_expect(f.user.is_alive() and f.user.cell == Vector2i(3, 4), "ice interrupts movement without killing")
	_expect(result.steps == 1 and not result.reached, "interrupted path reports one actual step rather than planned three")
	_expect(not ChargeMovementRules.can_strike_from(f, f.target, f.user.cell), "interruption does not authorize out-of-range strike")

func _test_scene_selection() -> void:
	var scene := (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate() as BattleScene
	add_child(scene)
	await get_tree().process_frame
	var c := scene.controller
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	var u := c.player_units[0] as BattleUnitState
	var target := c.enemy_units[0] as BattleUnitState
	u.is_deployed = true
	target.is_deployed = true
	u.set_hex_cell(Vector2i(2, 4), c.map_data)
	target.set_hex_cell(Vector2i(4, 4), c.map_data)
	u.current_ap = 10
	c.current_unit = u
	var card := (load("res://resources/cards/battle_charge.tres") as CardData).duplicate(true)
	u.hand.append(card)
	scene.pending_card = card
	scene.pending_equipment_slot = "weapon"
	scene.input_mode = BattleScene.InputMode.CARD_TARGET
	scene._handle_card_target(target.cell, target)
	_expect(scene.input_mode == BattleScene.InputMode.CARD_LANDING and scene.pending_unit_target == target, "real scene enters landing state")
	_expect(u.current_ap == 10 and u.cell == Vector2i(2, 4), "first click does not pay or move")
	if OS.get_cmdline_user_args().has("--capture-card-ui") and DisplayServer.get_name() != "headless":
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var directory := ProjectSettings.globalize_path("res://temp/screenshots/charge_landing")
		DirAccess.make_dir_recursive_absolute(directory)
		get_viewport().get_texture().get_image().save_png(directory.path_join("charge-landing.png"))
	scene._clear_input()
	_expect(u.current_ap == 10 and u.hand.has(card) and scene.pending_unit_target == null, "cancel clears target without cost")
	scene.queue_free()
	await get_tree().process_frame

func _expect(condition: bool, message: String) -> void:
	if not condition:
		_exit_code = 1
		push_error("CHARGE_LANDING: FAIL " + message)
