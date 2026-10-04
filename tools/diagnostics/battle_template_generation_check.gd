extends Node
var failures := 0
func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + label)
func signature(map: BattleMapData) -> String:
	var result := str(map.layout_rows)
	for entry in map.terrain_cells:
		result += str([entry.cell, entry.terrain])
	for entry in map.object_placements:
		result += str([entry.cell, entry.object_kind, entry.fall_direction])
	return result
func _ready() -> void:
	var exists := ResourceLoader.exists("res://scripts/battle/battle_map_template_service.gd")
	check(exists, "template service exists")
	if exists:
		var service: Script = load("res://scripts/battle/battle_map_template_service.gd")
		for chapter in [1, 2]:
			var template: Resource = service.call("get_template", &"reef_pass" if chapter == 1 else &"bastion_gate")
			check(template != null, "chapter template registered")
			if template == null:
				continue
			for seed_value in range(64):
				var map: BattleMapData = service.call("build", template, seed_value, chapter == 1)
				check(map != null, "template builds seed %d" % seed_value)
				if map == null:
					continue
				check(map.grid_columns == 12 and map.grid_rows == (9 if chapter == 1 else 10), "authored dimensions")
				check(map.get_all_cells().size() == (80 if chapter == 1 else 98), "fixed floor count")
				check(service.call("validate", template, map).is_empty(), "connected map and valid content")
				check(signature(map) == signature(service.call("build", template, seed_value, chapter == 1)), "deterministic seed")
				var abyss := false
				for entry in map.terrain_cells:
					abyss = abyss or entry.terrain == BattleSurfaceState.Terrain.ABYSS
				check(chapter != 1 or abyss, "forced abyss is present")
				for entry in map.object_placements:
					check(BattleObjectDefinition.create_builtin(entry.object_kind).destructible, "all random blockers destructible")
					check(not template.get("protected_cells").has(entry.cell), "protected route has no random blocker")
				var enemies: Array[EnemyState] = []
				var encounter := EnemyCatalogRouter.pick_encounter(chapter, seed_value % 4, seed_value)
				for id in encounter.enemies:
					enemies.append(EnemyCatalogRouter.create_enemy(chapter, StringName(id), seed_value))
				var spawn: Dictionary = service.call("plan_spawns", map, enemies, seed_value)
				check(spawn.ok and spawn.cells.size() == enemies.size(), "full roster is planned")
				var scenario := (load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario).duplicate(true) as BattleScenario
				scenario.scene_prototype = null
				scenario.map_data = map
				scenario.enemies.assign(enemies)
				scenario.set("authored_enemy_spawn_cells", spawn.cells)
				var c := BattleController.new()
				c.setup(scenario)
				check(c.enemy_units.size() == enemies.size(), "all enemies spawned")
				if seed_value == 63:
					while enemies.size() <= map.enemy_spawn_cells.size():
						enemies.append(enemies[0])
					check(not service.call("plan_spawns", map, enemies, 64).ok, "capacity failure does not drop enemies")
	print("BATTLE_TEMPLATE_GENERATION_CHECK: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(0 if failures == 0 else 1)
