extends "res://scripts/cards/druid_weapon_spell.gd"
class_name DruidManaClawCardEffect


func weapon_bonus(context: Dictionary) -> int:
	return context.user.mana_zone.size() * (2 if context.card._is_inverted_context(context) else 1)
