extends StatusEffect
class_name SecretPotionStatus

## 刷新同种药剂只保留一份后续触发。发牌走临时牌入口，不算抽牌。
var recipe: StringName
var expires: int
var last_grant: int


static func drink(c: BattleController, u: BattleUnitState, item: ConsumableData) -> void:
	var status := SecretPotionStatus.new()
	status.recipe = item.recipe_id
	status.status_id = "consumable_" + str(item.recipe_id)
	status.display_name = item.item_name
	status.expires = u.turn_serial + 2
	# 先让旧潜行自然结束，再尝试入潜，防止刷新被当作重复进入吞掉。
	status.trigger_priorities["on_turn_end"] = BattleEffectPriority.BENEFIT - 1
	u.remove_status(status.status_id)
	u.add_status(status)
	if status.recipe == &"invisibility":
		c.enter_ranger_stealth(u, item.item_name)
	else:
		status._grant(u)


func _grant(u: BattleUnitState) -> void:
	var card := CardRegistry.get_card(CardIds.SKY_STRIKE if recipe == &"flight" else CardIds.FLAME_BREATH)
	u.hand.append(card)
	u.mark_temporary_card(card, 0, true, true)
	last_grant = u.turn_serial


func on_turn_start(u: BattleUnitState, _context: Dictionary = {}) -> void:
	if recipe != &"invisibility" and u.turn_serial > last_grant and u.turn_serial <= expires:
		_grant(u)


func on_turn_end(u: BattleUnitState, context: Dictionary = {}) -> void:
	if recipe == &"invisibility":
		context.controller.enter_ranger_stealth(u, display_name)
	if u.turn_serial >= expires:
		stacks = 0
