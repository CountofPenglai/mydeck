extends CardEffect
class_name StandardBearerEffect

## 插旗、换剑和进身分别结算。后续没有合法攻击目标不撤回已经放置的旗。
func is_object_target_allowed(_context: Dictionary = {}, _target: BattleObjectState = null) -> bool:
	return false


func are_targets_valid(context: Dictionary = {}, _targets: Array = [], _write_log: bool = true) -> bool:
	match context.card.card_id:
		CardIds.ENEMY_BANNER_PLANT:
			return BattleStandard.placement(context.controller, context.user) != BattleHexGrid.INVALID_CELL
		CardIds.ENEMY_BANNER_RETURN:
			return not BattleStandard.path_back(context.controller, context.user).is_empty()
	return true


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var card := context.card as CardData
	match card.card_id:
		CardIds.ENEMY_BANNER_ADVANCE:
			BattleCardPathMovement.execute(c, u, BattleApproachPath.approach(c, u, 2), card.card_name)
			c.enqueue_effect(func():
				if u.is_alive():
					_buff(context, u.cell, true), [], 0, "协同推进", context)
		CardIds.ENEMY_BANNER_SIGNAL:
			var t := targets[0] as BattleUnitState
			LakeWaveEffect.damage(context, [t], 1)
			t.standard_mark_turn = c.active_turn_serial
			u.enemy_state.runtime_state.marked = t.unit_id
			u.enemy_state.runtime_state.mark_turn = c.active_turn_serial
		CardIds.ENEMY_BANNER_PLANT:
			var flag := c.spawn_battle_object(BattleObjectDefinition.Kind.BATTLE_STANDARD, BattleStandard.placement(c, u))
			if flag == null:
				return
			flag.owner = u
			flag.owner_faction = u.faction
			flag.combat_tags = PackedStringArray(["enemy", "minion"])
			if u.enemy_state.switch_weapon():
				ChapterTwoEnemyCatalog.apply_art_variant(u.enemy_state, &"sword")
			u.enemy_state.runtime_state.plant_turn = u.turn_serial
			var t := BattleStandard.victim(c, u)
			if t != null:
				var path := BattleApproachPath.adjacent(c, u, u.cell, t.cell, 2)
				BattleCardPathMovement.execute(c, u, path, card.card_name)
				c.enqueue_effect(func():
					if u.is_alive() and t.is_alive() and u.cell_distance_to(t) == 1:
						c.perform_strike(u, t, card, "确立阵地"), [], 0, "拔剑打击", context)
		CardIds.ENEMY_BANNER_SURROUND:
			var bonus := 3 * BattleStandard.defenders(c, u, targets[0].cell)
			c.perform_strike_with_modifier(u, targets[0], card, bonus, card.card_name)
		CardIds.ENEMY_BANNER_RETURN:
			var flag := BattleStandard.placed(c, u)
			var motion := BattleCardPathMovement.execute(c, u, BattleStandard.path_back(c, u), card.card_name)
			c.enqueue_effect(func():
				if motion.reached and flag.is_active() and c.map_data.get_distance(u.cell, flag.cell) == 1:
					_buff(context, flag.cell, false), [], 0, "回防军旗", context)


func _buff(context: Dictionary, center: Vector2i, march: bool) -> void:
	var c := context.controller as BattleController
	for t in c.enemy_units:
		if not t.is_alive() or not t.is_deployed or c.map_data.get_distance(t.cell, center) > 3:
			continue
		t.gain_armor(3 if march else 4, context)
		if march:
			var status := t.get_status("standard_march") as StandardMarchStatus
			if status == null:
				status = StandardMarchStatus.new()
				t.add_status(status)
			status.end_turn = t.turn_serial + 1
