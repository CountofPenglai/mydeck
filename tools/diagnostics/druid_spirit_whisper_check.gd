extends Node


var _exit_code := 0


class TargetedResponseProbeEffect extends CardEffect:
	var responses := 0

	func on_zone_owner_targeted(owner: BattleUnitState, _zone_card: CardData, context: Dictionary = {}) -> void:
		responses += 1
		owner.gain_armor(5, context)


class DrawProbeStatus extends StatusEffect:
	var draws := 0

	func _init() -> void:
		status_id = "task9_draw_probe"

	func on_card_drawn(_unit: BattleUnitState, _card: CardData, _context: Dictionary = {}) -> void:
		draws += 1


func _ready() -> void:
	_test_paid_enemy_implicit_targets_notify_before_effect()
	_test_upright_reveals_without_draw_and_applies_each_classification()
	print("DRUID_SPIRIT_WHISPER: completed")
	get_tree().quit(_exit_code)


# Removing the paid target-response boundary (or declaring only UI targets)
# must fail this: EXTRA_LIMBS has no explicit target but really hits its target.
func _test_paid_enemy_implicit_targets_notify_before_effect() -> void:
	var f := DruidExpansionFixture.make("druid_wild_wander", false)
	_expect(not f.is_empty(), "fixture is available")
	if f.is_empty():
		return
	var controller := f.c as BattleController
	var target := f.u as BattleUnitState
	var enemy := f.enemy as BattleUnitState
	var enemy_card := (load("res://resources/cards/monster_cards/extra_limbs.tres") as CardData).duplicate(true) as CardData
	var probe_card := CardData.new()
	var probe_effect := TargetedResponseProbeEffect.new()
	probe_card.effect = probe_effect
	target.mana_zone.append(probe_card)
	enemy.hand.append(enemy_card)
	enemy.current_ap = 10
	controller.current_unit = enemy
	_expect(controller.can_preview_card_targets(enemy, enemy_card, []), "implicit monster card can preview without notifying a mana card")
	_expect(probe_effect.responses == 0 and target.get_armor_stacks() == 0, "target preview does not invoke the response")
	_expect(controller.play_card(enemy, enemy_card, []), "paid implicit monster card starts")
	_expect(probe_effect.responses == 1, "paid EXTRA_LIMBS notifies its actual target exactly once despite three damage segments")
	_expect(target.get_armor_stacks() > 0, "the target response armor exists before EXTRA_LIMBS applies its damage")


# Removing upright's discard/reveal implementation, treating printed words as
# metadata, or routing reveals through draw must all fail this real card flow.
func _test_upright_reveals_without_draw_and_applies_each_classification() -> void:
	var f := DruidExpansionFixture.make("druid_spirit_whisper", false)
	var u: BattleUnitState = f.u
	var probe := DrawProbeStatus.new()
	u.add_status(probe)
	u.set_current_health(5)
	var before: int = f.enemy.get_current_health()
	var both := CardRegistry.get_card(CardIds.DRUID_WILD_SHAPE)
	u.hand.append(CardData.new())
	u.draw_pile.append(both)
	_expect(f.c.play_card(u, f.card, []), "play")
	_expect(u.get_current_health() == 8 and f.enemy.get_current_health() < before, "both contributions")
	_expect(probe.draws == 0 and u.hand.count(both) == 1, "reveal is not draw")
	_expect(u.is_druid_transformed() and u.current_ap == 8, "pay and transform")


func _expect(condition: bool, message: String) -> void:
	if condition:
		return
	_exit_code = 1
	push_error("DRUID_SPIRIT_WHISPER FAILURE: %s" % message)
