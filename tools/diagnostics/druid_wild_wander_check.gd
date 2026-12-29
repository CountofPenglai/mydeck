extends Node

var _exit_code := 0

func _ready() -> void:
	var f := DruidExpansionFixture.make("druid_wild_wander", false)
	var c: BattleController = f.c
	var u: BattleUnitState = f.u
	var landing := _cell_at_distance(c, u.cell, 7)
	_expect(not c.play_card(u, f.card, [landing]), "needs element")
	c.surface_state.create_advanced_surface(landing, BattleSurfaceState.Element.LAVA, 1)
	var before := u.get_current_health()
	var moon := CardRegistry.get_card(CardIds.DRUID_VERDANT_STRIKE)
	u.discard_pile.append(moon)
	_expect(c.play_card(u, f.card, [landing]), "transfer")
	_expect(u.cell == landing and u.get_current_health() == before and u.has_status("surface_immunity"), "immunity before landing")
	_expect(c.resolution_runner.submit_hand_card_choice([moon]) and u.discard_pile.has(f.card) and u.is_druid_transformed(), "moon changes form and retrieves dawn")
	for wide in [false, true]:
		f = DruidExpansionFixture.make("druid_wild_wander", true)
		c = f.c
		u = f.u
		u.gain_temporary_mana(3)
		var enemy: BattleUnitState = f.enemy
		c.surface_state.create_advanced_surface(enemy.cell, BattleSurfaceState.Element.LAVA, 1)
		before = enemy.get_current_health()
		_expect(c.play_card(u, f.card, [enemy.cell], {"pay_resonance":wide}), "direction")
		_expect(before - enemy.get_current_health() >= (16 if wide else 12), "surface bonus")
		_expect(u.get_available_mana() == (0 if wide else 3) and u.current_ap == 8, "selected cost")
		_expect(not c.surface_state.get_readable_elements(enemy.cell).is_empty() and not u.is_druid_transformed(), "dawn returns to human and preserves surfaces")
	print("wild_wander: ", _exit_code)
	get_tree().quit(_exit_code)


func _expect(condition: bool, message: String) -> void:
	if condition:
		return
	_exit_code = 1
	push_error("DRUID_WILD_WANDER FAILURE: %s" % message)


func _cell_at_distance(controller: BattleController, origin: Vector2i, distance: int) -> Vector2i:
	for cell in controller.map_data.get_all_cells():
		if controller.map_data.get_distance(origin, cell) == distance:
			return cell
	return BattleHexGrid.INVALID_CELL
