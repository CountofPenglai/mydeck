extends RefCounted
class_name AdventureEnemySnapshot

## 数组位置就是出场顺序。只冻结允许出场的招式，不生成敌方牌组或消耗随机数。
static func generate(chapter: int, archetypes: Array) -> Array:
	var result: Array = []
	for archetype in archetypes:
		var moves := EnemyMoveCatalog.ids(chapter, StringName(archetype))
		if moves.is_empty() or archetype == CathedralBattle.REMAINS:
			push_error("第%d章遭遇中包含不可出场的敌人 %s" % [chapter, archetype])
			return []
		result.append({"archetype": str(archetype), "moves": Array(PackedStringArray(moves))})
	return result


static func restore(chapter: int, record: Dictionary) -> EnemyState:
	if not validate([record.get("archetype")], [record], chapter):
		return null
	return EnemyCatalogRouter.create_enemy(chapter, StringName(record.archetype), 0, null, false)


static func validate(archetypes: Variant, records: Variant, chapter: int) -> bool:
	if chapter not in [1, 2] or not archetypes is Array or archetypes.is_empty() \
			or not records is Array or records.size() != archetypes.size():
		return false
	for i in range(records.size()):
		var record: Variant = records[i]
		if not record is Dictionary or not (archetypes[i] is String or archetypes[i] is StringName) or record.get("archetype") != archetypes[i]:
			return false
		var moves := EnemyMoveCatalog.ids(chapter, StringName(archetypes[i]))
		if moves.is_empty() or archetypes[i] == CathedralBattle.REMAINS or record.has("cards") or not record.get("moves") is Array or record.moves != Array(PackedStringArray(moves)):
			return false
	return true
