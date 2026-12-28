extends CardEffect
class_name OrdinaryCurseEffect

## 玩家和受咒敌人共用业。此处只处理目标、代价与单次效果，牌去向与施咒次数由各自行动来源负责。
@export var curse_id := ""


func life_cost() -> int:
	if curse_id == "blood":
		return 5
	return 3 if curse_id in BattleMiracleRules.IDS else 0


func can_pay_play_cost(context: Dictionary = {}) -> bool:
	var user := context.get("user") as BattleUnitState
	return user != null and user.get_current_health() > life_cost()


func pay_play_cost(context: Dictionary = {}) -> bool:
	var cost := life_cost()
	if not can_pay_play_cost(context):
		return false
	if cost == 0:
		return true
	return context.controller.lose_life(context.user, context.user, cost, context.card.card_name, {"curse_source": true}) == cost


func is_object_target_allowed(_context: Dictionary = {}, _target: BattleObjectState = null) -> bool:
	return false


func is_unit_target_allowed(context: Dictionary = {}, target: BattleUnitState = null) -> bool:
	return target != null and target.is_deployed and super.is_unit_target_allowed(context, target)


func provides_area_target_cells() -> bool:
	return curse_id in ["drowning", "judgment", "ascension"]


func get_area_target_cells(context: Dictionary = {}) -> Array[Vector2i]:
	var c := context.controller as BattleController
	var origin: Vector2i = context.get("targeting_origin", context.user.cell)
	if curse_id == "ascension":
		var cells: Array[Vector2i] = []
		for cell in BattleHexGrid.neighbors(origin):
			if c.map_data.is_valid_cell(cell):
				cells.append(cell)
		return cells
	return c.map_data.get_cells_in_range(origin, context.card.card_range)


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log := true) -> bool:
	if not provides_area_target_cells():
		return true
	if targets.size() != 1 or not targets[0] is Vector2i:
		return false
	var c := context.controller as BattleController
	var cell: Vector2i = targets[0]
	var distance := c.map_data.get_distance(context.get("targeting_origin", context.user.cell), cell)
	return c.map_data.is_valid_cell(cell) and (distance == 1 if curse_id == "ascension" else distance <= context.card.card_range)


func preview_charge(context: Dictionary, cell: Vector2i) -> Dictionary:
	if curse_id != "ascension":
		return {}
	var u := context.user as BattleUnitState
	return BattleHexCharge.trace(context.controller, u, BattleHexGrid.direction_index(u.cell, cell), 6, u.cell, BattleMiracleRules._wing_options())


func preview_affected_cells(context: Dictionary, cell: Vector2i) -> Array[Vector2i]:
	return affected_cells(context.controller, context.user.cell, cell, context.user)


func affected_cells(c: BattleController, origin: Vector2i, center: Vector2i, user: BattleUnitState) -> Array[Vector2i]:
	if curse_id == "drowning":
		return c.map_data.get_cells_in_range(center, 2)
	return BattleMiracleRules.area(c, curse_id, origin, center, user)


func get_target_declaration(context: Dictionary = {}, targets: Array = []) -> Array[BattleUnitState]:
	var u := context.user as BattleUnitState
	if curse_id in ["blood", "drowning"] or curse_id in BattleMiracleRules.IDS:
		var center: Vector2i = targets[0] if not targets.is_empty() else u.cell
		return BattleHexLines.opponents(context.controller, u, affected_cells(context.controller, u.cell, center, u))
	return super.get_target_declaration(context, targets)


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var card := context.card as CardData
	var origin: Vector2i = context.get("spell_origin", u.cell)
	var center: Vector2i = targets[0] if not targets.is_empty() and targets[0] is Vector2i else origin
	var t := targets[0] as BattleUnitState if not targets.is_empty() and targets[0] is BattleUnitState else null
	var metadata := DamageContext.fixed_metadata({"source_card": card, "curse_source": true})
	match curse_id:
		"blood":
			var lost := 0
			for victim in BattleHexLines.opponents(c, u, c.map_data.get_cells_in_range(origin, 3)):
				lost += c.apply_damage(u, victim, 12, card.card_name, metadata)
			if lost > 0:
				c.heal_unit(u, u, lost, card.card_name)
		"cripple":
			c.apply_damage(u, t, 10, card.card_name, metadata)
			c.enqueue_effect(func():
				if t.is_alive() and not c.is_hostile_action_cancelled(u, t):
					c.force_move_toward(t, origin, 3, u), [], 0, "跛行牵引", context)
			c.enqueue_effect(func():
				if t.is_alive() and not c.is_hostile_action_cancelled(u, t):
					RangerRootedStatus.apply(c, t), [], 0, "跛行定身", context)
		"possession":
			if not c.should_cancel_hostile_effect(u, t, card.card_name, card):
				_possess(c, t, card)
		"unrest":
			var health := u.get_current_health()
			var loss := mini(health - 1, floori(health * 0.5))
			c.lose_life(u, u, loss, card.card_name, {"curse_source": true})
			var tenacity := TenacityStatus.new()
			tenacity.stacks = 2
			u.add_status(tenacity)
		"drowning":
			var cells := affected_cells(c, origin, center, u)
			for victim in BattleHexLines.opponents(c, u, cells):
				if not c.should_cancel_hostile_effect(u, victim, card.card_name, card):
					var stun := StunStatus.new()
					stun.stacks = 2
					victim.add_status(stun)
			for cell in cells:
				c.enqueue_effect(c.apply_base_surface_element.bind(cell, BattleSurfaceState.Element.WATER), [], 0, "溺亡施水", context)
		"isolation":
			var damage := 18
			for ally in c.units:
				if ally != t and ally.is_alive() and ally.is_deployed and ally.faction == t.faction and t.cell_distance_to(ally) <= 2:
					damage = 8
					break
			c.apply_damage(u, t, damage, card.card_name, metadata)
		"scale":
			u.gain_armor(15, context)
			u.add_status(ScaleWardStatus.new())
		_:
			BattleMiracleRules.cast(context, curse_id, origin, center)


## 只有被凭依者当下能够打击的同伴参与距离比较；不可达时改为自伤。
func _possess(c: BattleController, t: BattleUnitState, card: CardData) -> void:
	var closest: BattleUnitState
	var profile := t.build_strike_profile_object()
	for ally in c.units:
		if ally == t or ally.faction != t.faction or not ally.is_deployed or not ally.is_alive():
			continue
		if t.cell_distance_to(ally) > c.get_effective_attack_range_at_cell(t, ally.cell, "", ally):
			continue
		if profile.primary_range_type == EquipmentData.WeaponRangeType.RANGED and not c.targeting.has_line_of_sight_between_units(t, ally):
			continue
		if closest == null or t.cell_distance_to(ally) < t.cell_distance_to(closest):
			closest = ally
	if closest != null and t.can_use_attack_mode("", {"controller": c, "target": closest}):
		c.perform_strike_with_modifier(t, closest, card, 6, "凭依之业")
	else:
		c.apply_damage(t, t, t.get_attack() + 6, "凭依反噬", {"source_card": card, "curse_source": true})
