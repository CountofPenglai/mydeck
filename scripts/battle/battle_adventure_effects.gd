extends RefCounted
class_name BattleAdventureEffects

## 每场战斗独立的奇物计次、临时整备和圣物格。重开只读进战快照，绝不修改冒险背包。
var powers: Dictionary = {}
var setup: Dictionary = {}
var marks: Array[Vector2i] = []
var event := ""
var copied := false
var pinned_round := -1


func _init(snapshot: Dictionary = {}) -> void:
	setup = snapshot
	event = str(setup.get("event", ""))
	powers = setup.get("powers", {})


func durability_badge() -> String:
	return str(setup.get("cracked_pillar", ""))


func opening(c: BattleController) -> void:
	for u in c.player_units:
		if u.character_state == null:
			continue
		var id := u.character_state.adventure_character_id
		var armor := int(setup.get("camp_armor", {}).get(id, 0)) + int(powers.get("armor", 0))
		var block := int(setup.get("shadow_guard", false)) + int(powers.get("guard", 0))
		if armor > 0 or block > 0:
			c.enqueue_trigger(_prepare, [c, u, armor, block], BattleEffectPriority.BENEFIT, "行前整备")


func _prepare(c: BattleController, unit: BattleUnitState, armor: int, block: int) -> void:
	if unit.is_alive():
		if armor > 0:
			unit.gain_armor(armor, {"controller": c, "reason": "camp"})
		if block > 0:
			var status := BlockStatus.new()
			status.stacks = block
			unit.add_status(status)


func hand_delta(u: BattleUnitState) -> int:
	if u.character_state == null:
		return 0
	var debt := str(setup.get("wage_debt", ""))
	return int(powers.get("hand", 0)) - int(not debt.is_empty() and debt == u.character_state.adventure_character_id)


func movement_delta(u: BattleUnitState, next_turn: bool) -> int:
	if u.character_state == null or u.turn_serial + int(next_turn) > 1:
		return 0
	return int(powers.get("move", 0))


## 只承认正在结算的出牌行动，排除起手、自然抽牌、消耗品和复写自身。
func card_draw(c: BattleController) -> void:
	if copied or not powers.has("copy"):
		return
	var frame := c.resolution_runner.current_action_frame
	if frame == null or not frame.context is CardPlayContext:
		return
	var caster := (frame.context as CardPlayContext).user
	if not c.player_units.has(caster):
		return
	copied = true
	for u in c.player_units:
		if u != caster and u.character_state != null and u.is_alive():
			c.enqueue_trigger(_copy, [c, u], BattleEffectPriority.BENEFIT, "抄信人的复写纸")


func _copy(c: BattleController, u: BattleUnitState) -> void:
	if u.is_alive():
		u.draw_cards(1, c.rng, {"controller": c, "reason": "copy"})


func displaced(c: BattleController, source: BattleUnitState, target: BattleUnitState) -> void:
	if not powers.has("pin") or pinned_round == c.battle_round:
		return
	if not c.player_units.has(source) or not c.enemy_units.has(target):
		return
	pinned_round = c.battle_round
	c.enqueue_trigger(_pin, [c, source, target, int(powers.pin), "守誓长钉"], BattleEffectPriority.PENALTY, "守誓长钉")


func _pin(c: BattleController, source: BattleUnitState, target: BattleUnitState, damage: int, label: String) -> void:
	if not target.is_alive():
		return
	c.apply_damage(source, target, damage, label, {"fixed_damage": true})
	RangerRootedStatus.apply(c, target, true)


func mark_round(c: BattleController) -> void:
	if event == "supper":
		if c.battle_round > 3:
			marks.clear()
		elif marks.is_empty():
			var cell := _meal_cell(c)
			if cell != BattleHexGrid.INVALID_CELL:
				marks.append(cell)
		return
	if event != "nail":
		return
	marks.clear()
	for u in c.turn_order:
		if c.player_units.has(u) and u.character_state != null and u.is_alive() and u.get_status("ranger_rooted") == null:
			marks.append(u.cell)
			if marks.size() == 2:
				break


## 从部署区和敌军间的可通行区域挑一格，按双方最短步数平衡距离。站位本身不作为永久阻挡。
func _distances(c: BattleController, side: Array) -> Dictionary:
	var dist := {}
	var queue: Array[Vector2i] = []
	for u in side:
		if u.is_alive() and u.is_deployed:
			dist[u.cell] = 0
			queue.append(u.cell)
	var i := 0
	while i < queue.size():
		var cell := queue[i]
		i += 1
		for other in BattleHexGrid.neighbors(cell):
			if dist.has(other) or not c.map_data.is_valid_cell(other):
				continue
			var object := c.get_battle_object_at_cell(other)
			if object != null and object.blocks_movement():
				continue
			dist[other] = int(dist[cell]) + 1
			queue.append(other)
	return dist


func _meal_cell(c: BattleController) -> Vector2i:
	var party := _distances(c, c.player_units)
	var guards := _distances(c, c.enemy_units)
	var result := BattleHexGrid.INVALID_CELL
	var center := Vector2i(roundi((c.map_data.grid_columns - 1) * 0.5), roundi((c.map_data.grid_rows - 1) * 0.5))
	var best := 100000
	for cell in party:
		if not guards.has(cell) or c.get_unit_at_cell(cell) != null:
			continue
		var score := 3 * BattleHexGrid.distance(cell, center) + maxi(int(guards[cell]), int(party[cell])) + absi(int(guards[cell]) - int(party[cell]))
		if score < best:
			best = score
			result = cell
	if result == BattleHexGrid.INVALID_CELL:
		push_error("第四份圣餐缺少双方可达的领餐格")
	return result


## 与轮末地表共用行动完成边界。格上目标按轮末位置确定，圣手治疗到达结算点时再选人。
func collect_end(c: BattleController) -> void:
	for cell in marks:
		var u := c.get_unit_at_cell(cell)
		if u == null:
			continue
		if event == "supper":
			c.enqueue_trigger(c.heal_unit, [null, u, 8, "领餐"], BattleEffectPriority.BENEFIT, "领餐")
		elif event == "nail":
			c.enqueue_trigger(_pin, [c, null, u, 8, "钉影"], BattleEffectPriority.PENALTY, "钉影")
	if event == "nail":
		marks.clear()
	if c.battle_round <= 3:
		if powers.has("sharing"):
			c.enqueue_trigger(_bread, [c, int(powers.sharing), "分饼圣手"], BattleEffectPriority.BENEFIT, "分饼圣手")
		if powers.has("bread"):
			c.enqueue_trigger(_bread, [c, int(powers.bread), "奇物治疗"], BattleEffectPriority.BENEFIT, "奇物治疗")


func _bread(c: BattleController, amount: int, label: String) -> void:
	var recipient: BattleUnitState
	for u in c.player_units:
		if u.character_state == null or not u.is_alive():
			continue
		if recipient == null or u.get_current_health() * recipient.get_max_health() < recipient.get_current_health() * u.get_max_health():
			recipient = u
	if recipient != null:
		c.heal_unit(null, recipient, amount, label)
