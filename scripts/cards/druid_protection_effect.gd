extends CardEffect
class_name DruidProtectionEffect

## 正位选择友方，逆位保护自身。共鸣由通用支付流程处理。
func is_unit_target_allowed(context: Dictionary = {}, target: BattleUnitState = null) -> bool:
	var u := context.user as BattleUnitState
	return target != null and target.faction == u.faction


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var u := context.user as BattleUnitState
	var card := context.card as CardData
	var inverse := card._is_inverted_context(context)
	var target := u if inverse else targets[0] as BattleUnitState
	match card.card_id:
		CardIds.DRUID_BARK:
			target.gain_armor(7 if inverse else 4, context)
			if context.get("druid_resonance_paid", false):
				context.controller.heal_unit(u, target, 2, "厚皮" if inverse else "树皮术")
		CardIds.DRUID_THORNS:
			target.gain_armor(7 if inverse else 5, context)
			AttackDefenseStatus.grant(target, AttackDefenseStatus.SPINES if inverse else AttackDefenseStatus.THORN, 3, u)
		CardIds.DRUID_ROOT_SHELTER:
			if not inverse:
				target.gain_armor(10 if target.has_status("druid_root") else 6, context)
				return
			u.gain_armor(6, context)
			for ally in context.controller.units:
				if ally.is_deployed and ally.faction == u.faction and ally.is_alive() and ally.has_status("druid_root"):
					AttackDefenseStatus.grant(ally, AttackDefenseStatus.SYMBIOSIS, 2, u)
