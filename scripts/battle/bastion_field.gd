extends RefCounted
class_name BastionField

## 灰垒油泥按连通片放置。候选格来自模板，模板已排除出生格和保留通道。
static func populate(template: BattleMapTemplate, map: BattleMapData, rng: RandomNumberGenerator, strong: bool) -> void:
	var seeds := template.terrain_candidates.duplicate()
	var barrels := template.object_candidates.duplicate()
	BattlefieldFeatureGenerator._shuffle_cells(seeds, rng)
	BattlefieldFeatureGenerator._shuffle_cells(barrels, rng)
	var count := rng.randi_range(2, 3) if strong else 2
	var minimum := 5 if strong else 4
	var earth := {}
	var excluded := {}
	for i in count:
		var desired := rng.randi_range(minimum, 9 if strong else 7)
		var patch: Array[Vector2i] = []
		for seed_cell in seeds:
			if excluded.has(seed_cell):
				continue
			var candidate := _cluster(seed_cell, seeds, excluded, desired)
			if candidate.size() > patch.size():
				patch = candidate
			if patch.size() == desired:
				break
		if patch.size() < minimum:
			break
		for cell in patch:
			var entry := BattleElementCell.new()
			entry.cell = cell
			entry.element = BattleSurfaceState.Element.EARTH
			entry.renewable = false
			map.element_cells.append(entry)
			earth[cell] = true
			excluded[cell] = true
			for neighbor in BattleHexGrid.neighbors(cell):
				excluded[neighbor] = true
	var blocked := {}
	for item in map.object_placements:
		blocked[item.cell] = true
	var needed := rng.randi_range(2, 3) if strong else rng.randi_range(1, 2)
	for adjacent in [true, false]:
		for cell in barrels:
			if earth.has(cell) or blocked.has(cell) or excluded.has(cell) != adjacent:
				continue
			blocked[cell] = true
			if not BattleMapTemplateService.connected(map, blocked):
				blocked.erase(cell)
				continue
			var item := BattleObjectPlacement.new()
			item.cell = cell
			map.object_placements.append(item)
			needed -= 1
			if needed == 0:
				return


static func _cluster(origin: Vector2i, candidates: Array, excluded: Dictionary, limit: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = [origin]
	var cursor := 0
	while cursor < cells.size() and cells.size() < limit:
		for cell in BattleHexGrid.neighbors(cells[cursor]):
			if candidates.has(cell) and not excluded.has(cell) and not cells.has(cell):
				cells.append(cell)
				if cells.size() == limit:
					break
		cursor += 1
	return cells
