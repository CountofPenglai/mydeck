extends RefCounted
class_name EnemyInspectionModel

# 将当前战斗事实转换为玩家可读数据；不选牌、不判失败、不访问随机数。
static func vitals(u: BattleUnitState, c: BattleController) -> Array[Dictionary]:
	var config := c.config if c != null else BattleConfig.new()
	var hp := u.get_current_health()
	var armor := u.get_armor_stacks()
	var ap := u.current_ap
	var max_hp := u.get_max_health()
	var max_armor := u.get_armor_limit()
	var max_ap := u.get_max_ap(config)
	return [
		{"band": "vital", "id": &"hp", "label": "生命", "value": "%d / %d" % [hp, max_hp], "current": hp, "limit": max_hp},
		{"band": "vital", "id": &"armor", "label": "护甲", "value": "%d/%d" % [armor, max_armor], "current": armor, "limit": max_armor},
		{"band": "vital", "id": &"ap", "label": "AP", "value": "%d / %d" % [ap, max_ap], "current": ap, "limit": max_ap},
	]


static func build(u: BattleUnitState, c: BattleController) -> Dictionary:
	var data := u.enemy_state.enemy_data
	var config := c.config if c != null else BattleConfig.new()
	var stats := vitals(u, c)
	stats.append({"label": "力量 / 敏捷 / 智力", "value": "%d / %d / %d" % [u.get_strength(), u.get_agility(), u.get_intelligence()]})
	stats.append({"label": "眩晕", "value": StunStatus.progress(u)})
	var weapon := u.get_active_weapon_equipment()
	var damage := u.enemy_state.build_strike_profile_object().primary_base_damage
	stats.append({"label": "武器基础 / 通用加值", "value": "%d / %+d" % [damage, u.get_damage_bonus({"controller": c})]})
	stats.append({"label": "基础射程", "value": "%d 格" % u.get_attack_range()})
	stats.append({"label": "每回合移动", "value": "%d 格" % u.get_move_distance(config, 0, c != null and c.current_unit != u)})
	var damage_type := weapon.damage_type if weapon != null else data.innate_damage_type
	stats.append({"label": "伤害计算", "value": ["力量", "敏捷", "智力"][clampi(damage_type, 0, 2)]})
	if u.enemy_state.danger_damage_bonus_percent > 0:
		stats.append({"band": "immediate", "label": data.get_rank_label() + "与危险", "value": "生命+%d%%  伤害+%d%%" % [u.enemy_state.danger_bonus_percent, u.enemy_state.danger_damage_bonus_percent]})
	var statuses := BattleStatusIcon.collect(u)
	if not u.enemy_state.battle_curse_id.is_empty() and not EnemyCurseRules.is_passive(u.enemy_state):
		stats.append({"band": "immediate", "label": "送葬钟声", "value": CurseCatalog.find(u.enemy_state.battle_curse_id).display_name})
	var threat: Variant = EnemyTargetSelectionService.first_threat(c, u)
	if threat != null and not u.is_stealthed():
		stats.append({"band": "immediate", "id": &"target", "label": "第一仇恨", "value": threat.get_display_name()})
	if u.combat_tags.has("spectral_relic"):
		var runtime := u.enemy_state.runtime_state
		var order := "紧随骑士" if runtime.get("immediate", false) else "本轮最后" if u.combat_tags.has("last_in_round") else "敏捷 8"
		var state := "警戒中" if u.has_status("opportunity") else "已受命" if runtime.get("ordered", false) else "等待命令"
		stats.append({"band": "immediate", "label": "遗兵", "value": "%s · %s" % [order, state]})
	var tags := EnemyTendencyRules.tags(u)
	var style := "倾向贴近并在武器有效范围内作战。" if EnemyTendencyRules.distance_style(u) == &"melee" else "倾向保持有效射程，减少无必要的贴身。"
	if tags.has("aggressive"):
		style += "偏重进攻"
	elif tags.has("defensive"):
		style += "偏重防御与支援"
	else:
		style += "攻守较为均衡"
	if tags.has("finisher"):
		style += "，优先收割残血目标"
	if tags.has("wounded_berserk") and EnemyTendencyRules.health_ratio(u) <= 0.35:
		style += "，当前残血时更为激进"
	elif tags.has("wounded_guard") and EnemyTendencyRules.health_ratio(u) <= 0.35:
		style += "，当前残血时更注重自保"
	style += "。"
	var intent_rows := EnemyIntentPresentation.public_rows(u)
	var hidden := u.is_stealthed() and intent_rows.is_empty()
	var p := u.enemy_state.intent_plan if not hidden else null
	if u.is_stealthed() and u.enemy_state.runtime_state.has("next_feast"):
		p = u.enemy_state.runtime_state.next_feast
	var oracle := u.get_status("oracle") as OracleStatus
	var no_turn := not EnemyIntentPresentation.has_turn(u)
	if no_turn:
		style = "不会主动行动。受到伤害会影响圣骑的圣徽。"
	for row in intent_rows:
		BattleThreat.decorate_step(row, c, u, threat)
		var d := row.declaration as EnemyIntentDeclaration
		if d != null and not d.high_risk_cells.is_empty():
			row.target = "高危区域 · %d 格，执行时索敌" % d.high_risk_cells.size()
		elif d != null and d.target_visibility == EnemyIntentDeclaration.TargetVisibility.EXPLICIT:
			if d.target_kind == EnemyIntentDeclaration.TargetKind.AREA:
				row.target = "锁定区域 · %d 格" % d.warning_cells.size() if not d.warning_cells.is_empty() else "锁定地面区域"
			else:
				var names := PackedStringArray()
				if c != null:
					for target in EnemyMoveWarning.locked_units(c, d):
						names.append(target.get_display_name())
				row.target = "锁定：" + ("、".join(names) if not names.is_empty() else "目标已离场")
		elif d != null and d.target_source == EnemyIntentDeclaration.TargetSource.PREVIOUS_ACTUAL:
			row.target = "沿用第 %d 项的实际目标" % (d.inherit_slot + 1)
	var scheme := EnemyIntentSchemeRules.label(p.scheme_id) if p != null else "自由方案"
	if p != null and p.move != null:
		scheme = p.get_headline()
	if hidden:
		scheme = "潜行中"
	if data.archetype_id == &"kraken" and c != null:
		stats.append({"band": "immediate", "label": "存活腕足", "value": str(BattleAttackCoverage.arms(c, u).size())})
	var movement := EnemyIntentPresentation.movement(c, u)
	var lines := PackedStringArray(["基础数值"])
	if movement >= 0:
		lines.append("可移动 %d 格" % movement)
	for stat in stats:
		lines.append("%s：%s" % [stat.label, stat.value])
	for icon in statuses:
		lines.append("%s　%s" % [icon.title, icon.description])
	lines.append("战斗风格\n" + style)
	var alerts := PackedStringArray()
	var exposure := u.get_status(BreachStatus.ID) as BreachStatus
	if exposure != null:
		var direction := "所有方向" if exposure.full else "标记方向120°内"
		var duration := "自身" if exposure.applied_by == u else exposure.applied_by.get_display_name()
		alerts.append("破绽 · 直到%s下个回合开始，来自%s的攻击伤害翻倍。" % [duration, direction])
	if data.archetype_id == &"punishment_knight" and u.enemy_state.runtime_state.has("broken"):
		alerts.append("血刑失控 · 此后选招可伤及友军")
	if data.archetype_id == &"standard_bearer" and c != null:
		var flag := BattleStandard.placed(c, u)
		if flag != null:
			alerts.append("已插旗 · 战旗生命 %d/%d" % [flag.current_health, flag.get_max_health()])
		elif u.enemy_state.active_weapon_index == 0:
			alerts.append("携旗 · 战旗生命 %d/16" % u.enemy_state.runtime_state.get("carried_health", 16))
		else:
			alerts.append("战旗已毁 · 本场仅使用佩剑")
	if data.archetype_id == &"holy_spearman" and u.turn_serial < 3:
		alerts.append("殉圣之誓 · %d个自身回合后殉圣" % (3 - u.turn_serial))
	if data.archetype_id == &"gray_shield_guard" and u.get_armor_stacks() > 0:
		alerts.append("据守 · 有护甲时具有借机攻击")
	if u.has_status("martin_companion"):
		alerts.append("小马丁 · 下次主动攻击前协攻")
	if data.archetype_id == &"field_priest" and c != null:
		alerts.append("留守的马丁 · %d/3" % MartinCompanion.at_home(c, u))
	if c != null and c.cathedral != null and c.cathedral.holder_id == u.unit_id:
		for i in CathedralBattle.BADGES.size():
			if CathedralBattle.has_badge(u, CathedralBattle.BADGES[i]):
				alerts.append(CathedralBattle.NAMES[i] + " · " + CathedralBattle.DESCRIPTIONS[i])
		if oracle != null and not u.is_stealthed():
			alerts.append(oracle.display_name)
	if not u.is_stealthed() and u.enemy_state.regular_plan != null:
		alerts.append("追加行动后继续 " + u.enemy_state.regular_plan.get_headline())
	lines.append_array(alerts)
	lines.append("实时意图 · " + scheme)
	var summary := p.get_summary() if p != null and p.move != null else ""
	if not summary.is_empty():
		lines.append(summary)
	for row in intent_rows:
		lines.append(EnemyIntentPresentation.slot_text(row))
	# 完整武器、永久畸变与牌组规则保留在折叠区，避免精简首页时丢失可检查信息。
	var traits := RulesTextFormatter.format_enemy_unit(u, false)
	if u.has_status("tenacity"):
		traits += "\n坚韧 %d：死亡结算开始时消耗1层，生命变为1并取消该次死亡（包括斩杀）；最多9层，不衰减，战后清理。" % u.get_status("tenacity").stacks
	if p != null and not p.planned_manifest_fields.is_empty():
		traits += "\n显化：" + "、".join(p.planned_manifest_fields)
	if p != null and p.expected_decay_life > 0:
		traits += "\n预计衰退：失去%d生命" % p.expected_decay_life
	if data.moves.is_empty():
		traits += "\n牌区：牌库 %d · 手牌 %d · 弃牌 %d · 显化 %d · 放逐 %d" % [u.draw_pile.size(), u.hand.size(), u.discard_pile.size(), u.enchant_zone.size(), u.exiled_pile.size()]
	var specials := PackedStringArray()
	if p != null:
		for step in p.forced_steps:
			specials.append(str(step.get("label", "特性行动")))
	return {"statuses": statuses, "movement": movement, "alerts": alerts, "no_turn": no_turn, "hidden": hidden, "title": u.get_display_name(), "portrait": data.portrait, "stats": stats, "style_text": style, "intent_rows": intent_rows,
		"compact_text": "潜行中" if hidden else ("无主动意图" if no_turn else EnemyIntentPresentation.compact(p)), "traits_text": traits.replace("【收尾·驻足】", "行动后留在原地。"), "plain_text": "\n".join(lines),
		"move_summary": summary.replace("【收尾·驻足】", "行动后留在原地。"), "uses_moves": not data.moves.is_empty(), "scheme": scheme, "specials": specials, "unallocated": p != null and p.move == null and not p.execution_prepared}
