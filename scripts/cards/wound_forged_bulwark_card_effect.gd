extends CardEffect
class_name WoundForgedBulwarkCardEffect

func play(context: Dictionary = {}, _targets: Array = []) -> void:
	var u := context.user as BattleUnitState
	var lost := maxi(0, u.get_max_health() - u.get_current_health())
	if context.get("play_mode") == CardEnums.CardPlayMode.MOMENTUM:
		u.battle_armor_limit_bonus += floori(lost * 0.25)
		u.gain_armor(u.get_armor_limit(), context)
	else:
		u.gain_armor(floori(lost * 0.5), context)
