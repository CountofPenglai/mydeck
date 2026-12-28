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
		for side in [-1, 1]:
			draw_line(middle + Vector2(side * (width*.5 + 18),0), middle + Vector2(side * size.x * .4,0), Color(Marks.GOLD,.6))
		draw_string(MenuTheme.titles(), Vector2(0, middle.y + 7), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, 20, Marks.PAPER)
		return
	var pitch := minf(188.0, size.x / count)
	var p := middle - Vector2(pitch * (count - 1) * .5, 0)
	for row in threat.steps:
		var accent := Marks.GOLD if not row.fallback else Color("8a9795")
		var badge := p + Vector2.UP * 16
		draw_line(badge - Vector2.RIGHT * pitch * .46, badge + Vector2.RIGHT * pitch * .46, Color(accent, .57))
		draw_circle(badge, 31, Marks.INK, true, -1, true)
		draw_arc(badge, 31, 0, TAU, 40, accent, 1.4, true)
		var offset := Vector2(-5, -5) if row.damage.x > 0 else Vector2.ZERO
		BattleThreatOverlay.draw_step(self, badge + offset, row.category, 2.3)
		BattleThreatOverlay.draw_damage(self, badge + Vector2(-8 if row.estimate else 1, 21), row)
		var label: String = ("备选 · " if row.fallback else "") + row.label
		draw_string(MenuTheme.titles(), p + Vector2(6 - pitch/2, 38), label, HORIZONTAL_ALIGNMENT_CENTER, pitch - 12, 17, Marks.PAPER)
		p.x += pitch
