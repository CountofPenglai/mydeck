extends RefCounted
class_name CathedralBattle

## 正式遭遇由布局快照保存祭台、圣徽和长椅。旧版通用战场仍就近摆放圣徽。
const PALADIN := &"gray_bastion_paladin"
const REMAINS := &"military_god_remains"
const ORACLE_REVEALED := &"oracle_revealed"
const AWAKENED := &"remains_awakened"
const WING_LANDED := &"wing_landed"
const WING_SLAM := &"wing_slam"
const CHARGE_LANDED := &"cathedral_charge_landed"
const BADGES := ["sword", "wing", "shield", "cup"]
const NAMES := ["圣剑", "圣翼", "圣盾", "圣杯"]
const CUP_DAMAGE := 10
const ALTAR := Vector2i(5, 2)
const PEWS := [Vector2i(3, 6), Vector2i(7, 6), Vector2i(3, 8)]
const ANCHORS := [Vector2i(2, 4), Vector2i(8, 4), Vector2i(2, 10), Vector2i(8, 10)]
const DESCRIPTIONS := ["每回合首次武器打击伤害+3。", "获得飞行，基础移动距离 +2。", "伤害减免+2。", "回合结束恢复4点生命。"]
var altar: BattleObjectState
var pillars: Array[BattleObjectState] = []
var holder_id := -1
var first_broken := -1
var half_health := false
var oracle_locked := false
var awakening := false
var cups: Array[BattleObjectState] = []


static func place_furniture(map: BattleMapData) -> void:
	for cell in [ALTAR] + ANCHORS + PEWS:
		var entry := BattleObjectPlacement.new()
		entry.cell = cell
		if cell == ALTAR:
			entry.object_kind = BattleObjectDefinition.Kind.SLEEPING_REMAINS
		elif ANCHORS.has(cell):
			entry.object_kind = BattleObjectDefinition.Kind.SACRED_PILLAR
		else:
			entry.object_kind = BattleObjectDefinition.Kind.CHAPEL_PEW
		map.object_placements.append(entry)


static func prepare(c: BattleController, u: BattleUnitState) -> void:
	if c.cathedral != null:
		return
	var battle := CathedralBattle.new()
	c.cathedral = battle
	battle.holder_id = u.unit_id
	c._emit_log("圣龛上刻着圣者的姓名。你看了两遍卒年，他在决战前就已去世。")
	u.add_status(OracleStatus.new())
	var authored := c.map_data.theme_id == &"gray_cathedral"
	battle.altar = c.get_battle_object_at_cell(ALTAR) if authored else place(c, ALTAR, BattleObjectDefinition.Kind.SLEEPING_REMAINS)
	for i in BADGES.size():
		var p := c.get_battle_object_at_cell(ANCHORS[i]) if authored else place(c, ANCHORS[i], BattleObjectDefinition.Kind.SACRED_PILLAR)
		if p == null:
			push_error("找不到圣徽柱格位 " + NAMES[i])
			return
		if c.adventure_effects.durability_badge() == BADGES[i]:
			p.current_health = 4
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
static func sword_bonus(u: BattleUnitState) -> int:
	if not has_badge(u, "sword") or int(u.enemy_state.runtime_state.get("sword_turn", -1)) == u.turn_serial:
		return 0
	return 3


static func claim_sword(u: BattleUnitState) -> int:
	var value := sword_bonus(u)
	if value > 0:
		u.enemy_state.runtime_state.sword_turn = u.turn_serial
	return value


func damaged(c: BattleController, u: BattleUnitState) -> void:
	if oracle_locked or half_health or u.unit_id != holder_id or u.get_current_health() * 2 > u.get_max_health():
		return
	half_health = true
	schedule(c)


func broken(c: BattleController, pillar: BattleObjectState) -> void:
	var i := pillars.find(pillar)
	if i < 0:
		return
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
		c.cathedral_presented.emit(ORACLE_REVEALED, u, null, status.warning)
		c.state_changed.emit()
		return


## 只接受最终死亡通知。生成后先结算击退，不能把圣骑原来的回合或尚未使用的神谕交给圣骸。
func revive(c: BattleController, fallen: BattleUnitState) -> void:
	if holder_id != fallen.unit_id or fallen.enemy_state.enemy_data.archetype_id != PALADIN:
		return
	oracle_locked = true
	awakening = true
	altar.destroyed = true
	clear_cups()
	fallen.remove_status("oracle")
	fallen.enemy_state.regular_plan = null
	if fallen.enemy_state.intent_plan != null:
		fallen.enemy_state.intent_plan.finish()
	var state := ChapterTwoEnemyCatalog.create_enemy(REMAINS, c.rng.randi())
	state.max_health_percent = fallen.enemy_state.max_health_percent
	var u := c.spawn_enemy_unit(state, altar.cell)
	if u == null:
		push_error("军神圣骸复起失败 " + str(altar.cell))
		return
	# 圣骸延续首领的危险诅咒。复起不会再次发放开战的坚韧或抵挡。
	AdventureBattleDangerService.transfer_form(fallen.enemy_state, state)
	EnemyCurseRules.show_passive(u, false)
	state.runtime_state.revived_remains = true
	holder_id = u.unit_id
	c._emit_log("一块铜牌从裹尸布里掉了出来。还是墓志上的名字，落款却是决战后第三天。『零号伤员。不得宣告死亡。』")
	c.cathedral_presented.emit(AWAKENED, u, fallen, null)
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

## 小圣杯是可通过的物件，踩碎后即使抵挡了伤害也不会恢复。
func place_cups(c: BattleController, u: BattleUnitState) -> void:
	clear_cups()
	var best: Array[Vector2i] = []
	var score := -1
	for rotation in 2:
		var centers: Array[Vector2i] = []
		var clear := 0
		for i in 3:
			var offset := BattleHexGrid.AXIAL_DIRECTIONS[rotation + i * 2] * 3
			var point := BattleHexGrid.axial_to_offset(BattleHexGrid.offset_to_axial(u.cell) + offset)
			centers.append(point)
			if BattlePathfinder.can_land(c, u, point) and c.get_battle_object_at_cell(point) == null:
				clear += 1
		if clear > score:
			best = centers
			score = clear
	for center in best:
		var cup := place(c, center, BattleObjectDefinition.Kind.LITTLE_CHALICE)
		if cup != null:
			cup.owner = u
			cup.owner_faction = u.faction
			cups.append(cup)


func hostile_chalice(unit: BattleUnitState, cell: Vector2i) -> BattleObjectState:
	for cup in cups:
		if cup.is_active() and cup.cell == cell and cup.owner_faction != unit.faction:
			return cup
	return null


func enter_chalice(c: BattleController, unit: BattleUnitState, cell: Vector2i) -> void:
	var cup := hostile_chalice(unit, cell)
	if cup != null:
		cup.destroyed = true
		c.apply_damage(cup.owner, unit, CUP_DAMAGE, "踩碎小圣杯", {"attack": true})
		c.state_changed.emit()


func clear_cups() -> int:
	var count := 0
	for cup in cups:
		if cup.is_active():
			count += 1
			cup.destroyed = true
		cup.owner = null
	cups.clear()
	return count


func end_turn(u: BattleUnitState) -> void:
	if u.unit_id != holder_id:
		return
	var oracle := u.get_status("oracle") as OracleStatus
	if oracle != null and oracle.attempted:
		if u.enemy_state.regular_plan != null:
			EnemyAdditionalIntent.resume(u)
		else:
			u.remove_status("oracle")
	if oracle == null or oracle.attempted or oracle.miracle != CardIds.ENEMY_GOD_CUP:
		clear_cups()
