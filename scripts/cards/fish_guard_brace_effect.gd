extends CardEffect

## 额外层数只抬高本轮上限，不刷新已有记录。
func play(context: Dictionary = {}, _targets: Array = []) -> void:
	context.user.gain_armor(6, context)
	GuardStatus.temporary_layer(context.user)
