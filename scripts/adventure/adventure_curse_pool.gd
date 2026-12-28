extends RefCounted
class_name AdventureCursePool

## 普通诅咒先决定通用池或章节池，再在池内均匀抽取。调用方传入该来源所属的随机序列。
const COMMON := ["blood", "cripple", "possession", "unrest"]
const CHAPTERS := {1: ["drowning", "isolation", "scale"], 2: ["martyrdom", "alms", "ascension", "judgment"]}
const BOSSES := {"high_priest": "universal_love", "abyss_scale": "gluttony", "gray_bastion_paladin": "devotion"}


static func draw(chapter: int, rng: RandomNumberGenerator, elite := false) -> String:
	var pool: Array = CHAPTERS[chapter]
	if rng.randi_range(0, 1) == 0:
		pool = COMMON.filter(func(id): return id != "unrest") if elite else COMMON
	return pool[rng.randi_range(0, pool.size() - 1)]


static func is_ordinary(chapter: int, id: String) -> bool:
	return COMMON.has(id) or CHAPTERS.get(chapter, []).has(id)
