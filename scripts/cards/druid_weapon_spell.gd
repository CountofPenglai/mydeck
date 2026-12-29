extends CardEffect

## 单体攻击法术共用武器加值、武器触发与目标检查。正逆位的加值也供伤害预览读取。
func _init() -> void:
	uses_strike = true


func is_object_target_allowed(_context: Dictionary = {}, _target: BattleObjectState = null) -> bool:
	return false


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var card: CardData = context.card
	var c: BattleController = context.controller
	var t: BattleUnitState = targets[0]
	if t.faction == context.user.faction:
		return
	var name := card.inverted_name if card._is_inverted_context(context) else card.card_name
	c.perform_unit_strike_with_options_and_after_effects(context.user, t, card, weapon_bonus(context),
		1.0, name, context.get("equipment_slot", ""), {}, _after_spell.bind(context, t))


func _after_spell(_context: Dictionary, _target: BattleUnitState) -> void:
	pass
