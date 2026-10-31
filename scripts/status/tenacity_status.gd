extends StatusEffect
class_name TenacityStatus

## 被动死亡保护：仅由BattleDeathService消费，无回合衰减，战后清理。
const MAX_STACKS := 9

func _init() -> void:
	status_id = "tenacity"
	display_name = "坚韧"

func add_stacks(amount: int) -> void:
	stacks = clampi(stacks + amount, 0, MAX_STACKS)
