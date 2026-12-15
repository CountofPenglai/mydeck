extends RefCounted
class_name AdventureEnemySnapshot

## 数组顺序对应出场位置。招式敌人冻结招式 ID，其余敌人暂时冻结牌组。
static func generate(chapter: int, archetypes: Array, rng: RandomNumberGenerator) -> Array:
	var result: Array = []
	for archetype in archetypes:
		var moves := EnemyMoveCatalog.ids(chapter, StringName(archetype))
		if not moves.is_empty():
			result.append({"archetype": str(archetype), "moves": Array(PackedStringArray(moves))})
			continue
		var rule := EnemyCatalogRouter.create_deck_rule(chapter, StringName(archetype))
		if rule == null:
			return []
		var cards: Array = []
		for stack in rule.generate_deck(0, rng):
			cards.append({"card_id": str(stack.card_data.card_id), "count": stack.count})
		result.append({"archetype": str(archetype), "cards": cards})
	return result

static func restore(chapter: int, record: Dictionary) -> EnemyState:
	if not validate([record.get("archetype")], [record], chapter):
		return null
	var enemy := EnemyCatalogRouter.create_enemy(chapter, StringName(record.get("archetype", "")), 0, null, false)
	if enemy != null and record.has("moves"):
		enemy.adventure_deck_locked = true
		return enemy
	if enemy == null or not record.get("cards") is Array:
		return null
	for value in record.cards:
		if not value is Dictionary or not value.get("card_id") is String or int(value.get("count", 0)) <= 0:
			return null
		var card := CardRegistry.get_card(StringName(value.card_id))
		if card == null:
			return null
		var stack := CardStack.new()
		stack.card_data = card
		stack.count = int(value.count)
		enemy.deck.append(stack)
	enemy.adventure_deck_locked = true
	return enemy

## 保存边界验证，不能把缺失／损坏的快照解释为重新生成牌组的请求。
static func validate(archetypes: Variant, records: Variant, chapter: int) -> bool:
	if chapter not in [1, 2] or not archetypes is Array or archetypes.is_empty() \
			or not records is Array or records.size() != archetypes.size():
		return false
	for i in range(records.size()):
		var record: Variant = records[i]
		if not record is Dictionary or not (archetypes[i] is String or archetypes[i] is StringName) or record.get("archetype") != archetypes[i]:
			return false
		var moves := EnemyMoveCatalog.ids(chapter, StringName(archetypes[i]))
		if not moves.is_empty():
			if record.has("cards") or not record.get("moves") is Array or record.moves != Array(PackedStringArray(moves)):
				return false
			continue
		if record.has("moves"):
			return false
		var spec := ChapterTwoEnemyCatalog._get_spec(StringName(archetypes[i])) if chapter == 2 else ChapterOneEnemyCatalog._get_spec(StringName(archetypes[i]))
		# 被动单位（如凯旋雕像）可以合法拥有空牌组；空快照也必须保持锁定。
		if spec.is_empty() or not record.get("cards") is Array:
			return false
		for card in record.cards:
			if not card is Dictionary or not card.get("card_id") is String:
				return false
			var count: Variant = card.get("count")
			if not (count is int or count is float) or int(count) != count or count <= 0:
				return false
			var id := StringName(card.card_id)
			if not CardDefinitionIndex.PATHS.has(id) and not CardDefinitionIndex.DYNAMIC_IDS.has(id):
				return false
	return true
