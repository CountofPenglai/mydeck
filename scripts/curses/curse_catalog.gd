extends RefCounted
class_name CurseCatalog

const ORDINARY_PATHS := [
	"res://resources/curses/blood.tres",
	"res://resources/curses/cripple.tres",
	"res://resources/curses/possession.tres",
	"res://resources/curses/unrest.tres",
	"res://resources/curses/drowning.tres",
	"res://resources/curses/isolation.tres",
	"res://resources/curses/scale.tres",
	"res://resources/curses/martyrdom.tres",
	"res://resources/curses/alms.tres",
	"res://resources/curses/ascension.tres",
	"res://resources/curses/judgment.tres",
]
const BOSS_PATHS := [
	"res://resources/curses/devotion.tres",
	"res://resources/curses/universal_love.tres",
	"res://resources/curses/gluttony.tres",
]


static func load_definitions(include_boss: bool = true) -> Array[CurseDefinition]:
	var result: Array[CurseDefinition] = []
	var paths := ORDINARY_PATHS.duplicate()
	if include_boss:
		paths.append_array(BOSS_PATHS)
	for path in paths:
		var definition := load(path) as CurseDefinition
		if definition != null:
			result.append(definition)
	return result


static func find(id: String) -> CurseDefinition:
	var path := "res://resources/curses/%s.tres" % id
	if path not in ORDINARY_PATHS and path not in BOSS_PATHS:
		return null
	return load(path) as CurseDefinition
