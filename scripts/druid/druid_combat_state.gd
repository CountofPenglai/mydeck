extends RefCounted
class_name DruidCombatState

## 键是战斗中的实体牌。同名牌各自记账，字典插入顺序就是入区顺序。
## 余额与本轮产量分别记录，避免每次显示、付款都重新统计根系。
var temporary := 0
var _remaining := {}
var _production := {}


func reset_for_battle() -> void:
	temporary = 0
	_remaining.clear()
	_production.clear()


func get_mana() -> int:
	var total := temporary
	for value in _remaining.values():
		total += int(value)
	return total


func capacity() -> int:
	var total := 0
	for value in _production.values():
		total += int(value)
	return total


func remaining(card: CardData) -> int:
	return int(_remaining.get(card, 0))


func production(card: CardData) -> int:
	return int(_production.get(card, 0))


func refresh(card: CardData, amount: int) -> int:
	var previous := remaining(card)
	_production[card] = maxi(0, amount)
	_remaining[card] = _production[card]
	return maxi(0, amount - previous)


func remove(card: CardData) -> void:
	_remaining.erase(card)
	_production.erase(card)


func gain_temporary(amount: int) -> int:
	var actual := maxi(0, amount)
	temporary += actual
	return actual


func can_pay_mana(amount: int, excluded: CardData = null) -> bool:
	return get_mana() - remaining(excluded) >= amount


## 预览和实付共用分配结果，整笔不足时绝不扣一部分。
func payment(amount: int, excluded: CardData = null) -> Dictionary:
	var cost := maxi(0, amount)
	if not can_pay_mana(cost, excluded):
		return {}
	var plan := {"temporary": mini(cost, temporary), "cards": {}}
	cost -= int(plan.temporary)
	for card in _remaining:
		if cost == 0:
			break
		if card == excluded or remaining(card) == 0:
			continue
		var part := mini(cost, remaining(card))
		plan.cards[card] = part
		cost -= part
	return plan


func pay_mana(amount: int, excluded: CardData = null) -> bool:
	var plan := payment(amount, excluded)
	if plan.is_empty():
		return false
	temporary -= int(plan.temporary)
	for card in plan.cards:
		_remaining[card] -= int(plan.cards[card])
	return true


func clear_mana() -> int:
	var cleared := get_mana()
	temporary = 0
	for card in _remaining:
		_remaining[card] = 0
	return cleared


## 支付失败回滚时保留原实体引用及先后顺序。
func snapshot() -> Dictionary:
	return {"temporary": temporary, "production": _production.duplicate(), "remaining": _remaining.duplicate()}


func restore(data: Dictionary) -> void:
	temporary = int(data.temporary)
	_remaining = data.remaining.duplicate()
	_production = data.production.duplicate()
