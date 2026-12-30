extends Control
class_name BattleBottomHud

signal card_pressed(card: CardData)
signal card_inspected(card: CardData)
signal card_hovered(card: CardData)
signal card_unhovered(card: CardData)
signal move_pressed
signal end_turn_pressed
signal mana_pressed
signal deck_pressed
signal discard_pressed
signal curse_pressed
signal enchant_pressed
signal equipment_pressed
signal class_action_pressed(action_id: StringName, unit: BattleUnitState)

const HAND_CARD := preload("res://scripts/battle/ui/battle_hand_card.gd")
const BattleSurfaceState = preload("res://scripts/battle/battle_surface_state.gd")
const AP_BEADS := preload("res://assets/art/ui/battle_hud/ap_beads.png")
const AP_SLOT_LIMIT := 8
const ALLY_ACCENT := Color(0.22, 0.84, 0.49, 1.0)
const EQUIPMENT_ACCENT := Color(0.94, 0.65, 0.22, 1.0)

var bound_unit: BattleUnitState
var bound_controller: BattleController
var _ap_textures: Array[AtlasTexture] = []
var _compact_mode := false
@onready var class_seal := preload("res://scripts/battle/ui/battle_class_seal.gd").new()

@onready var portrait_rect: TextureRect = %PortraitRect
@onready var name_label: Label = %BoundUnitLabel
@onready var health_bar: ProgressBar = %HealthBar
@onready var health_label: Label = %HealthLabel
@onready var armor_label: Label = %ArmorLabel
@onready var ap_label: Label = %APLabel
@onready var ap_orb_layer: Control = %APOrbLayer
@onready var movement_card: MovementActionCard = %MovementActionCard
@onready var attributes_label: Label = %AttributesLabel
@onready var status_region: Control = %StatusRegion
@onready var character_resource_label: Label = %CharacterResourceLabel
@onready var status_label: Label = %StatusLabel
@onready var resource_action_list: HBoxContainer = %ResourceActionList
@onready var equipment_label: Label = %EquipmentLabel
@onready var enchant_label: Label = %EnchantLabel
@onready var curse_label: Label = %CurseLabel
@onready var hand_scroll: ScrollContainer = %HandFrame
@onready var hand_list: HBoxContainer = %HandList
@onready var end_turn_button: Button = %HudEndTurnButton
@onready var equipment_button: Button = %EquipmentButton
@onready var enchant_button: Button = %EnchantButton
@onready var curse_button: Button = %HudCurseButton
@onready var deck_button: Button = %HudDeckButton
@onready var discard_button: Button = %HudDiscardButton


func _draw() -> void:
	if not is_node_ready(): return
	# 地图、纸牌和角色资料共用深青底，线条跟随实际列宽。
	var gold := BattleMapMarks.GOLD
	var center: Vector2 = %StatusRow.get_global_rect().position - global_position
	var right: float = center.x + %StatusRow.size.x
	for x in [center.x - 4, right + 4]:
		draw_line(Vector2(x, 10), Vector2(x, size.y - 10), Color(gold, 0.66))
		for y in [14.0, size.y - 14]:
			var p := Vector2(x, y)
			draw_colored_polygon([p+Vector2.UP*6,p+Vector2.RIGHT*3,p+Vector2.DOWN*6,p+Vector2.LEFT*3], gold)
	var y: float = center.y + %StatusRow.size.y + 1
	draw_line(Vector2(center.x, y), Vector2(right, y), Color(gold, 0.56))
	var mount := $Columns/Dossier/VitalsRegion/PortraitMount as Panel
	var portrait := Rect2(mount.global_position - global_position, mount.size)
	BattleMapMarks.plaque(self, portrait)
	var corner := Vector2(11, 11)
	for point in [portrait.position, portrait.end]:
		draw_line(point, point + Vector2(corner.x, 0), gold, 2)
		draw_line(point, point + Vector2(0, corner.y), gold, 2)
		corner = -corner


func _ready() -> void:
	portrait_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	%StatusRow.item_rect_changed.connect(queue_redraw)
	$Columns/Dossier/VitalsRegion/PortraitMount.item_rect_changed.connect(queue_redraw)
	health_label.add_theme_color_override("font_outline_color", Color("3a1a17"))
	for label in [health_label, armor_label, ap_label]:
		label.add_theme_font_override("font", MenuTheme.numbers())
	health_label.add_theme_constant_override("outline_size", 3)
	end_turn_button.add_theme_font_override("font", MenuTheme.titles())
	character_resource_label.add_child(class_seal)
	class_seal.mana_requested.connect(func() -> void: mana_pressed.emit())
	movement_card.move_requested.connect(func() -> void: move_pressed.emit())
	_build_ap_slots()
	end_turn_button.pressed.connect(func() -> void: end_turn_pressed.emit())
	deck_button.pressed.connect(func() -> void: deck_pressed.emit())
	discard_button.pressed.connect(func() -> void: discard_pressed.emit())
	curse_button.pressed.connect(func() -> void: curse_pressed.emit())
	enchant_button.pressed.connect(func() -> void: enchant_pressed.emit())
	equipment_button.pressed.connect(func() -> void: equipment_pressed.emit())


func bind_unit(unit: BattleUnitState, controller: BattleController, interactive: bool) -> void:
	if bound_unit != unit:
		hand_scroll.scroll_horizontal = 0
	bound_unit = unit
	bound_controller = controller
	%EnemyTurn.display(controller, unit)
	var show_hand: bool = not %DeploymentStrip.visible and not %EnemyTurn.visible
	%HandRow.visible = show_hand
	%Piles.visible = show_hand
	end_turn_button.visible = show_hand
	if unit == null:
		name_label.text = "等待行动单位"
		health_label.text = "生命 —"
		armor_label.text = "—"
		armor_label.tooltip_text = ""
		health_bar.max_value = 1.0
		health_bar.value = 0.0
		ap_label.text = "AP"
		portrait_rect.texture = null
		character_resource_label.text = "无角色资源"
		attributes_label.text = "力 —    敏 —    智 —"
		status_label.text = "无"
		status_region.tooltip_text = ""
		character_resource_label.tooltip_text = ""
		class_seal.display(null, character_resource_label)
		deck_button.call("set_pile", "牌库", 0, ALLY_ACCENT)
		discard_button.call("set_pile", "弃牌", 0, EQUIPMENT_ACCENT)
		equipment_label.text = "未选择装备"
		enchant_label.text = "无"
		curse_label.text = "无"
		_refresh_ap_orbs(0, 0)
		_refresh_class_actions(null, controller, false)
		_set_interactive(false)
		return

	name_label.text = unit.get_display_name()
	var max_health := maxi(1, unit.get_max_health())
	health_bar.max_value = float(max_health)
	health_bar.value = float(clampi(unit.get_current_health(), 0, max_health))
	health_label.text = "%d/%d" % [unit.get_current_health(), max_health]
	armor_label.text = "%d/%d" % [unit.get_armor_stacks(), unit.get_armor_limit()]
	armor_label.tooltip_text = "护甲 %s。超出上限的护甲在自身回合最开始时失去。" % armor_label.text
	armor_label.modulate = Color("ffbc67") if unit.get_armor_stacks() > unit.get_armor_limit() else Color.WHITE
	var max_ap := unit.get_max_ap(controller.config) if controller != null else 0
	ap_label.text = "AP"
	_refresh_ap_orbs(max_ap if controller != null and controller.phase == BattleController.Phase.DEPLOYMENT else unit.current_ap, max_ap)
	portrait_rect.texture = BattleTheme.portrait_crop(UnitPortraitToken.portrait_for(unit))
	character_resource_label.text = %EnemyTurn.threat.headline if %EnemyTurn.visible else _build_resource_summary(unit)
	character_resource_label.tooltip_text = character_resource_label.text
	if unit.is_druid():
		character_resource_label.tooltip_text += "\n" + DruidTurnRules.summary(unit)
	class_seal.display(unit, character_resource_label)
	attributes_label.text = "力量  %d      敏捷  %d      智力  %d" % [unit.get_strength(), unit.get_agility(), unit.get_intelligence()]
	var effects := PackedStringArray()
	for effect in unit.statuses:
		if effect is StunStatus:
			effects.append("眩晕 " + StunStatus.progress(unit))
		elif effect != null and effect.stacks > 0 and not effect.display_name.is_empty():
			effects.append("%s ×%d" % [effect.display_name, effect.stacks])
	status_label.text = _entry_summary(effects)
	status_region.tooltip_text = "、".join(effects)
	_refresh_class_actions(unit, controller, interactive)
	equipment_label.text = _build_equipment_summary(unit)
	equipment_button.tooltip_text = equipment_label.text
	enchant_label.text = _build_zone_summary(unit.enchant_zone)
	curse_label.text = _build_zone_summary(unit.curse_zone)
	if unit.is_warlock_adventurer():
		curse_label.text += "\n咒波 %d" % unit.curse_wave
	_set_interactive(interactive)
	deck_button.call("set_pile", "牌库", unit.draw_pile.size(), ALLY_ACCENT)
	discard_button.call("set_pile", "弃牌", unit.discard_pile.size(), EQUIPMENT_ACCENT)


func bind_hand(cards: Array[CardData], costs: Array[int], interactive: bool, selected_card: CardData = null) -> void:
	# 以具体的战斗牌实例保留焦点与动作。相同定义的多张牌各自拥有一个槽。
	var available := hand_list.get_children()
	var displayed := 0
	for index in range(cards.size()):
		var card := cards[index]
		if card == null:
			continue
		var slot: BattleHandCard
		for child in available:
			if child is BattleHandCard and child.owner_unit == bound_unit and child.card == card:
				slot = child
				break
		if slot == null:
			slot = _create_card_button()
			hand_list.add_child(slot)
		else:
			available.erase(slot)
		if slot.get_index() != displayed:
			hand_list.move_child(slot, displayed)
		var context := {"user": bound_unit, "controller": bound_controller,
			"interactive": interactive, "selected": card == selected_card,
			"effective_ap_cost": costs[index] if index < costs.size() else card.ap_cost}
		var playable := interactive and bound_controller != null and bound_controller.can_play_card_with_mode(bound_unit, card, CardEnums.CardPlayMode.NORMAL)
		context["unavailable_reason"] = "当前条件不满足，无法打出" if interactive else "当前不能行动"
		if interactive and not playable and card.is_movement_blocked_for(bound_unit):
			context["unavailable_reason"] = "定身期间无法使用此牌"
		slot.bind_card(card, context, playable)
		displayed += 1
	for removed in available:
		if removed is BattleHandCard:
			removed.departing.emit()
		hand_list.remove_child(removed)
		removed.queue_free()
	if displayed == 0 and %HandRow.visible:
		var empty_label := Label.new()
		empty_label.custom_minimum_size = Vector2(220.0, 86.0)
		empty_label.text = "手牌已用完" if bound_unit != null and bound_unit.faction == BattleUnitState.Faction.PLAYER else "等待行动"
		empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		hand_list.add_child(empty_label)


func set_compact(compact: bool) -> void:
	_compact_mode = compact


func set_equipment_actions(action_count: int, direct_label: String = "", direct_enabled: bool = true) -> void:
	var summary := _build_equipment_summary(bound_unit) if bound_unit != null else "未选择装备"
	var tooltip := PackedStringArray([summary])
	if bound_unit != null and bound_unit.character_state != null:
		tooltip.append(bound_unit.character_state.get_off_hand_label())
		var runtime := bound_unit.get_equipment_runtime_summary({"controller": bound_controller, "unit": bound_unit})
		if not runtime.is_empty():
			tooltip.append(runtime)
	equipment_label.text = summary
	equipment_button.disabled = bound_unit == null
	if bound_unit != null and bound_unit.get_character_class() == CardEnums.CardClass.WARRIOR:
		tooltip.append("查看当前、备战武器与装备动作")
	elif action_count == 0:
		tooltip.append("查看当前装备详情")
	elif action_count == 1:
		equipment_label.text += "\n" + direct_label
		tooltip.append("直接执行：" + direct_label)
		equipment_button.disabled = not direct_enabled
	else:
		var action_hint := "展开 %d 项动作" % action_count
		equipment_label.text += "\n" + action_hint
		tooltip.append(action_hint)
	equipment_button.tooltip_text = "\n".join(tooltip)


func get_bound_unit() -> BattleUnitState:
	return bound_unit


func get_class_action_count() -> int:
	return resource_action_list.get_child_count()


func _create_card_button() -> BattleHandCard:
	var button := HAND_CARD.new()
	button.play_requested.connect(func(card: CardData) -> void: card_pressed.emit(card))
	button.inspect_requested.connect(func(card: CardData) -> void: card_inspected.emit(card))
	button.preview_requested.connect(func() -> void: card_hovered.emit(button.card))
	button.preview_ended.connect(func() -> void: card_unhovered.emit(button.card))
	button.focus_entered.connect(func() -> void: card_hovered.emit(button.card))
	button.focus_exited.connect(func() -> void: card_unhovered.emit(button.card))
	return button


func _build_ap_slots() -> void:
	ap_orb_layer.draw.connect(func() -> void:
		var end := Vector2((AP_SLOT_LIMIT - 1) * 16 + 8, 9)
		ap_orb_layer.draw_line(Vector2(8, 9), end, Color("705536"), 2)
		ap_orb_layer.draw_line(Vector2(8, 10), end + Vector2.DOWN, Color("c9a96f"), 1)
	)
	for index in range(3):
		var bead := AtlasTexture.new()
		bead.atlas = AP_BEADS
		bead.region = Rect2(index * 32, 0, 32, 32)
		bead.filter_clip = true
		_ap_textures.append(bead)
	for index in range(AP_SLOT_LIMIT):
		var slot := TextureRect.new()
		slot.position = Vector2(index * 16, 1)
		slot.size = Vector2(15, 15)
		slot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ap_orb_layer.add_child(slot)


func _refresh_ap_orbs(current_ap: int, max_ap: int) -> void:
	ap_label.tooltip_text = "行动点 %d / %d" % [current_ap, max_ap]
	for index in range(AP_SLOT_LIMIT):
		var state := 0 if index < current_ap else (1 if index < max_ap else 2)
		var slot := ap_orb_layer.get_child(index) as TextureRect
		slot.texture = _ap_textures[state]
		slot.self_modulate.a = 0.5 if state == 2 else 1.0
		slot.set_meta("ap_state", ["filled", "empty", "locked"][state])


func _set_interactive(interactive: bool) -> void:
	end_turn_button.disabled = not interactive
	deck_button.disabled = not interactive
	discard_button.disabled = not interactive
	curse_button.disabled = bound_unit == null
	enchant_button.disabled = bound_unit == null
	equipment_button.disabled = bound_unit == null


func _refresh_class_actions(unit: BattleUnitState, controller: BattleController, interactive: bool) -> void:
	_clear_children(resource_action_list)
	if unit == null or controller == null:
		return
	if unit.character_state != null:
		for slot in range(unit.character_state.consumable_slots.size()):
			var item := unit.character_state.consumable_slots[slot]
			if item != null:
				_add_class_action(StringName("consumable_%d" % slot), item.get_display_name(), item.description, unit, interactive and ConsumableBattleService.can_use(controller, unit, slot))
	for key in TalentCatalog.TACTICS:
		if BattleTalentRules.has(unit, key):
			var details: Dictionary = TalentCatalog.DETAILS[key]
			var enabled := interactive and BattleTactics.ready(controller, unit, key)
			if enabled and key != "taunt":
				enabled = not BattleTactics.targets(controller, unit, key).is_empty()
			_add_class_action(StringName(key), details.name + " 1", details.effect, unit, enabled)
	if BattleTalentRules.has(unit, "endless_hunt"):
		var hp := floori(unit.get_current_health() / 2.0)
		_add_class_action(&"endless_hunt", "无尽狩猎", "失去 %d 生命，回合结束后获得一个完整回合。每轮一次。" % hp, unit, interactive and RangerTalentRules.can_hunt(controller, unit))
	if interactive and controller.can_use_druid_prepare_transform(unit):
		_add_class_action(
			&"druid_transform",
			"变形" if _compact_mode else "准备变形",
			"选择一张手牌逆置置入法力区，然后进入变形状态。",
			unit,
			true
		)
	elif interactive and controller.can_use_druid_prepare_untransform(unit):
		_add_class_action(
			&"druid_untransform",
			"复原" if _compact_mode else "准备复原",
			"支付 1 点法力解除变形状态。",
			unit,
			true
		)


func _add_class_action(
		action_id: StringName,
		label: String,
		tooltip: String,
		unit: BattleUnitState,
		enabled: bool
) -> void:
	var button := Button.new()
	button.custom_minimum_size = Vector2(0.0, 23.0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.text = label
	button.clip_text = true
	button.tooltip_text = label + "\n" + tooltip
	button.disabled = not enabled
	button.add_theme_font_size_override("font_size", 13)
	button.theme_type_variation = &"FolioAction"
	button.pressed.connect(func() -> void: class_action_pressed.emit(action_id, unit))
	resource_action_list.add_child(button)


func _build_resource_summary(unit: BattleUnitState) -> String:
	var parts := PackedStringArray()
	if unit.get_character_class() == CardEnums.CardClass.WARRIOR:
		parts.append("架势中" if WarriorStanceService.has_stance(unit) else "无架势")
	if unit.is_druid():
		parts.append("法力 %d（临时 %d）\n%s · 法力区 %d/%d" % [unit.get_available_mana(), unit.druid_state.temporary, "兽形" if unit.druid_transformed else "人形", unit.get_unspent_persistent_mana(), unit.get_mana_capacity()])
	if unit.is_ranger():
		parts.append("元素 %s" % unit.ranger_state.get_summary())
		parts.append("连击 %d  %s" % [unit.ranger_state.combo_points, "潜行" if unit.is_stealthed() else "显形"])
	if unit.is_mage_adventurer():
		var mana_parts := PackedStringArray()
		for element in BattleSurfaceState.BASE_ELEMENTS:
			mana_parts.append("%s%d" % [BattleSurfaceState.label(element), unit.mage_state.get_mana(element)])
		parts.append("法术力 %s" % " ".join(mana_parts))
	if unit.is_warlock_adventurer():
		parts.append("术士法力 %d" % unit.warlock_state.get_mana())
	return "\n".join(parts) if not parts.is_empty() else "无特色资源"


func _build_equipment_summary(unit: BattleUnitState) -> String:
	var current_weapon := unit.get_active_weapon_equipment()
	if unit.character_state == null:
		return current_weapon.item_name if current_weapon != null else "天生武器"
	if unit.get_character_class() == CardEnums.CardClass.WARRIOR:
		var reserve_weapon := unit.character_state.reserve_weapon_equipment
		if reserve_weapon != null:
			reserve_weapon = reserve_weapon.get_face(unit.character_state.reserve_weapon_face)
		return "%s\n%s" % [
			tr("当前：%s") % (current_weapon.item_name if current_weapon != null else tr("徒手")),
			tr("备战：%s") % (reserve_weapon.item_name if reserve_weapon != null else tr("无")),
		]
	return current_weapon.item_name if current_weapon != null else "徒手"


func _build_zone_summary(entries: Array) -> String:
	var names := PackedStringArray()
	for entry in entries:
		if entry is CardData:
			names.append((entry as CardData).card_name)
		elif entry is CurseInstance:
			names.append((entry as CurseInstance).get_display_name())
	return _entry_summary(names)


func _entry_summary(names: PackedStringArray) -> String:
	if names.is_empty():
		return "无"
	if names.size() == 1:
		return names[0]
	return "%s  +%d" % [names[0], names.size() - 1]


func _clear_children(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()
