extends Node

var failures := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + label)

func _ready() -> void:
	var map := BattleMapData.new()
	check(map.get_all_cells().size() == 108, "legacy rectangle")
	check(map.has_method("get_cell_kind"), "authored layout classification exists")
	if map.has_method("get_cell_kind"):
		map.set("layout_rows", PackedStringArray([".~# "]))
		map.call("rebuild_layout_geometry")
		check(map.is_valid_cell(Vector2i.ZERO), "floor is valid")
		check(not map.is_valid_cell(Vector2i(1, 0)), "gap is not landing")
		check(map.get_all_cells().size() == 1, "floor enumeration")
		check(map.call("get_layout_cells").size() == 3, "outside excluded")
		map.set("layout_rows", PackedStringArray([".~.#."]))
		map.call("rebuild_layout_geometry")
		var c := BattleController.new()
		c.map_data = map
		c.targeting.setup(c)
		check(c.targeting.has_line_of_sight(Vector2i.ZERO, Vector2i(2, 0)), "gap is transparent")
		check(not c.targeting.has_line_of_sight(Vector2i.ZERO, Vector2i(4, 0)), "permanent wall blocks sight")
		for cell in map.call("get_layout_cells"):
			for point in map.get_cell_polygon(cell):
				check(Rect2(Vector2.ZERO, map.map_size).has_point(point), "polygon inside map bounds")
		map.set("layout_rows", PackedStringArray([". ."]))
		map.call("rebuild_layout_geometry")
		check(not c.targeting.has_line_of_sight(Vector2i.ZERO, Vector2i(2, 0)), "outside blocks sight")
	print("BATTLE_MAP_LAYOUT_CHECK: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(0 if failures == 0 else 1)
