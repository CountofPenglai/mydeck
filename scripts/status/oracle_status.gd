extends StatusEffect
class_name OracleStatus

## 神谕在触发时冻结版本、目标和警示区，下个自身回合只借用 0 AP 的施咒行动。
var miracle: StringName
var warning: EnemyIntentDeclaration
var attempted := false


func _init() -> void:
	status_id = "oracle"
	display_name = "神谕·首次破柱或半血时触发"


func reveal(c: BattleController, u: BattleUnitState, index: int, twisted: bool) -> void:
	miracle = CathedralMoves.CARDS[index + (4 if twisted else 0)]
	warning = EnemyIntentDeclaration.new()
	warning.card_id = miracle
	warning.card_label = CardRegistry.get_card(miracle).card_name
	display_name = "神谕·下回合追加" + warning.card_label
	if miracle in [CardIds.ENEMY_GOD_RAIN, CardIds.ENEMY_GOD_FALL, CardIds.ENEMY_GOD_WING]:
		CathedralMoves.warn(c, u, warning, miracle)


func on_turn_start(u: BattleUnitState, context: Dictionary = {}) -> void:
	if attempted or warning == null or not u.is_alive():
		return
	attempted = true
	for move in u.enemy_state.enemy_data.moves:
		if move.move_id == &"god_oracle":
			if EnemyAdditionalIntent.prepend(context.get("controller", u.battle_controller), u, move):
				u.enemy_state.intent_plan.declarations[0].card_label = "虔信之业·" + warning.card_label
				display_name = "神谕·" + warning.card_label
			return
