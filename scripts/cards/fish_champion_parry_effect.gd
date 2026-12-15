extends CardEffect
class_name FishChampionParryEffect

## 招架的加值按下一个自身回合标记，跨轮不提前兑现。
func play(context: Dictionary = {}, _targets: Array = []) -> void:
	var u := context.user as BattleUnitState
	u.gain_armor(8, context)
	var bonus := EnemyTurnDamageBonusStatus.new()
	bonus.status_id = "champion_parry"
	bonus.display_name = "架剑招架"
	bonus.stacks = 2
	bonus.active_turn = u.turn_serial + 1
	u.add_status(bonus)
