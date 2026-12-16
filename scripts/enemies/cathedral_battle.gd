extends RefCounted
class_name CathedralBattle

## 每场共用一套圣徽，换阶段保留场上真实物件。格位锚点在占位战场上向最近空格收拢。
const PALADIN := &"gray_bastion_paladin"
const REMAINS := &"military_god_remains"
const BADGES := ["sword", "wing", "shield", "cup"]
const NAMES := ["圣剑", "圣翼", "圣盾", "圣杯"]
const ANCHORS := [Vector2i(2, 4), Vector2i(8, 4), Vector2i(2, 10), Vector2i(8, 10)]
const DESCRIPTIONS := ["每回合首次武器打击伤害+3。", "最大AP和移动距离各+1。", "伤害减免+2。", "回合结束恢复4点生命。"]
var altar: BattleObjectState
var pillars: Array[BattleObjectState] = []
var holder_id := -1
var first_broken := -1
var half_health := false
var oracle_locked := false
var awakening := false


static func prepare(c: BattleController, u: BattleUnitState) -> void:
	if c.cathedral != null:
		return
	var battle := CathedralBattle.new()
	c.cathedral = battle
	battle.holder_id = u.unit_id
	u.add_status(OracleStatus.new())
	battle.altar = place(c, Vector2i(5, 2), BattleObjectDefinition.Kind.SLEEPING_REMAINS)
	for i in BADGES.size():
		var p := place(c, ANCHORS[i], BattleObjectDefinition.Kind.SACRED_PILLAR)
		if p == null:
			push_error("找不到圣徽柱格位 " + NAMES[i])
			return
		p.definition.display_name = NAMES[i] + "廊柱"
		p.definition.description = DESCRIPTIONS[i] + p.definition.description
		battle.pillars.append(p)


static func place(c: BattleController, anchor: Vector2i, kind: int) -> BattleObjectState:
	var best := BattleHexGrid.INVALID_CELL
	var distance := 999
	for cell in c.map_data.get_all_cells():
		if not c.map_data.is_valid_cell(cell) or c.get_unit_at_cell(cell) != null or c.get_battle_object_at_cell(cell) != null:
			continue
		var score := c.map_data.get_distance(anchor, cell)
		if score < distance:
			best = cell
			distance = score
	return c.spawn_battle_object(kind, best)


static func has_badge(u: BattleUnitState, badge: String) -> bool:
	if u == null or u.battle_controller == null:
		return false
	var battle := u.battle_controller.cathedral
	var i := BADGES.find(badge)
	return battle != null and battle.holder_id == u.unit_id and i >= 0 and i < battle.pillars.size() and battle.pillars[i].is_active()


## 从实际打击入口认领，预览、非打击伤害、同回合第二击都不消耗。
static func claim_sword(u: BattleUnitState) -> int:
	if not has_badge(u, "sword") or int(u.enemy_state.runtime_state.get("sword_turn", -1)) == u.turn_serial:
		return 0
	u.enemy_state.runtime_state.sword_turn = u.turn_serial
	return 3


func damaged(c: BattleController, u: BattleUnitState) -> void:
	if oracle_locked or half_health or u.unit_id != holder_id or u.get_current_health() * 2 > u.get_max_health():
		return
	half_health = true
	schedule(c)


func broken(c: BattleController, pillar: BattleObjectState) -> void:
	var i := pillars.find(pillar)
	if i < 0:
		return
	if i == 1:
		for u in c.enemy_units:
			if u.unit_id == holder_id:
				u.current_ap = mini(u.current_ap, u.get_max_ap(c.config))
	if first_broken < 0 and not oracle_locked:
		first_broken = i
		schedule(c)


func schedule(c: BattleController) -> void:
	# 有外层行动时由行动完成点收口。无行动的地表、状态等在当前触发树末尾检查。
	if c.get_current_action_id() <= 0:
		c.resolution_runner.enqueue_after_current_effect_queue(publish, [c], "神谕预告")


func publish(c: BattleController) -> void:
	if oracle_locked or (first_broken < 0 and not half_health):
		return
	for u in c.enemy_units:
		if u.unit_id != holder_id or not u.is_alive():
			continue
		var status := u.get_status("oracle") as OracleStatus
		if status == null:
			return
		oracle_locked = true
		var index := first_broken if first_broken >= 0 else c.rng.randi_range(0, 3)
		status.reveal(c, u, index, half_health or u.get_current_health() * 2 <= u.get_max_health())
		c.state_changed.emit()
		return


## 只接受最终死亡通知。生成后先结算击退，不能把圣骑原来的回合或尚未使用的神谕交给圣骸。
func revive(c: BattleController, fallen: BattleUnitState) -> void:
	if holder_id != fallen.unit_id or fallen.enemy_state.enemy_data.archetype_id != PALADIN:
		return
	oracle_locked = true
	awakening = true
	altar.destroyed = true
	var state := ChapterTwoEnemyCatalog.create_enemy(REMAINS, c.rng.randi())
	state.max_health_percent = fallen.enemy_state.max_health_percent
	var u := c.spawn_enemy_unit(state, altar.cell)
	if u == null:
		push_error("军神圣骸复起失败 " + str(altar.cell))
		return
	holder_id = u.unit_id
	for other in c.units.duplicate():
		if other != u and other.is_alive() and other.is_deployed and u.cell_distance_to(other) == 1:
			c.force_move_away(other, u.cell, 2, u)
	c.resolution_runner.enqueue_after_current_effect_queue(first_wing, [c, u], "复起后声明圣翼")


func first_wing(c: BattleController, u: BattleUnitState) -> void:
	awakening = false
	if not u.is_alive():
		return
	var id := &"god_wing" if has_badge(u, "wing") else &"god_fall"
	for move in u.enemy_state.enemy_data.moves:
		if move.move_id == id:
			u.enemy_state.intent_plan = EnemyMovePlanner.commit(c, u, move, c.battle_round + 1)
			c.state_changed.emit()
			return
