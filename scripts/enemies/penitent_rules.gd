extends RefCounted
class_name PenitentRules

## 阶段只随确认死亡改变，声明内的点名、招式和友伤许可均保持不变。
const NORMAL := [&"penitent_march", &"penitent_verdict", &"penitent_ride"]
const BROKEN := [&"penitent_blood", &"penitent_sentence", &"penitent_ride", &"penitent_stampede"]


static func on_death(c: BattleController, victim: BattleUnitState) -> void:
	if victim.combat_tags.has("minion") or victim.combat_tags.has("summon") or victim.is_curse_proxy:
		return
	if victim.enemy_state != null and victim.enemy_state.enemy_data.enemy_rank == EnemyEnums.EnemyRank.MINION:
		return
	for u in c.enemy_units:
		if u == victim or not u.is_alive() or not u.is_deployed or u.enemy_state.enemy_data.archetype_id != &"punishment_knight":
			continue
		var state := u.enemy_state
		if not state.runtime_state.has("broken"):
			state.runtime_state.broken = true
			state.runtime_state.first_frenzy = true
			ChapterTwoEnemyCatalog.apply_art_variant(state, &"broken")
			c._emit_log("刑罚骑士进入血刑失控。")


static func permits(u: BattleUnitState, id: StringName) -> bool:
	return id in (BROKEN if u.enemy_state.runtime_state.has("broken") else NORMAL)


static func weight(c: BattleController, u: BattleUnitState, id: StringName, reach: Dictionary) -> float:
	var state := u.enemy_state
	var last := state.last_move_id
	var first := 15 if state.runtime_state.has("first_frenzy") else 0
	match id:
		&"penitent_march", &"penitent_blood":
			var blood := id == &"penitent_blood"
			var path := PenitentAttacks.march(c, u, blood)
			var hits := PenitentAttacks.victims(c, u, path, blood).size()
			# 扇形和血路的常规威胁距离均为四格。远处无法攻击时让位给疾跑贴近。
			if hits == 0 and EnemyTendencyRules.nearest_distance(c, u, u.cell) > 4:
				return 0
			var value := 15
			if hits >= 2:
				value += 15 if blood else 10
			return value * 0.5 if last in [&"penitent_march", &"penitent_blood"] else value
		&"penitent_verdict", &"penitent_sentence":
			if last in [&"penitent_verdict", &"penitent_sentence"]:
				return 0
			var wild := id == &"penitent_sentence"
			return (20 + first if wild else 15) + (15 if reach.get("throw_bonus", false) else 0)
		&"penitent_ride":
			if last == id:
				return 0
			if reach.get("hazard", false):
				return 30 if state.runtime_state.has("broken") else 35
			return 15
		&"penitent_stampede":
			var hits: int = lane(c, u).hits
			return 0 if last == id or hits == 0 else 20 + first + (20 if hits >= 2 else 0)
	return 0


static func grab_target(c: BattleController, u: BattleUnitState, targets: Array) -> BattleUnitState:
	var foe := EnemyTargetSelectionService.select(c, u, targets) as BattleUnitState
	if foe != null:
		return foe
	return targets.front() if not targets.is_empty() else null


static func charge_options() -> Dictionary:
	return {"width": 3, "base": 8, "center_base": 13, "friendly_fire": true, "push": 2, "push_center_only": true}


static func lane(c: BattleController, u: BattleUnitState) -> Dictionary:
	var best := {"hits": -1, "direction": -1, "area": []}
	for dir in 6:
		var line := BattleHexCharge.trace(c, u, dir, 4, u.cell, charge_options())
		var area: Array[Vector2i] = line.cells
		var hits := BattleHexLines.opponents(c, u, area).size()
		if hits > best.hits:
			best = {"hits": hits, "direction": dir, "area": area}
	return best
