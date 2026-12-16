extends RefCounted
class_name DruidFirefly


static func positions(runtime: EquipmentRuntimeState) -> Array:
	return runtime.get_data("projections", [])


static func place(runtime: EquipmentRuntimeState, cell: Vector2i) -> void:
	var points := positions(runtime)
	if points.has(cell):
		return
	points.append(cell)
	if points.size() > 3:
		points.pop_front()
	runtime.set_data("projections", points)


static func draw_choice(u: BattleUnitState, cards: Array[CardData]) -> void:
	var c := u.battle_controller
	var source := CardData.new()
	source.card_name = "星辉猎弓"
	c.resolution_runner.request_zone_card_choice(u, source, PackedStringArray(["hand"]), 0, 1,
		"可将本阶段抽到的1张牌存入法力区，然后抽1张牌", _store.bind(u), func(card: CardData) -> bool: return cards.has(card), true)


static func _store(selected: Array[CardData], u: BattleUnitState) -> void:
	if selected.is_empty():
		return
	var c := u.battle_controller
	if u.move_hand_card_to_mana(selected.front(), {"controller":c, "reason":"firefly"}):
		c.resolution_runner.enqueue_after_current_effect_queue(_draw, [u], "星辉补抽")


static func _draw(u: BattleUnitState) -> void:
	u.draw_cards(1, u.battle_controller.rng, {"controller":u.battle_controller, "reason":"firefly"})


static func exchange(u: BattleUnitState, runtime: EquipmentRuntimeState, index: int) -> bool:
	var points := positions(runtime)
	if index < 0 or index >= points.size():
		return false
	var old := u.cell
	if not u.battle_controller.apply_transfer_to_cell(u, points[index], "星辉换位"):
		return false
	if points.has(old):
		points.remove_at(index)
	else:
		points[index] = old
	return true


## 一次完整双持打击只进入此处一次。每个投影独立检查视线，不再调用打击入口。
static func volley(u: BattleUnitState, runtime: EquipmentRuntimeState, original: BattleUnitState) -> void:
	var c := u.battle_controller
	for point in positions(runtime).duplicate():
		c.enqueue_effect(_shot, [u, point, original], 0, "虫群投影", null, 0.0)


static func _shot(u: BattleUnitState, point: Vector2i, original: BattleUnitState) -> void:
	var c := u.battle_controller
	var options: Array[BattleUnitState] = []
	for enemy in c.get_opposing_units(u):
		if not enemy.is_alive() or not enemy.is_deployed:
			continue
		for cell in enemy.get_occupied_cells():
			if c.map_data.get_distance(point, cell) <= 3 and c.targeting.has_line_of_sight(point, cell):
				options.append(enemy)
				break
	if options.is_empty():
		return
	var target := original if options.has(original) else options[c.rng.randi_range(0, options.size() - 1)]
	c.apply_damage(u, target, 1, "虫群投影", {"fixed_damage":true, "attack":true})
