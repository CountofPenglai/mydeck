extends StatusEffect
class_name TideBlessingStatus

## 赐福和祈愿均按施术者分别记账。只在正式付费后把一次吸血绑定到整张攻击牌。
var caster_id := -1
var prayer := false
var charges := 0


static func grant(source: BattleUnitState, recipient: BattleUnitState, is_prayer: bool) -> void:
	var key := ("lake_prayer_" if is_prayer else "tide_blessing_") + str(source.unit_id)
	var boon := recipient.get_status(key) as TideBlessingStatus
	if boon == null:
		boon = TideBlessingStatus.new()
		boon.status_id = key
		boon.caster_id = source.unit_id
		boon.prayer = is_prayer
		recipient.add_status(boon)
	else:
		boon.stacks += 1
	boon.charges += int(not is_prayer)
	boon._refresh()


func _refresh() -> void:
	display_name = "舍身祈愿" if prayer else "怒潮赐福（吸血 %d 次）" % charges


func get_damage_bonus(_u: BattleUnitState, context: Dictionary = {}) -> int:
	return 3 * stacks if prayer else stacks * int(context.get("strike", false))


func get_damage_reduction(_u: BattleUnitState, _context: Dictionary = {}) -> int:
	return stacks if prayer else 0


static func bind_attack(u: BattleUnitState, card: CardData) -> void:
	for boon in u.statuses:
		if boon is TideBlessingStatus and boon.charges > 0:
			boon.charges -= 1
			boon._refresh()
			u.active_attack_lifesteal_cards[card.get_instance_id()] = true
			return


static func expire_from(c: BattleController, source: BattleUnitState) -> void:
	for u in c.units:
		for boon in u.statuses.duplicate():
			if boon is TideBlessingStatus and boon.caster_id == source.unit_id:
				u.remove_status(boon.status_id)
