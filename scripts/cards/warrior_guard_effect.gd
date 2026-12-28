extends CardEffect
class_name WarriorGuardEffect

## 格挡、耸肩、当关和招架共享叠甲。终势资格由出牌事务锁定。
@export var armor := 7
@export var draw := 0
@export var hold_line := false
@export var parry := false


func has_finisher(_context: Dictionary = {}) -> bool:
	return parry


func play(context: Dictionary = {}, _targets: Array = []) -> void:
	var u := context.user as BattleUnitState
	if parry and context.get("finisher_active", false):
		u.add_status(BlockStatus.new())
		u.draw_cards(1, context.controller.rng, context)
		return
	u.gain_armor(armor, context)
	if draw > 0:
		u.draw_cards(draw, context.controller.rng, context)
	if hold_line:
		AttackDefenseStatus.grant(u, AttackDefenseStatus.COUNTER)
		OpportunityStatus.grant_until_turn(u, u)
