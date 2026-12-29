extends CardEffect
class_name DruidTwilightSongEffect


func play(context: Dictionary = {}, _targets: Array = []) -> void:
	# 先附魔，本次换形也可在免费次数耗尽时付费检索。
	context.user.move_hand_card_to_enchant(context.card, context)
