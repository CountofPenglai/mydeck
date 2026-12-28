extends EnemyBasicStrikeEffect

## 远投穿透生命才扎穿，拔矛锁定该猎手自己的标记。
func is_object_target_allowed(_context: Dictionary = {}, _target: BattleObjectState = null) -> bool:
	return false


func is_unit_target_allowed(context: Dictionary = {}, target: BattleUnitState = null) -> bool:
	if not super.is_unit_target_allowed(context, target):
		return false
	return context.card.card_id != CardIds.ENEMY_HUNTER_EXTRACT or target.has_status(SunkenHuntCoordination.mark_id(context.user))


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var t := targets[0] as BattleUnitState
	match context.card.card_id:
		CardIds.ENEMY_HUNTER_NET:
			RangerRootedStatus.apply(c, t)
		CardIds.ENEMY_HUNTER_SPEAR:
			var hp := t.get_current_health()
			strike_target(context, t, 2)
			if t.is_alive() and t.get_current_health() < hp:
				var mark := StatusEffect.new()
				mark.status_id = SunkenHuntCoordination.mark_id(u)
				mark.display_name = "扎穿"
				t.add_status(mark)
		CardIds.ENEMY_HUNTER_EXTRACT:
			var bonus := u.get_damage_bonus({"controller": c, "card": context.card, "target": t, "resolved_damage_type": CardEnums.DamageType.AGILITY})
			c.apply_damage(u, t, 8 + bonus, "拔矛", {"attack": true, "source_card": context.card})
			c.enqueue_effect(c.force_move_toward, [t, u.cell, 2, u], 0, "拔矛牵引", context)
			c.enqueue_effect(t.remove_status, [SunkenHuntCoordination.mark_id(u)], 0, "拔矛完成", context)
