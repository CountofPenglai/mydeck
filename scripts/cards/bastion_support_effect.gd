extends CardEffect
class_name BastionSupportEffect

## 支援招式不消耗敌人手牌。装填在正文完成时生效，狙击则在声明时消耗机会。
func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	match context.card.card_id:
		CardIds.ENEMY_WALL_WATCH:
			armor(c, u, 1, 4, context)
			u.add_status(OpportunityStatus.new())
		CardIds.ENEMY_FORTRESS_LOAD:
			u.gain_armor(3, context)
			u.enemy_state.runtime_state.erase("unloaded")
		CardIds.ENEMY_MARTIN_BANDAGE:
			var d := u.enemy_state.intent_plan.pending_declaration
			for ally in c.units:
				if d.target_ids.has(ally.unit_id) and ally.is_alive() and ally.is_deployed and ally.faction == u.faction and u.cell_distance_to(ally) <= 3:
					c.heal_unit(u, ally, 4, "分头包扎")
		CardIds.ENEMY_MARTIN_PRAY:
			LakeWaveEffect.damage(context, [targets[0]], 4)
			armor(c, u, 3, 2, context)


func is_object_target_allowed(_context: Dictionary = {}, _target: BattleObjectState = null) -> bool:
	return false


static func armor(c: BattleController, u: BattleUnitState, radius: int, amount: int, context: Dictionary) -> void:
	for ally in c.units:
		if ally.faction == u.faction and ally.is_deployed and ally.is_alive() and u.cell_distance_to(ally) <= radius:
			ally.gain_armor(amount, context)
