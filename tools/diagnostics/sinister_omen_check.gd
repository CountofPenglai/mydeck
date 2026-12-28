extends Node

class DrawObserver extends StatusEffect:
	var count := 0
	func on_card_drawn(_u: BattleUnitState, _card: CardData, _context: Dictionary = {}) -> void:
		count += 1

var failures := 0

func _ready() -> void:
	var c := EnemyReworkFixture.create([&"drowned_hunter"])
	var u := c.enemy_units[0]
	# 旧版预兆留作独立效果测试，正式猎手没有手牌或预兆权限。
	u.enemy_state.enemy_data.moves.clear()
	var target := c.player_units[0]
	var net := CardRegistry.get_card(CardIds.ENEMY_HUNTER_NET)
	var spear := CardRegistry.get_card(CardIds.ENEMY_HUNTER_SPEAR)
	var omen := CardRegistry.get_card(CardIds.ENEMY_OMEN_RANGED)
	u.hand.assign([net, omen])
	u.draw_pile.assign([CardRegistry.get_card(CardIds.ENEMY_HUNTER_NET), spear, CardRegistry.get_card(CardIds.ENEMY_HUNTER_SPEAR), CardRegistry.get_card(CardIds.ENEMY_STRIKE_RANGED)])
	var before := c.rng.state
	_check(EnemySinisterOmenEffect.candidate_ids(u) == [CardIds.ENEMY_HUNTER_SPEAR] and c.rng.state == before, "missing kinds only and read-only")
	var observer := DrawObserver.new()
	observer.status_id = "draw_observer"
	observer.stacks = 1
	u.add_status(observer)
	target.set_current_health(1)
	_check(c.play_card(u, omen, [target]), "omen plays")
	_check(u.hand.has(spear) and observer.count == 1 and not target.is_alive(), "kill still draws real entity with normal event")
	u.draw_pile.clear()
	u.discard_pile.assign([net])
	before = c.rng.state
	_check(EnemySinisterOmenEffect.candidate_ids(u).is_empty() and c.rng.state == before and u.discard_pile.size() == 1, "empty pile does not reshuffle or consume")
	u.hand.clear()
	u.draw_pile.assign([net, CardRegistry.get_card(CardIds.ENEMY_HUNTER_NET), spear])
	_check(EnemySinisterOmenEffect.candidate_ids(u).size() == 2, "copies do not increase kind weight")
	print("SINISTER_OMEN: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(failures)

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("SINISTER_OMEN: FAIL " + label)
