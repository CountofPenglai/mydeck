extends BattleCardButton
class_name BattleHandCard

signal inspect_requested(card: CardData)
signal play_requested(card: CardData)
signal departing

var card: CardData
var owner_unit: BattleUnitState
var _interactive := false
var _orientation := -1
var _gold := StyleBoxFlat.new()
var _halo := Panel.new()


func _init() -> void:
	super()
	# 光晕随纸面一起抬起，保持选中框、品质色和不可用提示各自独立。
	_halo.name = "ConditionGlow"
	_halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gold.draw_center = false
	_gold.set_corner_radius_all(6)
	_gold.set_border_width_all(2)
	_gold.set_expand_margin_all(2)
	_gold.border_color = Color("ffe99b")
	_gold.shadow_color = Color("ffb420eb")
	_gold.shadow_size = 10
	_halo.add_theme_stylebox_override("panel", _gold)
	paper.add_child(_halo)
	paper.move_child(_halo, 0)
	_halo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_halo.hide()
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pressed.connect(_on_pressed)
	focus_entered.connect(func() -> void: face.set_highlighted(true))
	focus_exited.connect(func() -> void: face.set_highlighted(selected))


func bind_card(value: CardData, context: Dictionary, playable: bool) -> void:
	owner_unit = context.get("user")
	var orientation := owner_unit.get_druid_card_orientation(value) if value.is_druid_dual_card and owner_unit != null else 0
	if card == value and orientation != _orientation:
		turn_face()
	_orientation = orientation
	card = value
	_interactive = bool(context.get("interactive", false))
	set_selected(bool(context.get("selected", false)))
	set_meta("card", card)
	var display_context := context.duplicate()
	display_context["card"] = value
	display_context["playable"] = playable or playing
	display_context["druid_orientation"] = orientation
	_halo.visible = condition_ready(display_context)
	face.bind_card(card, display_context)
	face.set_highlighted(has_focus() or selected or playing)
	accessibility_name = card.get_display_name_for_context(context)
	accessibility_description = "" if playable else str(context.get("unavailable_reason", "当前无法打出"))


static func condition_ready(context: Dictionary) -> bool:
	var u := context.get("user") as BattleUnitState
	var value := context.get("card") as CardData
	if u == null or value == null:
		return false
	if RangerComboRules.hand_mode(context.get("controller"), u, value) == CardEnums.CardPlayMode.COMBO:
		return true
	if WarriorStanceService.has_stance(u) and value.effect != null and value.effect.benefits_from_stance(context):
		return true
	return value.is_druid_dual_card and DruidResonance.affordable(u, value, context)


func _on_pressed() -> void:
	if _interactive:
		play_requested.emit(card)
	else:
		inspect_requested.emit(card)


func inspect() -> void:
	inspect_requested.emit(card)
