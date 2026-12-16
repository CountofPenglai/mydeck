extends CardEffect
class_name UnplayableCardEffect

## 废牌只占用抽牌与手牌位置，没有诅咒或打出效果。
func can_play(_context: Dictionary = {}) -> bool:
	return false
