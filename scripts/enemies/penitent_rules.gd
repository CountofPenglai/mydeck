extends RefCounted
class_name PenitentRules

## 失控只改变下一次选招，不能替换玩家看到的招式资源。两阶段共享奔踏间隔。
const NORMAL := [&"penitent_march", &"penitent_verdict", &"penitent_ride"]
const BROKEN := [&"penitent_blood", &"penitent_sentence", &"penitent_stampede"]
const RIDES := [&"penitent_ride", &"penitent_stampede"]


static func check_health(u: BattleUnitState) -> void:
	if u.enemy_state == null or u.enemy_state.enemy_data.archetype_id != &"punishment_knight":
		return
	if not u.enemy_state.runtime_state.has("broken") and u.get_current_health() * 2 <= u.get_max_health():
		u.enemy_state.runtime_state.broken = true
		ChapterTwoEnemyCatalog.apply_art_variant(u.enemy_state, &"broken")


static func permits(u: BattleUnitState, id: StringName) -> bool:
	if id in RIDES and u.enemy_state.last_move_id in RIDES:
		return false
	var broken := u.enemy_state.runtime_state.has("broken") or u.get_current_health() * 2 <= u.get_max_health()
	return (id in BROKEN) if broken else (id in NORMAL)


static func weight(c: BattleController, u: BattleUnitState, id: StringName, targets: Array) -> int:
	match id:
		&"penitent_march":
			return 25 if EnemyTendencyRules.nearest_distance(c, u, u.cell) > 3 else 10
		&"penitent_blood":
			var path := BattleApproachPath.approach(c, u, 3, true)
			return 20 if BastionInfantry.adjacent_count(c, u, path.back()) >= 2 else 10
		&"penitent_sentence", &"penitent_verdict":
			for t in targets:
				if EnemyTendencyRules.health_ratio(t) <= 0.5:
					return 25
			return 15
	var wide := id == &"penitent_stampede"
	var choice := lane(c, u, wide)
	return (15 if wide else 10) + (15 if choice.hits >= 2 else 0) if choice.hits > 0 else 0


static func charge_options(wide: bool) -> Dictionary:
	if wide:
		return {"width": 3, "base": 8, "center_base": 13, "friendly_fire": true, "push": 2, "push_center_only": true}
	return {"base": 10}


## 红区保存方向和原点，侧翼与中线共同参与阻挡。
static func lane(c: BattleController, u: BattleUnitState, wide: bool) -> Dictionary:
	var best := {"hits": -1, "direction": -1, "area": []}
	for dir in 6:
		var line := BattleHexCharge.trace(c, u, dir, 4, u.cell, charge_options(wide))
		var area: Array[Vector2i] = line.cells
		var hits := BattleHexLines.opponents(c, u, area).size()
		if hits > best.hits:
			best = {"hits": hits, "direction": dir, "area": area}
	return best
