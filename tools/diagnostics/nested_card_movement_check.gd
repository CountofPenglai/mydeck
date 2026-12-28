extends Node

# 派生效果在攻击后改变路径条件；退射必须等后代完成再检查原定落点。
class DisplaceAfterStrike extends StatusEffect:
	var destination := Vector2i.ZERO
	var blocker: BattleUnitState
	var seen_stun := -1
	func on_after_strike(unit: BattleUnitState, context: Dictionary = {}) -> void:
		var c: BattleController = context.controller
		c.enqueue_effect(Callable(self, "_change").bind(c, unit), [], 0, "诊断：攻击后改变占格")
	func _change(c: BattleController, unit: BattleUnitState) -> void:
		var stun := unit.get_status("stun")
		seen_stun = stun.stacks if stun != null else 0
		if blocker != null:
			blocker.is_deployed = true
			blocker.set_hex_cell(destination, c.map_data)
		else:
			unit.set_hex_cell(destination, c.map_data)

var failures := 0

func _ready() -> void:
	_test_retreat(false)
	_test_retreat(true)
	_test_blocked_landing()
	_test_original_position()
	_test_shared_path()
	_test_ai_charge()
	_test_surface_children_between_steps()
	_test_migrated_followups()
	print("NESTED_CARD_MOVEMENT: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(failures)

func _fixture() -> Dictionary:
	var c := BattleController.new()
	c.setup(load("res://resources/battle/sample_battle_scenario.tres"))
	c.map_data = BattleMapData.new()
	c.battle_objects.clear()
	c.surface_state = BattleSurfaceState.new()
	c.surface_state.setup(c.map_data)
	for unit in c.units:
		unit.is_deployed = false
	var u: BattleUnitState = c.enemy_units[0]
	var target: BattleUnitState = c.player_units[0]
	u.is_deployed = true
	target.is_deployed = true
	u.statuses.clear()
	target.statuses.clear()
	u.set_hex_cell(Vector2i(4, 4), c.map_data)
	target.set_hex_cell(Vector2i(6, 4), c.map_data)
	u.enemy_state.enemy_data = u.enemy_state.enemy_data.duplicate(true)
	# 独立测试出牌后的嵌套移动。正式敌人授权和走位由 enemy_move_cycle_check 验证。
	u.enemy_state.enemy_data.moves.clear()
	var weapon := EquipmentData.new()
	weapon.range_type = EquipmentData.WeaponRangeType.RANGED
	weapon.attack_range = 4
	weapon.base_damage = 3
	u.enemy_state.enemy_data.weapon_equipment = weapon
	u.enemy_state.active_weapon_index = 0
	u.current_ap = 8
	c.current_unit = u
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	var card := CardRegistry.get_card(CardIds.ENEMY_RETREAT_SHOT)
	u.hand.assign([card])
	return {"controller": c, "user": u, "target": target, "card": card}

func _test_retreat(kill: bool) -> void:
	var f := _fixture()
	if kill:
		f.target.character_state.current_health = 1
	var stun := StunStatus.new()
	stun.stacks = 3
	f.user.add_status(stun)
	var observer := DisplaceAfterStrike.new()
	observer.status_id = "test_displace"
	observer.stacks = 1
	observer.destination = Vector2i(3, 4)
	f.user.add_status(observer)
	_check(f.controller.play_card(f.user, f.card, [f.target], {"landing_cell": Vector2i(2, 4)}), "retreat accepted")
	_check(f.user.cell == Vector2i(2, 4), "movement starts at post-attack position")
	_check(observer.seen_stun == 0 and stun.stacks == 0 and stun.skip_turn == f.user.turn_serial + 1, "threshold clears stacks and schedules the next turn without interrupting movement")
	_check(f.user.current_ap == 6, "movement has no extra AP charge")
	if kill:
		_check(not f.target.is_alive(), "target death still allows retreat")

func _test_blocked_landing() -> void:
	var f := _fixture()
	var observer := DisplaceAfterStrike.new()
	observer.status_id = "test_block"
	observer.stacks = 1
	observer.destination = Vector2i(2, 4)
	observer.blocker = f.controller.player_units[1]
	f.user.add_status(observer)
	var hp: int = f.target.get_current_health()
	_check(f.controller.play_card(f.user, f.card, [f.target], {"landing_cell": observer.destination}), "blocked only after payment")
	_check(f.user.cell == Vector2i(4, 4) and f.target.get_current_health() < hp, "blocked destination preserves completed hit")

func _test_original_position() -> void:
	var f := _fixture()
	_check(f.card.effect.get_landing_target_cells(f, [f.target]).has(f.user.cell), "retreat may stay")
	_check(f.controller.play_card(f.user, f.card, [f.target], {"landing_cell": f.user.cell}), "original position is legal")

func _test_shared_path() -> void:
	var f := _fixture()
	# Occupied direct route still has a two-edge detour; no stale path reuse.
	var blocker: BattleUnitState = f.controller.player_units[1]
	blocker.is_deployed = true
	blocker.set_hex_cell(Vector2i(3, 4), f.controller.map_data)
	var path := BattleCardPathMovement.query_path(f.controller, f.user, f.user.cell, Vector2i(3, 5), 2)
	_check(not path.is_empty(), "alternative legal path")
	var moved := BattleCardPathMovement.move_to_committed_cell(f.controller, f.user, Vector2i(3, 5), 2, "诊断")
	_check(moved.reached and moved.steps <= 2, "fixed destination respects step budget")
	_check(not BattleCardPathMovement.move_to_committed_cell(f.controller, f.user, Vector2i(0, 0), 2, "诊断").started, "too-long route rejected")
	var hide := CardRegistry.get_card(CardIds.ENEMY_STILL_WATER_HIDE)
	f.controller.apply_base_surface_element(f.user.cell, BattleSurfaceState.Element.WATER)
	_check(hide.effect.get_area_target_cells(f).has(f.user.cell), "water hide allows current cell")
	var armor: int = f.user.get_armor_stacks()
	f.controller.push_action_frame(BattleActionFrame.create(func(): hide.effect.play(f.merged({"card": hide}), [blocker.cell])))
	_check(f.user.get_armor_stacks() == armor + 3, "failed hide movement still grants defense")

func _test_ai_charge() -> void:
	var f := _fixture()
	f.user.enemy_state.enemy_data.weapon_equipment.range_type = EquipmentData.WeaponRangeType.MELEE
	f.user.enemy_state.enemy_data.weapon_equipment.attack_range = 1
	var card := CardRegistry.get_card(CardIds.ENEMY_CH1_CHARGE)
	f.user.hand.assign([card])
	var choices := EnemyIntentPlanner.get_target_configurations(f.controller, f.user, card)
	_check(not choices.is_empty(), "AI enumerates named charge target")
	if choices.is_empty():
		return
	var choice: Dictionary = choices[0]
	_check(not choice.context.has("landing_cell") and card.can_pay_play_cost(choice.context), "AI charge needs no landing choice")
	_check(f.controller.play_card(f.user, card, choice.targets, choice.context), "AI configuration executes")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("NESTED_CARD_MOVEMENT: FAIL " + label)

class SurfaceRescue extends StatusEffect:
	var rescues := 0
	var armors: Array[int] = []
	func _init() -> void:
		status_id = "surface_rescue"
	func on_after_damage_taken(unit: BattleUnitState, context: Dictionary = {}) -> void:
		armors.append(unit.get_armor_stacks())
		if unit.get_current_health() > 0: return
		rescues += 1
		var c: BattleController = context.controller
		c.push_action_frame(BattleActionFrame.create(func(): c.heal_unit(unit, unit, 3)))

func _test_surface_children_between_steps() -> void:
	var f := _fixture()
	var rescue := SurfaceRescue.new()
	f.user.add_status(rescue)
	f.user.set_current_health(2)
	var path: Array[Vector2i] = [Vector2i(4, 4), Vector2i(4, 5), Vector2i(4, 6)]
	for cell in path.slice(1):
		f.controller.surface_state.create_advanced_surface(cell, BattleSurfaceState.Element.LAVA, f.controller.battle_round)
	var result := BattleCardPathMovement.execute(f.controller, f.user, path, "逐格救回")
	_check(result.reached and result.steps == 2 and f.user.get_current_health() == 3 and rescue.rescues == 2, "each landing drains healing descendants before next step")
	_check(f.controller.death_service.pending.is_empty(), "movement descendants leave no pending deaths")

func _test_migrated_followups() -> void:
	var f := _fixture()
	f.user.enemy_state.enemy_data.weapon_equipment.attack_range = 1
	f.user.enemy_state.enemy_data.weapon_equipment.range_type = EquipmentData.WeaponRangeType.MELEE
	var formation := ChapterTwoEnemyCardEffect.new()
	formation.kind = ChapterTwoEnemyCardEffect.Kind.FORMATION_ADVANCE
	var hp: int = f.target.get_current_health()
	f.controller.push_action_frame(BattleActionFrame.create(func(): formation.play(f.merged({"card": CardRegistry.get_card(CardIds.ENEMY_STRIKE_MELEE)}, true), [f.target])))
	_check(f.user.cell_distance_to(f.target) <= 1 and f.target.get_current_health() < hp, "formation attacks from completed movement position: cell=%s hp=%d/%d range=%d" % [f.user.cell, f.target.get_current_health(), hp, f.user.get_attack_range()])
	f = _fixture()
	var origin: Vector2i = f.user.cell
	var aim: Vector2i = f.target.cell
	var wing := CardRegistry.get_card(CardIds.CURSE_INDUSTRY_ASCENSION)
	var line := BattleHexCharge.towards(f.controller, f.user, f.target, 6, origin, BattleMiracleRules._wing_options())
	hp = f.target.get_current_health()
	f.controller.push_action_frame(BattleActionFrame.create(func():
		BattleMiracleRules.cast(f.merged({"card": wing}, true), "ascension", origin, aim)))
	_check(f.user.cell == line.path.back() and f.user.cell != origin and f.target.cell == aim and hp - f.target.get_current_health() == 8, "wing resolves damage along the completed charge")
	f = _fixture()
	var observer := SurfaceRescue.new()
	f.user.add_status(observer)
	for cell in f.controller.map_data.get_all_cells():
		if cell != f.user.cell: f.controller.surface_state.create_advanced_surface(cell, BattleSurfaceState.Element.LAVA, f.controller.battle_round)
	var evasive := ChapterTwoEnemyCardEffect.new()
	evasive.kind = ChapterTwoEnemyCardEffect.Kind.EVASIVE_STEP
	f.controller.push_action_frame(BattleActionFrame.create(func(): evasive.play(f, [])))
	_check(not observer.armors.is_empty() and not observer.armors.has(2) and f.user.get_armor_stacks() == 2, "evasive defense follows movement surface effects")
