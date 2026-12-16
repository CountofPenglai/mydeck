extends StatusEffect
class_name LastOrderStatus

## 已挂起时再发生减员也只追加一次。窗口在下个自身回合开始时消耗。
var pending := false
var attempted := false


func _init() -> void:
	status_id = "last_order"
	display_name = "最后的军令"


func arm() -> void:
	if not attempted:
		pending = true
		display_name = "最后的军令·待发动"


func on_turn_start(u: BattleUnitState, context: Dictionary = {}) -> void:
	if not pending or attempted or not u.is_alive():
		return
	attempted = true
	pending = false
	display_name = "最后的军令·发动"
	EnemyAdditionalIntent.prepend(context.get("controller", u.battle_controller), u, u.enemy_state.curse_move)
