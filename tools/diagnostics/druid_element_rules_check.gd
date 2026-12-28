extends Node

var _exit_code := 0


func _ready() -> void:
	_coat()
	_awaken()
	_recheck_creation()
	_pact()
	_invocation()
	_no_attachment()
	print("DRUID_ELEMENT_RULES: ", _exit_code)
	get_tree().quit(_exit_code)


func _coat() -> void:
	var f := DruidExpansionFixture.make("druid_stone_coat", false)
	var u: BattleUnitState = f.u
	_expect(f.c.play_card(u, f.card, [u]), "coat")
	_expect(u.get_armor_stacks() == 2 and f.c.surface_state.get_element(u.cell) == BattleSurfaceState.Element.EARTH, "earth then two armor")
	var hits := []
	for earth in [false, true]:
		f = DruidExpansionFixture.make("druid_stone_coat", true)
		u = f.u
		if earth:
			f.c.surface_state.set_base_element(u.cell, BattleSurfaceState.Element.EARTH)
		var before: int = f.enemy.get_current_health()
		_expect(f.c.play_card(u, f.card, [f.enemy]), "rock claw")
		hits.append(before - f.enemy.get_current_health())
		_expect(u.get_armor_stacks() == (3 if earth else 0), "same snapshot for armor")
	_expect(hits[1] - hits[0] == 3, "same snapshot for damage")


func _awaken() -> void:
	var f := DruidExpansionFixture.make("druid_element_invocation", true)
	var u: BattleUnitState = f.u
	var c: BattleController = f.c
	var enemy: BattleUnitState = f.enemy
	var before := enemy.get_current_health()
	u.gain_temporary_mana(2)
	c.surface_state.set_base_element(u.cell, BattleSurfaceState.Element.WATER)
	c.surface_state.set_base_element(enemy.cell, BattleSurfaceState.Element.EARTH)
	var ctx := {"selected_cell":u.cell, "pay_resonance":true}
	_expect(not c.play_card(u, f.card, [u.cell], ctx) and u.get_available_mana() == 2 and u.current_ap == 10, "distinct centers required before payment")
	_expect(c.play_card(u, f.card, [enemy.cell], ctx), "awaken twice")
	_expect(before - enemy.get_current_health() >= mini(16, before), "overlap hits twice")
	_expect(u.get_available_mana() == 0 and u.current_ap == 8, "single play")
	_expect(c.surface_state.get_element(u.cell) == BattleSurfaceState.Element.WATER and c.surface_state.get_element(enemy.cell) == BattleSurfaceState.Element.EARTH, "no spreading or removal")


func _recheck_creation() -> void:
	for first in [BattleSurfaceState.Element.STEAM, BattleSurfaceState.Element.POISON_BOG]:
		var f := DruidExpansionFixture.make("druid_element_invocation", true)
		var c: BattleController = f.c
		var u: BattleUnitState = f.u
		var enemy: BattleUnitState = f.enemy
		var old := enemy.cell
		var before := enemy.get_current_health()
		u.gain_temporary_mana(2)
		c.surface_state.create_advanced_surface(old, first, 1)
		c.surface_state.create_advanced_surface(u.cell, first, 1)
		var ctx := {"selected_cell":old, "pay_resonance":true}
		_expect(c.play_card(u, f.card, [u.cell], ctx), "two centers of same element")
		if first == BattleSurfaceState.Element.STEAM:
			_expect(old == enemy.cell and before - enemy.get_current_health() >= mini(16, before), "steam leaves targets in both areas")
		else:
			_expect(enemy.has_status("poison") and enemy.get_status("poison").stacks == 2, "both bog creations share the action limit")


func _pact() -> void:
	var f := DruidExpansionFixture.make("druid_spirit_pact", false)
	var u: BattleUnitState = f.u
	u.gain_temporary_mana(2)
	u.draw_pile.append(CardData.new())
	u.draw_pile.append(CardData.new())
	var before: int = f.enemy.get_current_health()
	_expect(f.c.play_card(u, f.card, [u], {"pay_resonance":true}), "resonance without choosing options")
	_expect(u.hand.size() == 2 and u.get_armor_stacks() == 6 and f.enemy.get_current_health() < before, "all three")


func _invocation() -> void:
	var f := DruidExpansionFixture.make("druid_element_invocation", false)
	var c: BattleController = f.c
	var u: BattleUnitState = f.u
	u.gain_temporary_mana(1)
	var enemy: BattleUnitState = f.enemy
	var before := enemy.get_current_health()
	var ctx := {"pay_resonance":true, "surface_cells":[u.cell, enemy.cell], "selected_element":BattleSurfaceState.Element.WATER}
	_expect(c.play_card(u, f.card, [enemy], ctx), "land and strike")
	_expect(c.surface_state.get_element(u.cell) == 2 and c.surface_state.get_element(enemy.cell) == 2, "both cells")
	_expect(enemy.get_current_health() < before and u.get_available_mana() == 0, "independent target")


func _no_attachment() -> void:
	for element in BattleSurfaceState.BASE_ELEMENTS:
		var f := DruidExpansionFixture.make("druid_stone_coat", true)
		var c: BattleController = f.c
		var u: BattleUnitState = f.u
		var enemy: BattleUnitState = f.enemy
		var cell := enemy.cell
		c.surface_state.set_base_element(u.cell, element)
		c.perform_strike(u, enemy, null, "普通打击")
		_expect(u.get_armor_stacks() == 0 and not enemy.has_status("ranger_burn") and not enemy.has_status("ranger_move_surcharge") and enemy.cell == cell, "no elemental weapon effect")


func _expect(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_exit_code = 1
