extends Resource
class_name CardEffect

# 普通效果完成后的停顿；触发调用在结算条目上覆盖为 0，不修改此资源。
@export_range(0.0, 5.0, 0.01) var resolution_time: float = 0.25
@export_enum("跟随武器:-1", "斩击:0", "打击:1", "突刺:2") var strike_motion: int = -1


## 用单位瞄准的范围技、附带走位的打击在实际命中时逐人检查闪避。
## 瞄准者可能离开弹道，单人闪避也不能取消整条攻击线或施放者的位移。
func resolves_hostility_per_target() -> bool:
	return false


func get_strike_motion() -> int:
	return strike_motion


# 仅负责入队的卡牌由子步骤负责停顿，避免支付／分发阶段重复等待。
func uses_queued_resolution_steps(_context: Dictionary = {}, _targets: Array = []) -> bool:
	return false

@export var effect_priority: int = 0
@export var trigger_priorities: Dictionary = {}
@export var uses_strike: bool = false

## 出牌已提交，主体及其派生效果均已结清。与单次打击命中无关。
func on_play_completed(_user: BattleUnitState) -> void:
	pass


func on_confirmed_kill(_controller: BattleController, _user: BattleUnitState, _target: BattleUnitState) -> void:
	pass


## 法术可借用当前武器面板，以独立的远程或投掷方式攻击。
func spell_mode(_context: Dictionary) -> int:
	return CardEnums.AttackMode.UNRESTRICTED


func weapon_bonus(_context: Dictionary) -> int:
	return 0


func can_play(_context: Dictionary = {}) -> bool:
	return true


func can_pay_play_cost(_context: Dictionary = {}) -> bool:
	return true


func grants_elemental_surface_protection(_owner: BattleUnitState) -> bool:
	return false


func grants_druid_extra_earth(_owner: BattleUnitState) -> bool:
	return false


func pay_play_cost(_context: Dictionary = {}) -> bool:
	return true


func get_valid_targets(_context: Dictionary = {}) -> Array:
	return []


## 区分可以点击的格与选择该格实际影响的范围。预览不得改变战斗状态。
func preview_charge(_context: Dictionary, _cell: Vector2i) -> Dictionary:
	return {}


func preview_affected_cells(_context: Dictionary, _cell: Vector2i) -> Array[Vector2i]:
	return []


## 返回每个受影响者在减伤前的伤害信息。只读，不投放元素，不消耗卡牌、潜行或增益。
func preview_area_hits(_context: Dictionary, _center: Vector2i) -> Array[DamageContext]:
	return []


## 范围内各目标的武器加值和倍率。预览和结算读取同一份规则。
func area_weapon_hits(_context: Dictionary, _cell: Vector2i) -> Dictionary:
	return {}


func provides_area_target_cells() -> bool:
	return false


func get_area_target_cells(_context: Dictionary = {}) -> Array[Vector2i]:
	return []


func provides_landing_target_cells() -> bool:
	return false


# 位移后打击的牌独立验证出发范围与落点射程；通用层仍检查目标权限。
func validates_target_geometry(_context: Dictionary = {}) -> bool:
	return false


# 双面牌的法术面不继承另一面的武器射程/远程视线修正。
func uses_weapon_target_geometry(_context: Dictionary = {}) -> bool:
	return uses_strike


func get_landing_target_cells(_context: Dictionary = {}, _targets: Array = []) -> Array[Vector2i]:
	return []


func get_target_type_for_mode(_context: Dictionary = {}, _play_mode: int = CardEnums.CardPlayMode.NORMAL, default_target_type: int = CardEnums.TargetType.NONE) -> int:
	return default_target_type


func modify_effective_range(_user, _equipment_slot: String, current_range: int) -> int:
	return current_range


func is_unit_target_allowed(context: Dictionary = {}, target: BattleUnitState = null) -> bool:
	var user: BattleUnitState = context.get("user") as BattleUnitState
	return user != null and target != null and target.faction != user.faction


func is_object_target_allowed(_context: Dictionary = {}, target: BattleObjectState = null) -> bool:
	return uses_strike and target != null and target.can_be_damaged()


func play_on_object(context: Dictionary = {}, target: BattleObjectState = null) -> void:
	var controller: BattleController = context.get("controller") as BattleController
	var user: BattleUnitState = context.get("user") as BattleUnitState
	var card: CardData = context.get("card") as CardData
	if not uses_strike or controller == null or user == null or card == null \
			or target == null or not target.can_be_damaged():
		return
	controller.perform_object_strike_with_modifier(
		user,
		target,
		card,
		0,
		card.card_name,
		str(context.get("equipment_slot", ""))
	)


func are_targets_valid(_context: Dictionary = {}, _targets: Array = [], _write_log: bool = true) -> bool:
	return true


func get_target_declaration(_context: Dictionary = {}, targets: Array = []) -> Array[BattleUnitState]:
	var result: Array[BattleUnitState] = []
	for target_value in targets:
		if target_value is BattleUnitState:
			result.append(target_value as BattleUnitState)
	return result


func play(_context: Dictionary = {}, _targets: Array = []) -> void:
	pass


func get_mana_production(_owner: BattleUnitState, _zone_card: CardData, _context: Dictionary = {}) -> int:
	return 1


func on_zone_owner_turn_start(_owner: BattleUnitState, _zone_card: CardData, _context: Dictionary = {}) -> void:
	pass


func on_zone_owner_card_ap_cost_paid(_owner: BattleUnitState, _zone_card: CardData, _played_card: CardData, _context: Dictionary = {}) -> void:
	pass


func on_zone_owner_after_card_played(_owner: BattleUnitState, _zone_card: CardData, _played_card: CardData, _context: Dictionary = {}) -> void:
	pass


func on_zone_owner_turn_end(_owner: BattleUnitState, _zone_card: CardData, _context: Dictionary = {}) -> void:
	pass


func on_zone_owner_card_drawn(_owner: BattleUnitState, _zone_card: CardData, _drawn_card: CardData, _context: Dictionary = {}) -> void:
	pass


func on_self_drawn(_owner: BattleUnitState, _card: CardData, _context: Dictionary = {}) -> void:
	pass


func on_zone_owner_card_discarded(_owner: BattleUnitState, _zone_card: CardData, _discarded_card: CardData, _context: Dictionary = {}) -> void:
	pass


func on_zone_owner_targeted(_owner: BattleUnitState, _zone_card: CardData, _context: Dictionary = {}) -> void:
	pass


func on_zone_card_entered_special_zone(_owner: BattleUnitState, _zone_card: CardData, _entered_card: CardData, _zone_name: String, _context: Dictionary = {}) -> void:
	pass


func on_zone_owner_after_damage_dealt(_owner: BattleUnitState, _zone_card: CardData, _context: Dictionary = {}) -> void:
	pass


func on_zone_owner_after_damage_taken(_owner: BattleUnitState, _zone_card: CardData, _context: Dictionary = {}) -> void:
	pass


func on_zone_owner_after_heal_given(_owner: BattleUnitState, _zone_card: CardData, _context: Dictionary = {}) -> void:
	pass


func on_zone_owner_after_heal_received(_owner: BattleUnitState, _zone_card: CardData, _context: Dictionary = {}) -> void:
	pass


func on_zone_owner_after_strike(_owner: BattleUnitState, _zone_card: CardData, _context: Dictionary = {}) -> void:
	pass


func on_zone_owner_mana_gained(_owner: BattleUnitState, _zone_card: CardData, _amount: int, _context: Dictionary = {}) -> void:
	pass


func on_zone_owner_equipment_switched(_owner: BattleUnitState, _zone_card: CardData, _switch_result: Dictionary, _context: Dictionary = {}) -> void:
	pass


func on_zone_owner_armor_changed(_owner: BattleUnitState, _zone_card: CardData, _previous: int, _current: int, _context: Dictionary = {}) -> void:
	pass


func get_zone_owner_damage_reduction(_owner: BattleUnitState, _zone_card: CardData, _context: Dictionary = {}) -> int:
	return 0


# Zone effects that modify weapon profiles use this query path.  The caller
# passes `strike` only while constructing a weapon-strike profile, so ordinary
# card damage never inherits a zone's strike-only bonus.
func get_zone_owner_damage_bonus(_owner: BattleUnitState, _zone_card: CardData, _context: Dictionary = {}) -> int:
	return 0


# Most zone cards intentionally stack.  Effects with a same-name nonstacking
# rule can return a stable key so the shared damage queries count them once.
func get_zone_effect_deduplication_key(_zone_card: CardData, _context: Dictionary = {}) -> String:
	return ""


## 借用武器范围的牌面不一定发动攻击。预览和护卫判定按当前牌面查询。
func performs_weapon_strike(_context: Dictionary = {}) -> bool:
	return uses_strike


func requires_weapon_choice(context: Dictionary = {}) -> bool:
	return performs_weapon_strike(context)


func requires_inventory_weapon_choice(_context: Dictionary = {}) -> bool:
	return false


func get_inventory_weapon_choices(_context: Dictionary = {}) -> Array[EquipmentData]:
	return []


func get_inventory_weapon_choice_prompt(_context: Dictionary = {}) -> String:
	return "选择要切换的武器"


func requires_draw_pile_choice(_context: Dictionary = {}) -> bool:
	return false


func requires_ordered_discard_choice(_context: Dictionary = {}) -> bool:
	return false


func requires_curse_choice(_context: Dictionary = {}) -> bool:
	return false


func get_curse_choice_options(_context: Dictionary = {}) -> Array[CurseInstance]:
	return []


func get_curse_choice_prompt(_context: Dictionary = {}) -> String:
	return "选择一张诅咒"


func requires_ranger_recipe_choice(_context: Dictionary = {}) -> bool:
	return false


func requires_card_choice(_context: Dictionary = {}) -> bool:
	return false


func get_card_choice_options(_context: Dictionary = {}) -> Array[Dictionary]:
	return []


func get_card_choice_prompt(_context: Dictionary = {}) -> String:
	return "选择卡牌效果"


# Preplay configuration is a generic, non-card-specific UI contract for cards
# that need several independent decisions before targets and payment are known.
func requires_preplay_configuration(_context: Dictionary = {}) -> bool:
	return false


func get_preplay_configuration(_context: Dictionary = {}) -> Dictionary:
	return {}


# Like preplay configuration, but evaluated only after the player has selected
# a live target.  This keeps target-dependent decisions out of the controller.
func requires_posttarget_configuration(_context: Dictionary = {}, _targets: Array = []) -> bool:
	return false


func get_posttarget_configuration(_context: Dictionary = {}, _targets: Array = []) -> Dictionary:
	return {}


func requires_preplay_cell(_context: Dictionary = {}) -> bool:
	return false


# A serializable choice is deliberately kept out of card text.  The UI stores
# `enemy_intent_choice` (enemy instance id, plan instance id, slot, fallback)
# and effects validate it again immediately before resolution.
func requires_enemy_intent_choice(_context: Dictionary = {}) -> bool:
	return false


func get_enemy_intent_choice_options(_context: Dictionary = {}) -> Array[Dictionary]:
	return []


func get_enemy_intent_choice_prompt(_context: Dictionary = {}) -> String:
	return "选择一个敌人意图"


func get_fixed_equipment_slot(_context: Dictionary = {}) -> String:
	return ""


func get_ranger_recipe_options(_context: Dictionary = {}) -> Array[Dictionary]:
	return []


func can_activate_from_discard(_context: Dictionary = {}) -> bool:
	return false


func get_discard_action_label(_context: Dictionary = {}) -> String:
	return ""


func activate_from_discard(_context: Dictionary = {}) -> bool:
	return false


func get_ordered_discard_choice_cards(_context: Dictionary = {}) -> Array[CardData]:
	return []


func get_ordered_discard_choice_max_count(_context: Dictionary = {}) -> int:
	return 0


func get_ordered_discard_choice_min_count(_context: Dictionary = {}) -> int:
	return 0


func get_ordered_discard_choice_prompt(_context: Dictionary = {}) -> String:
	return "选择弃牌堆牌"


func can_activate_from_exile(_context: Dictionary = {}) -> bool:
	return false


func get_exile_action_label(_context: Dictionary = {}) -> String:
	return ""


func activate_from_exile(_context: Dictionary = {}) -> void:
	pass


func can_activate_from_enchant(_context: Dictionary = {}) -> bool:
	return false


func get_enchant_action_label(_context: Dictionary = {}) -> String:
	return ""


func activate_from_enchant(_context: Dictionary = {}) -> void:
	pass


## 普通／余势模式明确声明终势资格；卡面文本不参与逻辑判断。
## 当面效果是否会从已存在的架势获益。只进入架势的牌不高亮。
func benefits_from_stance(context: Dictionary) -> bool:
	return has_finisher(context)


func has_finisher(_context: Dictionary = {}) -> bool:
	return false


## 带模式的查询用于UI、AI和执行共用，旧效果无需重复实现默认行为。
func requires_landing_choice(_context: Dictionary = {}) -> bool:
	return provides_landing_target_cells()

func effective_range_for_context(user, equipment_slot: String, current_range: int, _context: Dictionary = {}) -> int:
	return modify_effective_range(user, equipment_slot, current_range)
