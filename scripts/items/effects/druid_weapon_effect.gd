extends EquipmentEffect
class_name DruidWeaponEffect

enum WeaponKind {
	BRUTE_BEAR,
	WIND_CHEETAH,
	RISE_EAGLE,
	LANTERN_FIRE,
	CHAOS_VIPER,
	DRAGON,
	STAR_FIREFLY,
	KALEIDOSCOPE,
	DOUBLE_SLIME,
}

@export var weapon_kind: WeaponKind = WeaponKind.BRUTE_BEAR

## 武器资源只描述规则。每次战斗的次数、投影、柴和换形记录都属于具体装备。
const AGE := "age"


func _own_turn(u: BattleUnitState) -> bool:
	return u.battle_controller != null and u.battle_controller.current_unit == u and u.is_alive()


func modify_attribute(u: BattleUnitState, _root: EquipmentData, _component: EquipmentData, r: EquipmentRuntimeState, attribute: String, current_value: int, ctx: Dictionary = {}) -> int:
	return current_value + int(attribute == "agility" and weapon_kind == WeaponKind.WIND_CHEETAH and not u.druid_transformed)


func grants_flying(u: BattleUnitState, _root: EquipmentData, _component: EquipmentData, r: EquipmentRuntimeState, ctx: Dictionary = {}) -> bool:
	return u.druid_transformed and weapon_kind in [WeaponKind.RISE_EAGLE, WeaponKind.LANTERN_FIRE, WeaponKind.DRAGON]


func modify_attack_range(u: BattleUnitState, _root: EquipmentData, _component: EquipmentData, r: EquipmentRuntimeState, current_range: int, ctx: Dictionary = {}) -> int:
	if weapon_kind == WeaponKind.RISE_EAGLE and u.druid_transformed:
		return current_range + mini(2, u.mana_zone.size())
	return current_range


func get_damage_reduction(u: BattleUnitState, _root: EquipmentData, _component: EquipmentData, r: EquipmentRuntimeState, ctx: Dictionary = {}) -> int:
	return DruidLantern.fuel(r).size() if weapon_kind == WeaponKind.LANTERN_FIRE and u.druid_transformed else 0


func modify_strike_profile(u: BattleUnitState, _root: EquipmentData, _component: EquipmentData, r: EquipmentRuntimeState, profile: StrikeProfile, ctx: Dictionary = {}) -> void:
	if not u.druid_transformed or profile == null or profile.primary_equipment == null:
		return
	match weapon_kind:
		WeaponKind.BRUTE_BEAR:
			if ctx.has("bear_bonus"):
				profile.primary_damage_bonus += int(ctx.bear_bonus)
			elif _own_turn(u) and r.get_counter("bear", -1) != u.turn_serial:
				profile.primary_damage_bonus += mini(4, u.get_armor_stacks())
		WeaponKind.LANTERN_FIRE:
			profile.primary_damage_bonus += DruidLantern.fuel(r).size()
		WeaponKind.DRAGON:
			profile.primary_base_damage += r.get_counter(AGE)
		WeaponKind.RISE_EAGLE:
			profile.primary_range += mini(2, u.mana_zone.size())


func reserve_strike(u: BattleUnitState, _root: EquipmentData, _component: EquipmentData, r: EquipmentRuntimeState, ctx: Dictionary = {}) -> void:
	if not u.druid_transformed:
		return
	# 预览不占次数。实际打击锁定加值，避免同一行动的第二次打击再次享受。
	if weapon_kind == WeaponKind.BRUTE_BEAR and _own_turn(u) and r.get_counter("bear", -1) != u.turn_serial:
		ctx["bear_bonus"] = mini(4, u.get_armor_stacks())
		r.set_counter("bear", u.turn_serial)
	if weapon_kind == WeaponKind.DOUBLE_SLIME:
		DruidGuardian.register_heal(u, ctx)


func on_battle_started(u: BattleUnitState, _root: EquipmentData, _component: EquipmentData, r: EquipmentRuntimeState, ctx: Dictionary = {}) -> void:
	if weapon_kind == WeaponKind.DOUBLE_SLIME:
		DruidGuardian.deploy(u, r)

func on_mana_card_entered(u: BattleUnitState, _root: EquipmentData, _component: EquipmentData, r: EquipmentRuntimeState, _card: CardData, ctx: Dictionary = {}) -> void:
	# 准备变形的后续步骤可能已切换武器牌面，奖励按入区时形态判定。
	if ctx.get("entry_transformed", u.druid_transformed):
		return
	if weapon_kind == WeaponKind.BRUTE_BEAR and _own_turn(u) and r.get_counter("armor", -1) != u.turn_serial:
		r.set_counter("armor", u.turn_serial)
		u.gain_armor(2, ctx)
	if weapon_kind == WeaponKind.STAR_FIREFLY:
		DruidFirefly.place(r, ctx.entry_cell)


func on_draw_phase_completed(u: BattleUnitState, _root: EquipmentData, _component: EquipmentData, _r: EquipmentRuntimeState, cards: Array[CardData], _ctx: Dictionary = {}) -> void:
	if weapon_kind == WeaponKind.STAR_FIREFLY and not u.druid_transformed and _own_turn(u):
		DruidFirefly.draw_choice(u, cards)


func on_movement_completed(u: BattleUnitState, _root: EquipmentData, _component: EquipmentData, r: EquipmentRuntimeState, ctx: Dictionary = {}) -> void:
	if weapon_kind != WeaponKind.WIND_CHEETAH or u.druid_transformed or not _own_turn(u):
		return
	if not ctx.get("forced", false) and ctx.get("movement_kind") != &"transfer" and u.voluntary_steps >= 2 and r.get_counter("draw", -1) != u.turn_serial:
		r.set_counter("draw", u.turn_serial)
		u.draw_cards(1, u.battle_controller.rng, {"controller":u.battle_controller, "reason":"wind"})


func on_after_strike(u: BattleUnitState, _root: EquipmentData, _component: EquipmentData, r: EquipmentRuntimeState, ctx: Dictionary = {}) -> void:
	if not u.druid_transformed or not u.is_alive():
		return
	var target := ctx.get("target") as BattleUnitState
	var c := u.battle_controller
	match weapon_kind:
		WeaponKind.WIND_CHEETAH:
			if _own_turn(u) and u.voluntary_steps >= 2 and r.get_counter("chase", -1) != u.turn_serial and target != null:
				var strike := c.druid_battle_rules.get_automatic_strike(u, target)
				if not strike.is_empty():
					r.set_counter("chase", u.turn_serial)
					c.perform_strike_with_options(u, target, null, 0, 1.0, "猎豹追击", strike.equipment_slot, {"equipment_automatic":true})
		WeaponKind.DRAGON:
			if target != null and target.is_alive():
				c.force_move_away(target, u.cell, 1, u)
		WeaponKind.STAR_FIREFLY:
			DruidFirefly.volley(u, r, target)

func on_attacked(u: BattleUnitState, _root: EquipmentData, _component: EquipmentData, r: EquipmentRuntimeState, ctx: Dictionary = {}) -> void:
	if weapon_kind == WeaponKind.LANTERN_FIRE:
		DruidLantern.counter(u, r, ctx)


func on_mana_paid(u: BattleUnitState, _root: EquipmentData, _component: EquipmentData, r: EquipmentRuntimeState, _amount: int, ctx: Dictionary = {}) -> void:
	if weapon_kind == WeaponKind.DRAGON and not u.druid_transformed:
		r.add_counter(AGE, _amount, 5)


func on_druid_form_changed(u: BattleUnitState, _root: EquipmentData, _component: EquipmentData, r: EquipmentRuntimeState, was_transformed: bool, is_transformed: bool, ctx: Dictionary = {}) -> void:
	match weapon_kind:
		WeaponKind.DRAGON:
			if is_transformed:
				u.gain_armor(r.get_counter(AGE), ctx)
			else:
				r.set_counter(AGE, 0)
		WeaponKind.KALEIDOSCOPE:
			DruidRefraction.changed(u, r, is_transformed, ctx)
		WeaponKind.DOUBLE_SLIME:
			DruidGuardian.exchange(u, r)


func on_after_card_played(u: BattleUnitState, _root: EquipmentData, _component: EquipmentData, r: EquipmentRuntimeState, card: CardData, ctx: Dictionary = {}) -> void:
	if weapon_kind == WeaponKind.KALEIDOSCOPE:
		DruidRefraction.complete(u, r, card)


func get_activated_actions(u: BattleUnitState, _root: EquipmentData, _component: EquipmentData, r: EquipmentRuntimeState, ctx: Dictionary = {}) -> Array[Dictionary]:
	var actions: Array[Dictionary] = []
	if u.druid_transformed or not _own_turn(u):
		return actions
	var ready := r.get_counter("activated", -1) != u.turn_serial
	match weapon_kind:
		WeaponKind.RISE_EAGLE:
			actions.append(_action("updraft", "升流", ready and not u.hand.is_empty()))
		WeaponKind.LANTERN_FIRE:
			actions.append(_action("fuel", "添柴", ready and DruidLantern.fuel(r).size() < 3 and u.hand.any(DruidLantern.accepts)))
		WeaponKind.STAR_FIREFLY:
			var points := DruidFirefly.positions(r)
			for i in points.size():
				var cell: Vector2i = points[i]
				var free := u.can_start_voluntary_movement() and u.cell != cell and BattlePathfinder.can_land(u.battle_controller, u, cell)
				actions.append(_action("exchange_%d" % i, "换位", ready and free).merged({"destination":cell}))
		WeaponKind.DOUBLE_SLIME:
			actions = DruidGuardian.actions(u, r, ready)
	return actions


func activate(u: BattleUnitState, _root: EquipmentData, _component: EquipmentData, r: EquipmentRuntimeState, ctx: Dictionary = {}) -> bool:
	var id := str(ctx.equipment_action_id)
	var c := u.battle_controller
	if u.druid_transformed or not _own_turn(u) or r.get_counter("activated", -1) == u.turn_serial:
		return false
	if id in ["updraft", "fuel"]:
		var source := CardData.new()
		source.card_name = "升流" if id == "updraft" else "添柴"
		var filter := Callable() if id == "updraft" else DruidLantern.accepts
		return c.resolution_runner.request_zone_card_choice(u, source, PackedStringArray(["hand"]), 0, 1,
			source.card_name + " · 选择1张手牌，取消不占用次数", _chosen.bind(u, r, id, ctx), filter, true)
	if id.begins_with("exchange_") and DruidFirefly.exchange(u, r, int(id.trim_prefix("exchange_"))):
		r.set_counter("activated", u.turn_serial)
		return true
	if id.begins_with("seep"):
		return DruidGuardian.seep(u, r, id)
	return false

func _chosen(selected: Array[CardData], u: BattleUnitState, r: EquipmentRuntimeState, id: String, ctx: Dictionary) -> void:
	if selected.is_empty() or not _own_turn(u) or u.druid_transformed or r.get_counter("activated", -1) == u.turn_serial:
		return
	var ok := u.move_hand_card_to_mana(selected[0], ctx) if id == "updraft" else DruidLantern.store(u, r, selected[0], ctx)
	if ok:
		r.set_counter("activated", u.turn_serial)


func get_runtime_summary(u: BattleUnitState, _root: EquipmentData, _component: EquipmentData, r: EquipmentRuntimeState, ctx: Dictionary = {}) -> String:
	match weapon_kind:
		WeaponKind.DRAGON:
			return "岁月 %d/5" % r.get_counter(AGE)
		WeaponKind.LANTERN_FIRE:
			var names := PackedStringArray()
			for card in DruidLantern.fuel(r):
				names.append(card.card_name)
			return "能量 %d/3  %s" % [names.size(), " → ".join(names)]
		WeaponKind.STAR_FIREFLY:
			return "投影 %d/3" % DruidFirefly.positions(r).size()
		WeaponKind.WIND_CHEETAH:
			return "本回合已移动 %d 格" % u.voluntary_steps
	return ""


func _action(id: String, label: String, enabled: bool) -> Dictionary:
	return {"action_id": id, "label": label, "enabled": enabled}
