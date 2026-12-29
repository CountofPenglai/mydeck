extends Node
var failures := 0
func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + label)
func _ready() -> void:
	var script: Script = load("res://scripts/battle/battle_pathfinder.gd")
	check(script.has_method("create_search"), "resumable path search exists")
	if script.has_method("create_search"):
		var map := BattleTemplateFixtures.map_from_rows(PackedStringArray([".~~.", "...."]))
		var surfaces := BattleSurfaceState.new()
		surfaces.setup(map)
		var search: RefCounted = script.call("create_search", map, surfaces, Vector2i.ZERO, Callable(), false, false, true)
		check(search.call("advance", 2) <= 2, "strict expansion budget")
		check(search.call("cost_to", Vector2i(3, 0)) == -1, "unknown cost stays unknown")
		check(search.call("path_to", Vector2i(3, 0)).is_empty(), "no speculative path")
		while not search.call("is_exhausted"):
			search.call("advance", 2)
		check(search.call("cost_to", Vector2i(3, 0)) == 3, "flight crosses gap")
		var path: Array = script.call("find_path", map, surfaces, Vector2i.ZERO, Vector2i(3, 0), Callable())
		check(path.size() > 4, "walk detours gap")
		var full: RefCounted = script.call("create_search", map, surfaces, Vector2i.ZERO, Callable(), false, false, true)
		full.call("advance", 100)
		check(search.call("path_to", Vector2i(3, 0)) == full.call("path_to", Vector2i(3, 0)), "resuming preserves shortest path")
		map = BattleTemplateFixtures.map_from_rows(PackedStringArray(["....", "...."]))
		surfaces.setup(map)
		surfaces.set_terrain(Vector2i(1, 0), BattleSurfaceState.Terrain.ABYSS)
		surfaces.set_terrain(Vector2i(2, 0), BattleSurfaceState.Terrain.ABYSS)
		path = script.call("find_path", map, surfaces, Vector2i.ZERO, Vector2i(3, 0), Callable())
		check(script.call("get_path_cost", path, surfaces) == 3, "no water surcharge")
		for x in [1, 2]:
			surfaces.set_base_element(Vector2i(x, 0), BattleSurfaceState.Element.EARTH)
		check(script.call("get_path_cost", path, surfaces) == 4, "consecutive mud costs one additional step")
		surfaces.clear()
		surfaces.create_advanced_surface(Vector2i(1, 0), BattleSurfaceState.Element.ICE, 1)
		var stop_map := BattleTemplateFixtures.map_from_rows(PackedStringArray(["...."]))
		check(not script.call("find_path", stop_map, surfaces, Vector2i.ZERO, Vector2i(3, 0), Callable()).is_empty(), "ice allows continuing the move")
		check(not script.call("find_path", stop_map, surfaces, Vector2i.ZERO, Vector2i(3, 0), Callable(), true).is_empty(), "protection can cross ice")
		var c := BattleTemplateFixtures.make_controller(PackedStringArray(["...."]), Vector2i.ZERO, [])
		var u: BattleUnitState = c.player_units[0]
		BattleTemplateFixtures.set_flying(u, true)
		check(u.is_flying(), "fixture can fly")
		var pillar := BattleObjectState.create(42, BattleObjectDefinition.Kind.UNSTABLE_PILLAR, Vector2i(1, 0))
		c.battle_objects.append(pillar)
		check(not script.call("can_traverse", c, u, Vector2i(1, 0)), "cannot fly over high pillar")
		pillar.definition = BattleObjectDefinition.create_builtin(BattleObjectDefinition.Kind.RUBBLE)
		check(script.call("can_traverse", c, u, Vector2i(1, 0)), "can fly over rubble")
		check(not script.call("can_land", c, u, Vector2i(1, 0)), "cannot land on rubble")
	print("BATTLE_PATH_SEARCH_CHECK: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(0 if failures == 0 else 1)
