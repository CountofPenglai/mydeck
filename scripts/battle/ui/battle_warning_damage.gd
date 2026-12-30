extends RefCounted
class_name BattleWarningDamage

## 以单格为落点的公开攻击值。逐段计算，最后才相加，不预支护甲、抵挡或消耗型效果。
static func amounts(c: BattleController, warning: Dictionary, intent_damage: Dictionary = {}) -> Dictionary[Vector2i, int]:
	var u := warning.owner as BattleUnitState
	var d := warning.get("declaration") as EnemyIntentDeclaration
	# 收槌与有架势时的回旋斩来自招式以外的公开提示。
	var id: StringName = d.card_id if d != null else warning.get("card_id", &"")
	var values: Dictionary[Vector2i, int] = {}
	var pair := _powers(c, u, id, warning)
	# 空格只显示无条件数值。已站人的格子按实战的目标判定计算凭依和孤绝。
	var occupied: Dictionary[Vector2i, Vector2i] = {}
	if EnemyCurseRules.ready(u, "possession") or u.has_status("enemy_curse_isolation"):
		for player in c.player_units:
			if player.is_alive() and player.is_deployed and warning.cells.has(player.cell):
				occupied[player.cell] = _powers(c, u, id, warning, player)
	if d != null and (pair != Vector2i.ZERO or id == CardIds.ENEMY_PALADIN_PRESS):
		intent_damage[d] = _rank(pair)
	var special: Array[Vector2i] = []
	match id:
		CardIds.ENEMY_PHALANX_BRAKE, CardIds.ENEMY_PHALANX_HAMMER, CardIds.ENEMY_PHALANX_DERAIL, CardIds.ENEMY_ANCHOR_RECALL, CardIds.ENEMY_SPECTRAL_CHARGE:
			special = warning.strong_cells
		CardIds.ENEMY_PHALANX_SHATTER:
			special = PhalanxAttackEffect.rings(c.map_data, d.warning_origin, 1)
		CardIds.ENEMY_PHALANX_ECHO, CardIds.ENEMY_PHALANX_CRACK:
			special = c.map_data.get_cells_in_range(d.warning_origin, 2 if id == CardIds.ENEMY_PHALANX_CRACK else 1)
		CardIds.ENEMY_ANCHOR_THROW, CardIds.ENEMY_SIEGE_FRAGMENT:
			special.append(warning.center)
		CardIds.ENEMY_ANCHOR_CALL:
			for cell in warning.cells:
				if c.surface_state.is_water(cell):
					special.append(cell)
		CardIds.ENEMY_PALADIN_PRESS:
			for t: BattleUnitState in warning.participants:
				special.append(t.cell)
		CardIds.ENEMY_GOD_WING:
			special.append(warning.center)
		CardIds.ENEMY_GOD_FALL:
			special = c.map_data.get_cells_in_range(warning.landing, 2)
		CardIds.ENEMY_PENITENT_STAMPEDE:
			var origin := BattleHexGrid.offset_to_axial(d.warning_origin)
			for step in range(1, 5):
				special.append(BattleHexGrid.axial_to_offset(origin + BattleHexGrid.AXIAL_DIRECTIONS[d.warning_direction] * step))
		CardIds.ENEMY_ABYSS_MAW:
			var target := AbyssScaleRules.maw_target(c, u, d)
			if target != null:
				special.append(target.cell)
		CardIds.ENEMY_ABYSS_SINK:
			special.append(d.warning_origin)
		CardIds.CURSE_INDUSTRY_JUDGMENT:
			for t in c.get_opposing_units(u):
				if t.is_deployed and t.get_current_health() * 2 <= t.get_max_health():
					special.append_array(t.get_occupied_cells())
	# 同一招的多段覆盖用实际命中次数，不按多边形数量或透明度推断。
	for cell: Vector2i in warning.cells:
		var powers: Vector2i = occupied.get(cell, pair)
		var amount := powers.y if special.has(cell) else powers.x
		match id:
			CardIds.ENEMY_GOD_WING:
				if special.has(cell):
					amount += powers.x
			CardIds.ENEMY_GOD_RAIN:
				amount *= int(warning.counts[cell])
			CardIds.ENEMY_GOD_FALL:
				amount = (powers.x if warning.charge_cells.has(cell) else 0) + (powers.y if special.has(cell) else 0)
			CardIds.ENEMY_SPECTRAL_RANK:
				amount = 0
				for center in d.target_cells:
					if c.map_data.get_distance(center, cell) <= 1:
						amount += powers.x
			CardIds.ENEMY_SIEGE_FIRE:
				amount = c.surface_state.water_damage(cell, amount, {"explosion": true, "damage_kind": CardEnums.DamageKind.FIRE})
		values[cell] = maxi(0, amount)
	return values


## 头顶徽记与地格预警取同一组单段值。徽记按高低排列，不把重叠地格的合计误作一击。
static func intent(c: BattleController, u: BattleUnitState, d: EnemyIntentDeclaration, first: Variant) -> Vector2i:
	if d == null or d.mode == EnemyIntentDeclaration.Mode.NORMAL:
		return Vector2i(_weapon(u, first as BattleUnitState, 0), 0)
	var pair := _powers(c, u, d.card_id, {})
	if pair == Vector2i.ZERO and d.card_id != CardIds.ENEMY_PALADIN_PRESS:
		var targets: Array[BattleUnitState] = []
		if d.target_visibility == EnemyIntentDeclaration.TargetVisibility.EXPLICIT:
			targets = EnemyMoveWarning.locked_units(c, d)
		pair = _direct(c, u, d.card_id, first if targets.is_empty() else targets[0])
	return _rank(pair)


static func _rank(pair: Vector2i) -> Vector2i:
	return Vector2i(maxi(pair.x, pair.y), 0 if pair.x == pair.y else mini(pair.x, pair.y))


## x 为普通区域，y 为特殊区域或另一段。没有第二段时为 0。
static func _powers(c: BattleController, u: BattleUnitState, id: StringName, warning: Dictionary, target: BattleUnitState = null) -> Vector2i:
	var base := 0
	var alternate := 0
	var bonus := u.get_damage_bonus({"controller": c, "resolved_damage_type": CardEnums.DamageType.STRENGTH})
	var attack := AttackDefenseStatus.amount(u, AttackDefenseStatus.BONUS)
	var divine := bonus - CharacterAttributeRules.get_damage_bonus(u.get_strength()) + attack
	if warning.has("hammer"):
		return Vector2i(DamageContext.scale_outgoing(7 + bonus + attack, u), 0)
	match id:
		CardIds.ENEMY_PHALANX_PRESS:
			base = DamageContext.scale_outgoing(9 + bonus + attack, u)
		CardIds.ENEMY_PHALANX_BRAKE:
			base = DamageContext.scale_outgoing(PhalanxAttackEffect.BRAKE_SIDE + bonus + attack, u)
			alternate = DamageContext.scale_outgoing(PhalanxAttackEffect.BRAKE_CENTER + bonus + attack, u)
		CardIds.ENEMY_PHALANX_HAMMER, CardIds.ENEMY_PHALANX_DERAIL:
			var thrown := id == CardIds.ENEMY_PHALANX_DERAIL
			base = DamageContext.scale_outgoing((8 if thrown else PhalanxAttackEffect.HAMMER_ARM_DAMAGE) + bonus + attack, u)
			alternate = DamageContext.scale_outgoing((13 if thrown else PhalanxAttackEffect.HAMMER_CENTER_DAMAGE) + bonus + attack, u)
		CardIds.ENEMY_PHALANX_OVERTURN:
			base = DamageContext.scale_outgoing(14 + bonus + attack, u)
		CardIds.ENEMY_PHALANX_SHATTER:
			base = DamageContext.scale_outgoing(PhalanxAttackEffect.SHATTER_PIECE_DAMAGE + bonus + attack, u)
			alternate = DamageContext.scale_outgoing(PhalanxAttackEffect.SHATTER_INNER_DAMAGE + bonus + attack, u)
		CardIds.ENEMY_PHALANX_ECHO, CardIds.ENEMY_PHALANX_CRACK:
			var broken := id == CardIds.ENEMY_PHALANX_CRACK
			base = DamageContext.scale_outgoing((4 if broken else 13) + bonus + attack, u)
			alternate = DamageContext.scale_outgoing((15 if broken else 6) + bonus + attack, u)
		CardIds.ENEMY_ANCHOR_THROW:
			base = DamageContext.scale_outgoing(3 + bonus + attack, u)
			alternate = DamageContext.scale_outgoing(9 + bonus + attack, u)
		CardIds.ENEMY_ANCHOR_RECALL:
			base = DamageContext.scale_outgoing(5 + bonus + attack, u)
			alternate = DamageContext.scale_outgoing(10 + bonus + attack, u)
		CardIds.ENEMY_ANCHOR_CALL, CardIds.ENEMY_LAKE_WAVE, CardIds.ENEMY_LAKE_BLESS:
			var intellect := u.get_damage_bonus({"controller": c, "resolved_damage_type": CardEnums.DamageType.INTELLIGENCE})
			var power := 7 if id == CardIds.ENEMY_ANCHOR_CALL else 12
			if id == CardIds.ENEMY_LAKE_BLESS:
				power = LakeBlessEffect.BASE_DAMAGE
			base = DamageContext.scale_outgoing(power + intellect + attack, u)
			if id == CardIds.ENEMY_ANCHOR_CALL:
				alternate = DamageContext.scale_outgoing(10 + intellect + attack, u)
		CardIds.ENEMY_ANCHOR_SLAM, CardIds.ENEMY_KRAKEN_AREA, CardIds.ENEMY_ANCHOR_SWEEP:
			var effect := CardRegistry.get_card(id).effect as EnemyFixedAreaEffect
			base = DamageContext.scale_outgoing(effect.base_damage + bonus + attack, u)
		CardIds.ENEMY_PALADIN_PRESS:
			# 大片虚线表示索敌范围，当前分摊者才承担伤害。
			var count := 0
			if warning.has("participants"):
				count = warning.participants.size()
			else:
				var forecast := CathedralMoves.press(c, u, c.current_unit != u)
				count = CathedralMoves.sharing(c, u, forecast.target).size()
			if count > 0:
				alternate = DamageContext.scale_outgoing(floori(30.0 / count) + divine, u)
		CardIds.ENEMY_PALADIN_DOUBLE:
			base = _weapon(u, target, -2)
		CardIds.ENEMY_GOD_WING:
			base = DamageContext.scale_outgoing(8 + divine, u)
			alternate = _weapon(u, target, 8)
		CardIds.ENEMY_PALADIN_VERDICT:
			base = DamageContext.scale_outgoing(16 + divine, u)
		CardIds.ENEMY_GOD_RAIN:
			base = DamageContext.scale_outgoing(10 + divine, u)
		CardIds.ENEMY_GOD_FALL:
			base = DamageContext.scale_outgoing(14 + divine, u)
			alternate = DamageContext.scale_outgoing(10 + divine, u)
		CardIds.ENEMY_GOD_CUP:
			base = DamageContext.scale_outgoing(CathedralBattle.CUP_DAMAGE + attack, u)
		CardIds.ENEMY_SPECTRAL_RANK:
			base = DamageContext.scale_outgoing(5 + attack, u)
		CardIds.ENEMY_PENITENT_RIDE:
			base = DamageContext.scale_outgoing(8 + bonus + attack, u)
		CardIds.ENEMY_PENITENT_STAMPEDE:
			var options := PenitentRules.charge_options()
			base = DamageContext.scale_outgoing(BattleHexCharge.direct_damage(c, u, null, options, false) + attack, u)
			alternate = DamageContext.scale_outgoing(BattleHexCharge.direct_damage(c, u, null, options, true) + attack, u)
		CardIds.ENEMY_ABYSS_MAW, CardIds.ENEMY_ABYSS_SINK:
			# 震荡区内仅中心受直接伤害。巨口在发动时才真正锁人。
			alternate = _weapon(u, target, 0)
		CardIds.ENEMY_GOD_BLADES:
			base = _weapon(u, target, 6)
		CardIds.ENEMY_CHAMPION_CLEAVE:
			# 断潮重劈出手时会换回主武器，预览只读剑的面板。
			var sword := u.enemy_state.enemy_data.weapon_equipment
			base = DamageContext.scale_outgoing(sword.base_damage + u.get_damage_bonus({"resolved_damage_type": sword.damage_type}) + 6 + attack + EnemyCurseRules.preview_strike_bonus(u, target), u, {"target": target})
		CardIds.ENEMY_BANNER_SURROUND:
			base = _weapon(u, target, 12)
			alternate = _weapon(u, target, 3)
		CardIds.ENEMY_RELIC_LANCE:
			base = _weapon(u, target, 3)
		CardIds.ENEMY_SPECTRAL_CHARGE:
			base = _weapon(u, target, SpectralKnightRules.CHARGE_SIDE)
			alternate = _weapon(u, target, SpectralKnightRules.CHARGE_CENTER)
		CardIds.ENEMY_ABYSS_CHARGE, CardIds.ENEMY_ABYSS_RETURN, CardIds.ENEMY_SIEGE_ROLL:
			base = _weapon(u, target, 4)
		CardIds.ENEMY_CHAMPION_CHARGE, CardIds.ENEMY_CHAMPION_THRUST:
			# 起手换长枪，回旋斩沿用长枪。预览期间不修改现用武器。
			base = _weapon(u, target, 4 if id == CardIds.ENEMY_CHAMPION_CHARGE else 6, "reserve")
		CardIds.ENEMY_SIEGE_BREACH, CardIds.ENEMY_SIEGE_LEFT:
			base = _weapon(u, target, 0)
		CardIds.ENEMY_SIEGE_RIGHT:
			base = _weapon(u, target, 2)
		CardIds.ENEMY_SIEGE_EARTH:
			base = DamageContext.scale_outgoing(5 + bonus + attack, u)
		CardIds.CURSE_INDUSTRY_ASCENSION:
			base = BattleMiracleRules._wing_options().base
		CardIds.CURSE_INDUSTRY_JUDGMENT:
			base = 6
			alternate = 10
		CardIds.ENEMY_SIEGE_FIRE, CardIds.ENEMY_SIEGE_FRAGMENT:
			base = 4
			if id == CardIds.ENEMY_SIEGE_FRAGMENT:
				alternate = 6
		CardIds.ENEMY_PALADIN_THROW:
			base = DamageContext.scale_outgoing(14 + divine, u)
		CardIds.ENEMY_GOD_THIRST:
			base = DamageContext.scale_outgoing(8 + divine, u)
		CardIds.ENEMY_PENITENT_SENTENCE:
			base = DamageContext.scale_outgoing(12 + bonus + attack, u)
			alternate = DamageContext.scale_outgoing(8 + bonus + attack, u)
		CardIds.ENEMY_PENITENT_VERDICT:
			base = DamageContext.scale_outgoing(8 + bonus + attack, u)
		CardIds.ENEMY_PENITENT_MARCH:
			base = DamageContext.scale_outgoing(5 + bonus + attack, u)
		CardIds.ENEMY_PENITENT_BLOOD:
			base = DamageContext.scale_outgoing(7 + bonus + attack, u)
		CardIds.ENEMY_SIEGE_FEINT:
			base = DamageContext.scale_outgoing(4 + bonus + attack, u)
		CardIds.MONSTER_EXTRA_LIMBS:
			var stat := u.build_strike_profile_object().primary_damage_type
			base = DamageContext.scale_outgoing(1 + u.get_damage_bonus({"controller": c, "resolved_damage_type": stat}), u)
		CardIds.ENEMY_SIEGE_ESCAPE, CardIds.ENEMY_SIEGE_LEAP:
			base = 4
		CardIds.ENEMY_SIEGE_CIRCLE:
			base = 6
		CardIds.ENEMY_SIEGE_FURY:
			base = 12
			alternate = 6
		CardIds.ENEMY_SIEGE_RETREAT:
			base = 2
		CardIds.ENEMY_HUNTER_EXTRACT, CardIds.ENEMY_BANNER_PLANT:
			var agility := u.get_damage_bonus({"controller": c, "resolved_damage_type": CardEnums.DamageType.AGILITY})
			if id == CardIds.ENEMY_BANNER_PLANT:
				base = _weapon(u, target, 4, "reserve")
				alternate = DamageContext.scale_outgoing(6 + agility + attack, u)
			else:
				base = DamageContext.scale_outgoing(8 + agility + attack, u)
		CardIds.ENEMY_MARTIN_PRAY, CardIds.ENEMY_GUARD_BASH, CardIds.ENEMY_LAKE_SPRING, CardIds.ENEMY_PRIEST_STRIKE, CardIds.ENEMY_BANNER_SIGNAL, CardIds.MONSTER_SEWAGE_SPIT, CardIds.MONSTER_SCORCH_SAC:
			var intellect := u.get_damage_bonus({"controller": c, "resolved_damage_type": CardEnums.DamageType.INTELLIGENCE})
			var power := 3
			match id:
				CardIds.MONSTER_SEWAGE_SPIT, CardIds.MONSTER_SCORCH_SAC: attack = 0
				CardIds.ENEMY_MARTIN_PRAY: power = 2
				CardIds.ENEMY_BANNER_SIGNAL: power = 4
				CardIds.ENEMY_PRIEST_STRIKE: power = 5
			base = DamageContext.scale_outgoing(power + intellect + attack, u)
	return Vector2i(base, alternate)


## 单体攻击按公开目标与实际武器组件取值，不执行出牌、索敌或费用结算。
static func _direct(c: BattleController, u: BattleUnitState, id: StringName, target: Variant) -> Vector2i:
	var extra := 0
	var secondary := 0
	match id:
		CardIds.ENEMY_CHAMPION_DOUBLE, CardIds.ENEMY_CHAMPION_RECALL:
			return Vector2i(_weapon(u, target as BattleUnitState, int(id == CardIds.ENEMY_CHAMPION_RECALL), "reserve"), 0)
		CardIds.ENEMY_HUNTER_PULL, CardIds.ENEMY_CHAMPION_PARRY:
			extra = -2
		CardIds.ENEMY_RELIC_BOLT, CardIds.ENEMY_OMEN_MELEE:
			extra = 1
		CardIds.ENEMY_SPECTRAL_VOLLEY:
			return Vector2i(_weapon(u, target as BattleUnitState, 2, "paired"), 0)
		CardIds.ENEMY_HUNTER_SPEAR, CardIds.ENEMY_GUARD_STAB:
			extra = 2
		CardIds.ENEMY_WALL_WATCH, CardIds.ENEMY_HOLY_SWEEP, CardIds.ENEMY_SIEGE_SLAM, CardIds.ENEMY_SIEGE_CHASE:
			extra = 3
			if id == CardIds.ENEMY_SIEGE_CHASE:
				secondary = _weapon(u, target as BattleUnitState, 0, "", false)
		CardIds.ENEMY_SIEGE_THROAT, CardIds.ENEMY_HUNTER_CUT:
			extra = 5
		CardIds.ENEMY_HOLY_BLOOM:
			secondary = DamageContext.scale_outgoing(10 + AttackDefenseStatus.amount(u, AttackDefenseStatus.BONUS), u)
		CardIds.ENEMY_PURSUING_SLASH:
			if target != null:
				var ratio: float = float(target.get_current_health()) / maxi(1, target.get_max_health()) if target is BattleUnitState else target.get_health_ratio()
				extra = 4 if ratio <= 0.25 else (2 if ratio <= 0.5 else 0)
		CardIds.ENEMY_BANNER_LEAD:
			if target is BattleUnitState and BattleStandard.isolated(c, u, target):
				extra = 4
		CardIds.ENEMY_COVERING_SHOT, CardIds.MONSTER_PACK_HUNT:
			if target != null and BattleCombatConditions.has_adjacent_ally(c, u, target):
				extra = 2
		CardIds.ENEMY_KRAKEN_STRANGLE:
			if target != null:
				for arm in BattleAttackCoverage.arms(c, u):
					if c.map_data.get_distance(arm.cell, target.cell) <= 1:
						extra = 3
						break
		CardIds.MONSTER_NIGHT_MEMBRANE:
			return Vector2i.ZERO
	var card := CardRegistry.get_card(id)
	if card == null or not card.is_attack_card():
		return Vector2i.ZERO
	if card.effect is EnemyBasicStrikeEffect:
		extra += card.effect.base_strike_bonus
	var profile := BattleDamagePreview.profile_for({"controller": c, "user": u, "card": card}, target as BattleUnitState)
	var value := DamageContext.scale_outgoing(profile.primary_base_damage + profile.primary_damage_bonus + extra, u, {"target": target as BattleUnitState})
	return Vector2i(value, secondary)


static func _weapon(u: BattleUnitState, target: BattleUnitState, extra: int, slot := "", first := true) -> int:
	var profile := u.build_strike_profile_object(slot)
	if first:
		extra += EnemyCurseRules.preview_strike_bonus(u, target)
	return DamageContext.scale_outgoing(profile.primary_base_damage + profile.primary_damage_bonus + extra, u, {"target": target})
