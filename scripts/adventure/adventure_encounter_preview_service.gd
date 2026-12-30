extends RefCounted
class_name AdventureEncounterPreviewService

static func describe(run: PartyRunState, room: AdventureRoomState) -> Dictionary:
	if run == null or run.floor_state == null or room == null:
		return {}
	if AdventureDangerService.will_overrun(run.floor_state, room):
		var danger := AdventureDangerService.arrival_danger(run.floor_state, room)
		var bonus := AdventureDangerService.bonus_percent(danger)
		var hint := _curse_hint(run.floor_state, danger)
		return {"text": "预计危险 %d · 本章强敌，进入时确定阵容%s" % [danger, hint],
			"enemies": [], "danger_snapshot": {"bonus_percent": bonus}, "current_danger": run.floor_state.danger,
			"predicted_danger": danger, "damage_bonus_percent": bonus, "locked": false, "encounter_pending": true}
	if not room.content_revealed:
		return {}
	var payload := _locked_payload(run, room)
	var locked := not payload.is_empty()
	var predicted_danger := int(payload.get("danger_snapshot", {}).get("danger", run.floor_state.danger)) if locked else AdventureDangerService.arrival_danger(run.floor_state, room)
	if not locked and ChapterOneEliteSelection.is_pending(run, room):
		var curse_hint := _curse_hint(run.floor_state, predicted_danger) + " · 50%概率额外携咒"
		return {"text": "精英战斗：具体遭遇入场确定。预计危险 %d，危险增幅 %d%%%s" % [predicted_danger, AdventureDangerService.bonus_percent(predicted_danger), curse_hint],
			"enemies": [], "danger_snapshot": {}, "current_danger": run.floor_state.danger, "predicted_danger": predicted_danger,
			"damage_bonus_percent": AdventureDangerService.bonus_percent(predicted_danger), "locked": false, "encounter_pending": true}
	if not locked:
		var fixed := AdventureEncounterContent.get_encounter(room)
		if fixed.is_empty():
			return {}
		payload = _preview_payload(run, fixed, predicted_danger)
	var scenario := AdventureBattleScenarioBuilder.build(run, payload)
	if scenario == null:
		return {}
	var snapshot: Dictionary = payload.get("danger_snapshot", {}) as Dictionary
	var empowered := int(snapshot.get("empowered_slot", -1))
	var enemies: Array[Dictionary] = []
	for index in range(scenario.enemies.size()):
		var enemy := scenario.enemies[index] as EnemyState
		if enemy == null:
			continue
		AdventureBattleDangerService.apply_enemy(enemy, snapshot, index)
		enemies.append({
			"name": enemy.get_enemy_name(),
			"max_health": enemy.get_max_health(),
			"rank": enemy.get_rank_label(),
			"damage_bonus_percent": enemy.danger_damage_bonus_percent,
			"empowered": index == empowered,
			"passives": EnemyCurseRules.passives(enemy),
			"curse_label": EnemyCurseRules.label(enemy),
		})
	var label := "本场锁定危险 %d" % predicted_danger if locked else ("预计进入时危险 %d（首次探索 +1）" % predicted_danger if not room.visited else "预计进入时危险 %d" % predicted_danger)
	if not locked:
		label += _curse_hint(run.floor_state, predicted_danger)
		if int(payload.encounter_tier) == AdventureEnums.EncounterTier.ELITE:
			label += " · 50%概率额外携咒"
	if room.completed:
		label += "；该固定遭遇已完成，无需再战。"
	return {
		"text": label,
		"enemies": enemies,
		"danger_snapshot": snapshot.duplicate(true),
		"current_danger": run.floor_state.danger,
		"predicted_danger": predicted_danger,
		"damage_bonus_percent": int(snapshot.get("bonus_percent", 0)),
		"locked": locked,
	}

static func _locked_payload(run: PartyRunState, room: AdventureRoomState) -> Dictionary:
	if run.pending_transaction != null and run.pending_transaction.transaction_type == AdventureEnums.TransactionType.BATTLE:
		var payload: Dictionary = run.pending_transaction.payload
		if str(payload.get("room_id", "")) == room.room_id:
			return payload.duplicate(true)
	return {}

static func _preview_payload(run: PartyRunState, encounter: Dictionary, danger: int) -> Dictionary:
	var seed := int(encounter.get("seed", run.run_seed))
	var tier := int(encounter.get("tier", AdventureEnums.EncounterTier.WEAK))
	var chapter := EnemyCatalogRouter.chapter_for_floor(run.floor_index)
	var archetypes: Array = encounter.get("enemies", []) as Array
	return {"room_id": "", "encounter_tier": tier, "enemy_chapter": chapter, "enemy_archetypes": archetypes.duplicate(), "enemy_configs": encounter.get("enemy_configs", []).duplicate(true), "battle_seed": seed, "enemy_health_percent": run.enemy_health_percent, "danger_snapshot": AdventureBattleDangerService.forecast(danger, chapter, tier, encounter, run.floor_state)}


static func _curse_hint(floor: AdventureFloorState, predicted: int) -> String:
	var hint := ""
	if not floor.danger_curses.is_empty():
		hint = " · 本层受咒：" + AdventureDangerService.curse_text(floor)
	if AdventureDangerService.gains_curse(floor, predicted):
		hint += " · 进格时新增一种诅咒，本战生效"
	return hint
