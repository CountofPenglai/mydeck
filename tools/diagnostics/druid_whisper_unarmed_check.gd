extends Node

var _exit_code := 0

func _ready() -> void:
	var damage := []
	for n in [0, 1]:
		var f := DruidExpansionFixture.make("druid_spirit_whisper", true)
		var u: BattleUnitState = f.u
		var enemy: BattleUnitState = f.enemy
		if n > 0:
			u.discard_pile.append(CardRegistry.get_card(CardIds.DRUID_VERDANT_STRIKE))
		var before := enemy.get_current_health()
		_expect(f.c.play_card(u, f.card, [enemy]), "reverse strike")
		damage.append(before - enemy.get_current_health())
		_expect(not u.has_status("druid_spirit_whisper_next_strike"), "no carry to next action")
	_expect(damage[1] - damage[0] == 4, "only current weapon strike gains four")
	print("whisper_unarmed: ", _exit_code)
	get_tree().quit(_exit_code)


func _expect(condition: bool, message: String) -> void:
	if condition: return
	_exit_code = 1
	push_error("DRUID_WHISPER_UNARMED FAILURE: %s" % message)
