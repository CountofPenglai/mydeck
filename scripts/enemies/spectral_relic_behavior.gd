extends TacticalEnemyBehavior
class_name SpectralRelicBehavior

# 唤醒后的遗兵在圆头像、详情与战场共用一张小图。
const ART_BY_ROLE := {
	&"sword": preload("res://assets/art/battle_units/chapter_two/spectral_relic_sword.png"),
	&"lance": preload("res://assets/art/battle_units/chapter_two/spectral_relic_lance.png"),
	&"bolt": preload("res://assets/art/battle_units/chapter_two/spectral_relic_bolt.png"),
	&"codex": preload("res://assets/art/battle_units/chapter_two/spectral_relic_codex.png"),
}

## 遗兵有独立回合和真实面板。唯一的预告在唤醒时提交，不在自动回合钩子里重新抽选。
static func spawn(c: BattleController, knight: BattleUnitState, index: int, cell: Vector2i, round_number: int) -> BattleUnitState:
	var role: StringName = SpectralRelics.ROLES[index]
	var data := EnemyData.new()
	data.archetype_id = &"spectral_relic"
	data.chapter = 2
	data.enemy_name = SpectralRelics.NAMES[role]
	data.portrait = ART_BY_ROLE[role]
	data.battle_sprite = data.portrait
	data.base_max_health = 4
	data.base_agility = SpectralRelics.SPEEDS[role]
	data.base_strength = 0
	data.base_intelligence = 0
	data.trait_summary = "飞行。爪牙。只按骑士命令行动一次，回合结束沉睡。"
	data.weapon_equipment = ChapterTwoEnemyCatalog._make_weapon({"name": data.enemy_name, "damage": 4 if role == &"sword" else 3, "range": SpectralRelics.RANGES[role], "range_type": EquipmentData.WeaponRangeType.RANGED if role == &"bolt" else EquipmentData.WeaponRangeType.MELEE})
	data.behavior = SpectralRelicBehavior.new()
	data.behavior.behavior_label = "遗兵"
	data.intent_tags = PackedStringArray(["balanced"])
	var move: EnemyMoveDefinition
	if role == &"codex":
		move = knight.enemy_state.curse_move.duplicate(true) as EnemyMoveDefinition
		move.action_ids = PackedStringArray([move.action_ids[0]])
		move.base_caps = PackedInt32Array([0])
		move.inherit_from = PackedInt32Array([-1])
		move.label = "复制·" + move.label
		move.description = CardRegistry.get_card(StringName(move.action_ids[0])).card_text
		move.warning_kind = EnemyIntentDeclaration.TargetKind.NONE
		move.stand_after = true
	else:
		move = load("res://resources/enemy_moves/relic_%s.tres" % role)
	data.moves.append(move)
	data.action_limits[StringName(move.action_ids[0])] = 1
	var state := EnemyState.new()
	state.enemy_data = data
	var unit := c.spawn_enemy_unit(state, cell)
	if unit == null:
		return null
	state.danger_bonus_percent = 0
	state.current_health = 4
	unit.combat_tags = PackedStringArray(["spectral_relic", "minion", "flying"])
	if role == &"lance":
		unit.combat_tags.append("last_in_round")
	state.runtime_state.merge({"slot": index, "role": role, "ordered": false, "owner_id": knight.unit_id})
	state.intent_plan = EnemyMovePlanner.commit(c, unit, move, round_number)
	return unit


func lock_intent(_context: Dictionary = {}, _enemy_state = null) -> void:
	pass


func choose_action(context: Dictionary = {}, enemy_state = null) -> Dictionary:
	var u := enemy_state as BattleUnitState
	var c := context.controller as BattleController
	var state := u.enemy_state
	if not state.runtime_state.ordered or state.intent_plan.round_locked != c.battle_round:
		return {"action_started": false}
	return super.choose_action(context, enemy_state)
