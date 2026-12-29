extends RangerWeaponCardEffect
class_name RangerSeamlessPursuitCardEffect


func play(context: Dictionary = {}, targets: Array = []) -> void:
	_enqueue_weapon_strike(context, targets[0], "无缝追击", 0, 1.0, {}, effect_priority)


## 在打击及派生效果结清后授予，攻击物件同样生效。
func on_play_completed(user: BattleUnitState) -> void:
	user.remove_status("ranger_universal_combo")
	user.add_status(RangerUniversalComboStatus.new())
