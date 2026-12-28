extends Control
## 敌方行动时让出手牌行。使用与头顶徽章相同的公开信息，保留潜行、备选和点名的含义。

const Marks := preload("res://scripts/battle/ui/battle_map_marks.gd")

@onready var focus_panel: Control = %EnemyFocus
var threat: BattleThreat


func _ready() -> void:
	focus_panel.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	focus_panel.draw.connect(_draw_target)


func display(controller: BattleController, unit: BattleUnitState) -> void:
	visible = controller != null and controller.phase == BattleController.Phase.BATTLE \
		and unit != null and unit.faction == BattleUnitState.Faction.ENEMY
	focus_panel.visible = visible
	threat = BattleThreat.new(controller, unit) if visible else null
	if visible:
		tooltip_text = threat.details()
		queue_redraw()
		focus_panel.queue_redraw()


func _draw_target() -> void:
	if threat == null:
		return
	var p := Vector2(focus_panel.size.x * .5, 46)
	var first: Variant = threat.first
	if first is BattleUnitState:
		UnitPortraitToken.draw_token(focus_panel, first, p, 30, Marks.THREAT, false, false)
	elif first != null:
		focus_panel.draw_set_transform(p, 0, Vector2.ONE * 2.6)
		Marks.cameo(focus_panel, Vector2.ZERO, first, Marks.THREAT)
		focus_panel.draw_set_transform(Vector2.ZERO)
	else:
		Marks.eye(focus_panel, p, Marks.GOLD, true)
	var title := "第一仇恨" if first != null else "暂无仇恨"
	var left := Vector2(0, 101)
	focus_panel.draw_string(get_theme_default_font(), left, title, HORIZONTAL_ALIGNMENT_CENTER, focus_panel.size.x, 15, Marks.THREAT)
	focus_panel.draw_line(Vector2(20, 117), Vector2(focus_panel.size.x - 20, 117), Marks.GOLD)
	focus_panel.draw_string(MenuTheme.titles(), Vector2(0, 157), "敌方回合", HORIZONTAL_ALIGNMENT_CENTER, focus_panel.size.x, 21, Color("f09975"))


func _draw() -> void:
	if threat == null:
		return
	var middle := (size * .5).round()
	var count := threat.steps.size()
	if count == 0:
		var text := threat.headline
		var width := MenuTheme.titles().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		var shift := 0.0
		if threat.movement >= 0:
			shift = BattleThreatOverlay.movement_width(threat.movement) * 0.5
			width += shift * 2
			BattleThreatOverlay.draw_movement(self, middle - Vector2(width * .5, 0), threat.movement)
		for side in [-1, 1]:
			draw_line(middle + Vector2(side * (width*.5 + 18),0), middle + Vector2(side * size.x * .4,0), Color(Marks.GOLD,.6))
		draw_string(MenuTheme.titles(), Vector2(shift, middle.y + 7), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, 20, Marks.PAPER)
		return
	var lead := minf(96.0, size.x / (count + 1)) if threat.movement >= 0 else 0.0
	var pitch := minf(188.0, (size.x - lead) / count)
	var p := middle - Vector2((pitch * (count - 1) - lead) * .5, 0)
	if threat.movement >= 0:
		var center := p - Vector2((pitch + lead) * .5, 0)
		var color := BattleThreatOverlay.movement_color(threat.movement)
		var badge := center + Vector2.UP * 16
		draw_circle(badge, 29, Marks.INK, true, -1, true)
		draw_arc(badge, 29, 0, TAU, 40, color, 1.4, true)
		var font := InspectionLeaf.reading(600)
		var steps := str(threat.movement)
		var width := font.get_string_size(steps, HORIZONTAL_ALIGNMENT_LEFT, -1, 23).x
		Marks.footprints(self, badge - Vector2(width * .5 + 2, 0), color, 1.3)
		draw_string(font, badge + Vector2(12 - width * .5, 8), steps, HORIZONTAL_ALIGNMENT_LEFT, -1, 23, color)
		draw_string(MenuTheme.titles(), center + Vector2(-lead * .5, 38), "可移动", HORIZONTAL_ALIGNMENT_CENTER, lead, 16, color)
	for row in threat.steps:
		var accent := Marks.GOLD if not row.fallback else Color("8a9795")
		var badge := p + Vector2.UP * 16
		draw_line(badge - Vector2.RIGHT * pitch * .46, badge + Vector2.RIGHT * pitch * .46, Color(accent, .57))
		draw_circle(badge, 31, Marks.INK, true, -1, true)
		draw_arc(badge, 31, 0, TAU, 40, accent, 1.4, true)
		var damage_width := BattleThreatOverlay.damage_width(row)
		var offset := Vector2.UP * 10 if damage_width > 0 else Vector2.ZERO
		var scale := 1.6 if damage_width > 0 else 2.3
		if BattleThreatOverlay.extra_motion(row):
			Marks.advance(self, badge + Vector2(-16, offset.y), 1.1)
			offset.x = 7
			scale = minf(scale, 1.85)
		BattleThreatOverlay.draw_action(self, badge + offset, row, scale)
		BattleThreatOverlay.draw_damage(self, badge + Vector2(-damage_width * .5, 20), row)
		var label: String = ("备选 · " if row.fallback else "") + row.label
		draw_string(MenuTheme.titles(), p + Vector2(6 - pitch/2, 38), label, HORIZONTAL_ALIGNMENT_CENTER, pitch - 12, 17, Marks.PAPER)
		p.x += pitch
