extends EnemyBasicStrikeEffect
class_name EnemyPursuingSlashEffect

## 打击前读取同一目标血量，两档互斥；不按命中后的血量追补加值。
func play(context: Dictionary = {}, targets: Array = []) -> void:
	if targets.size() != 1 or not (targets[0] is BattleUnitState or targets[0] is BattleObjectState):
		return
	var target: Variant = targets[0]
	var ratio: float = float(target.get_current_health()) / maxi(1, target.get_max_health()) if target is BattleUnitState else target.get_health_ratio()
	strike_target(context, target, 4 if ratio <= 0.25 else (2 if ratio <= 0.5 else 0))
