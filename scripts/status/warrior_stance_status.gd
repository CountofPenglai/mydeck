extends StatusEffect
class_name WarriorStanceStatus

## 架势是跨回合的二值状态，只由明确效果、终势完成或战斗清理移除。
func _init() -> void:
	status_id = "warrior_stance"
	display_name = "架势"
	stacks = 1

func add_stacks(_amount: int) -> void:
	stacks = 1
