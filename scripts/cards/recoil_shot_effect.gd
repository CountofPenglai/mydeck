extends RangerWeaponCardEffect

class Reach extends StatusEffect:
	func _init() -> void:
		status_id = "recoil_reach"
		display_name = "惊弦"
		stacks = 3

	func on_turn_end(_unit: BattleUnitState, _context: Dictionary = {}) -> void:
		stacks = 0


func requires_weapon_choice(_context: Dictionary = {}) -> bool:
	return false


func get_fixed_equipment_slot(_context: Dictionary = {}) -> String:
	return "paired"


func uses_queued_resolution_steps(_context: Dictionary = {}, _targets: Array = []) -> bool:
	return true


func play(context: Dictionary = {}, targets: Array = []) -> void:
	_enqueue_weapon_strike(context, targets[0], "惊弦", 0, 1.0,
		{"after_strike_effect": _recoil.bind(context.controller, context.user, targets[0])}, effect_priority)


func _recoil(c: BattleController, u: BattleUnitState, t: BattleUnitState) -> void:
	# 先保存对方的位置，避免第一段位移或阵亡改变反冲方向。
	var origin := t.cell
	if t.is_alive():
		c.force_move_away(t, u.cell, 2, u)
	if u.is_alive():
		c.force_move_away(u, origin, 2, u)
		u.remove_status("recoil_reach")
		u.add_status(Reach.new())
