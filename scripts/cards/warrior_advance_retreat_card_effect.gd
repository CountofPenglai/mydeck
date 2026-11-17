extends CardEffect
class_name WarriorAdvanceRetreatCardEffect

@export var steady_armor := 2
@export var assault_damage_bonus := 5

func _init() -> void:
	uses_strike = true

func has_finisher(_context: Dictionary = {}) -> bool:
	return true

func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.get("controller") as BattleController
	var u := context.get("user") as BattleUnitState
	var card := context.get("card") as CardData
	if c == null or u == null or targets.size() != 1:
		return
	# 使用支付时锁定的模式，打击中进入架势不能把普通效果反转为终势。
	if bool(context.get("finisher_active", false)):
		c.perform_strike_with_modifier(u, targets[0], card, assault_damage_bonus, "进退有势·终势", str(context.get("equipment_slot", "")))
	else:
		c.perform_unit_strike_with_after_effects(u, targets[0], card, "进退有势", str(context.get("equipment_slot", "")), Callable(self, "_prepare").bind(c, u, context))

func _prepare(c: BattleController, u: BattleUnitState, context: Dictionary) -> void:
	u.gain_armor(steady_armor, context)
	WarriorStanceService.enter_stance(c, u, context)
