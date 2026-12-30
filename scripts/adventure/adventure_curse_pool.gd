extends RefCounted
class_name AdventureCursePool

## 普通诅咒先决定通用池或章节池，再在池内均匀抽取。调用方传入该来源所属的随机序列。
const COMMON := ["blood", "cripple", "possession", "unrest"]
const CHAPTERS := {1: ["drowning", "isolation", "scale"], 2: ["martyrdom", "alms", "ascension", "judgment"]}
const BOSSES := {"high_priest": "universal_love", "abyss_scale": "gluttony", "gray_bastion_paladin": "devotion"}


static func draw(chapter: int, rng: RandomNumberGenerator, elite := false, excluded := PackedStringArray()) -> String:
	# 仍先选池，只有一侧还有候选时直接选该池。预先排除同层已生效项，不重掷。
	var common := COMMON.filter(func(id): return not excluded.has(id) and (not elite or id != "unrest"))
	var local: Array = CHAPTERS[chapter].filter(func(id): return not excluded.has(id))
	var pool := common if local.is_empty() or (not common.is_empty() and rng.randi_range(0, 1) == 0) else local
	if pool.is_empty():
		push_error("第 %d 章诅咒候选已耗尽" % chapter)
		return ""
	return pool[rng.randi_range(0, pool.size() - 1)]


static func is_ordinary(chapter: int, id: String) -> bool:
	return COMMON.has(id) or CHAPTERS.get(chapter, []).has(id)
