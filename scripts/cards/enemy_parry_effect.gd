extends CardEffect
class_name EnemyParryEffect

## 普通防御位，不附带怪物变形／水域等专属机制。
func play(context: Dictionary = {}, _targets: Array = []) -> void:
	var user := context.get("user") as BattleUnitState
	if user != null and user.is_alive():
		user.gain_armor(5, context)
