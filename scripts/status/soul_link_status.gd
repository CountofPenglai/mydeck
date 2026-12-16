extends StatusEffect
class_name SoulLinkStatus

## 兼爱以施法者的战斗编号标识一组链接。每一段只分配实际穿透防御的部分。
var caster_id := -1


func _init() -> void:
	status_id = "soul_link"
	display_name = "灵魂链接"


func get_damage_bonus(unit: BattleUnitState, _context: Dictionary = {}) -> int:
	return int(unit.unit_id != caster_id)


static func cast(c: BattleController, caster: BattleUnitState, members: Array) -> void:
	for ally in members:
		if ally.faction != caster.faction or not ally.is_alive():
			continue
		var link := SoulLinkStatus.new()
		link.caster_id = caster.unit_id
		ally.remove_status("soul_link")
		ally.add_status(link)
	c._emit_log("%s 施放兼爱之业，与同伴建立灵魂链接。" % caster.get_display_name())


static func share(c: BattleController, source: BattleUnitState, target: BattleUnitState, amount: int) -> int:
	var link := target.get_status("soul_link") as SoulLinkStatus
	if link == null or amount < 2:
		return amount
	var others: Array[BattleUnitState] = []
	for ally in c.units:
		if ally == target or not ally.is_alive() or not ally.is_deployed:
			continue
		var other := ally.get_status("soul_link") as SoulLinkStatus
		if other != null and other.caster_id == link.caster_id:
			others.append(ally)
	# 余数第一点留给受击者，其余按出场次序分配。直接失去生命不再走受伤钩子。
	var count := others.size() + 1
	var left := amount
	for i in others.size():
		var portion := mini(2, floori(float(amount) / count) + int(i + 1 < amount % count))
		if portion > 0:
			left -= portion
			c.lose_life(source, others[i], portion, "灵魂链接", {"shared_damage": true})
	return left


static func on_confirmed_death(c: BattleController, target: BattleUnitState, source: BattleUnitState) -> void:
	var link := target.get_status("soul_link") as SoulLinkStatus
	if link == null:
		return
	for member in c.units:
		var other := member.get_status("soul_link") as SoulLinkStatus
		if other == null or other.caster_id != link.caster_id:
			continue
		if target.unit_id == link.caster_id:
			member.remove_status("soul_link")
		elif member.unit_id == link.caster_id and member.is_alive():
			c.lose_life(source, member, 5, "随从死亡反噬")
