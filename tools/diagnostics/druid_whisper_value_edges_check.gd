extends Node

var _exit_code := 0

func _ready() -> void:
	for n in [0, 1, 2]:
		var f := DruidExpansionFixture.make("druid_spirit_whisper", true)
		var u: BattleUnitState = f.u
		u.set_current_health(5)
		var plain := CardData.new()
		u.discard_pile.append(plain)
		for i in n:
			u.discard_pile.append(CardRegistry.get_card(CardIds.DRUID_WILD_SHAPE))
		_expect(f.c.play_card(u, f.card, [u]), "self heal")
		_expect(u.get_current_health() == 9 + n * 4, "each dawn grants four")
		_expect(u.draw_pile.size() == n and u.discard_pile.has(plain), "dual cards moved once")
		_expect(not u.is_druid_transformed(), "return before search")
		if n > 0:
			var skip: Array[CardData] = []
			_expect(f.c.resolution_runner.submit_hand_card_choice(skip), "search optional")
	print("whisper_value_edges: ", _exit_code)
	get_tree().quit(_exit_code)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_exit_code = 1
		push_error("DRUID_WHISPER_VALUE_EDGES FAILURE: " + message)
