extends CardEffect
class_name EnemyBasicStrikeEffect

## 组件由攻击关键词解析。普通打击为零，派生的突进、追击可在卡牌资源上指定加值。
@export var base_strike_bonus := 0

func _init() -> void:
	uses_strike = true

func requires_weapon_choice(_context: Dictionary = {}) -> bool:
	return false

func play(context: Dictionary = {}, targets: Array = []) -> void:
	if targets.size() == 1:
		strike_target(context, targets[0])

## 单体角色和可破坏物件共享伤害加值与组件解析，附带的角色状态由子类另行判断。
func strike_target(context: Dictionary, target: Variant, bonus: int = 0) -> int:
	var controller := context.get("controller") as BattleController
	var user := context.get("user") as BattleUnitState
	var card := context.get("card") as CardData
	if controller == null or user == null or card == null:
		return 0
	bonus += base_strike_bonus
	var resolved := AttackComponentRules.resolve(user, card, context)
	if not resolved.ok:
		return 0
	if target is BattleUnitState:
		return controller.perform_strike_with_modifier(user, target, card, bonus, card.card_name, resolved.slot)
	if target is BattleObjectState:
		return controller.perform_object_strike_with_modifier(user, target, card, bonus, card.card_name, resolved.slot)
	return 0

func play_on_object(context: Dictionary = {}, target: BattleObjectState = null) -> void:
	play(context, [target])
