extends "res://scripts/cards/druid_weapon_spell.gd"
class_name DruidMoonlitMendCardEffect

## 共鸣只增加伤害。施法使用当前武器，即使巨熊等近战形态也能远程选敌。
func weapon_bonus(context: Dictionary) -> int:
	var inverse: bool = context.card._is_inverted_context(context)
	var paid: bool = context.get("druid_resonance_paid", context.get("pay_resonance", false))
	return (4 if inverse else 1) + ((4 if inverse else 2) if paid else 0)


func spell_mode(_context: Dictionary) -> int:
	return CardEnums.AttackMode.RANGED
