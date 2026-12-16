extends CardEffect
class_name LakeBlessEffect

## 发动时重新取水格，空放也消耗 AP。
func play(context: Dictionary = {}, _targets: Array = []) -> void:
	for t in HighPriestRules.wet_allies(context.controller, context.user):
		t.gain_armor(3, context)
		t.gain_next_strike_damage_bonus(2)
