extends "res://scripts/cards/druid_weapon_spell.gd"
class_name DruidChannelingClawsCardEffect

## 两面共用一次武器攻击。吸血随伤害结算，抽牌等打击派生效果结清后再做。
const BONUS := 2


func weapon_bonus(_context: Dictionary) -> int:
	return BONUS


func play(context: Dictionary = {}, targets: Array = []) -> void:
	if context.card._is_inverted_context(context):
		context.user.active_attack_lifesteal_cards[context.card.get_instance_id()] = true
	super.play(context, targets)


func _after_spell(context: Dictionary, _target: BattleUnitState) -> void:
	var c: BattleController = context.controller
	if not context.card._is_inverted_context(context):
		context.user.draw_cards(1, c.rng, context)
	c.mark_played_card_to_mana(context)
