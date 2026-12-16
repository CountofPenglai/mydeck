extends CardEffect
class_name DruidSpiritReserveCardEffect

# 小规模法力区投资/回收；选择挂在当前结算栈，移动原牌而非抽牌或复制。
func play(context: Dictionary = {}, _targets: Array = []) -> void:
	var c := context.get("controller") as BattleController
	var u := context.get("user") as BattleUnitState
	var card := context.get("card") as CardData
	if c == null or u == null or card == null:
		return
	var inverse := int(context.get("druid_orientation", 0)) == CardEnums.DruidOrientation.INVERTED
	if not inverse:
		u.gain_armor(3, context)
	var zones := PackedStringArray(["mana"]) if inverse else PackedStringArray(["hand", "discard"])
	c.resolution_runner.request_zone_card_choice(u, card, zones, 0, 1,
		"唤流：选择至多1张法力区牌移回手牌" if inverse else "蓄灵：选择至多1张其他手牌或弃牌移入法力区",
		Callable(self, "_finish_choice").bind(context, inverse), Callable(), true)

func _finish_choice(selected: Array[CardData], context: Dictionary, inverse: bool) -> void:
	var u := context.get("user") as BattleUnitState
	if u == null or selected.size() != 1:
		return
	var card := selected[0]
	if inverse:
		if u.move_mana_card_to_hand(card, context):
			u.gain_temporary_mana(2, context)
	elif u.hand.has(card):
		u.move_hand_card_to_mana(card, context)
	else:
		u.move_discard_card_to_mana(card, context)


func uses_queued_resolution_steps(context: Dictionary = {}, _targets: Array = []) -> bool:
	return int(context.get("druid_orientation", 0)) == CardEnums.DruidOrientation.INVERTED
