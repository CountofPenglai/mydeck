extends RefCounted
class_name EquipmentTideBuff

## 归属于受益装备实例，切出立即失效；只在所有者自己的回合末减少期限。
var receiver: EquipmentData
var amount := 0
var remaining_turns := 0

func apply(new_receiver: EquipmentData, stacks: int) -> void:
	receiver = new_receiver
	amount = maxi(0, stacks)
	remaining_turns = amount

func on_owner_turn_end() -> void:
	remaining_turns = maxi(0, remaining_turns - 1)
	if remaining_turns == 0:
		amount = 0

func on_receiver_switched_out() -> void:
	amount = 0
	remaining_turns = 0
