extends RefCounted
class_name DruidSpellDamage

## 非武器法术按智力结算，每名角色只取一次通用加值。
static func prepare(c: BattleController, u: BattleUnitState, target: BattleUnitState, card: CardData, base: int, label: String) -> DamageContext:
	var ctx := {"controller":c, "user":u, "card":card, "source_card":card, "target":target,
		"damage_type":CardEnums.DamageType.INTELLIGENCE, "resolved_damage_type":CardEnums.DamageType.INTELLIGENCE, "area":true}
	var hit := DamageContext.create(c, u, target, base + u.get_damage_bonus(ctx), label)
	hit.metadata = ctx
	return hit


static func deal(c: BattleController, u: BattleUnitState, target: BattleUnitState, card: CardData, base: int, label: String, kind := CardEnums.DamageKind.SPELL) -> int:
	var hit := prepare(c, u, target, card, base, label)
	hit.metadata.damage_kind = kind
	return c.apply_damage(u, target, hit.amount, label, hit.metadata)
