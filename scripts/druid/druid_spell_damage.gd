extends RefCounted
class_name DruidSpellDamage

## 非武器法术按智力结算，每名角色只取一次通用加值。
static func deal(c: BattleController, u: BattleUnitState, target: BattleUnitState, card: CardData, base: int, label: String) -> int:
	var ctx := {"controller":c, "user":u, "card":card, "source_card":card, "target":target,
		"damage_type":CardEnums.DamageType.INTELLIGENCE, "resolved_damage_type":CardEnums.DamageType.INTELLIGENCE, "area":true}
	return c.apply_damage(u, target, maxi(0, base + u.get_damage_bonus(ctx)), label, ctx)
