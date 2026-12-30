extends RefCounted
class_name UnitPortraitToken


static func portrait_for(unit: BattleUnitState) -> Texture2D:
	if unit.character_state != null and unit.character_state.character_data != null:
		return MenuTheme.bust_for(unit.character_state)
	if unit.enemy_state != null and unit.enemy_state.enemy_data != null:
		return unit.enemy_state.enemy_data.portrait
	return unit.get_battle_texture()


static func draw_token(canvas: Control, unit: BattleUnitState, center: Vector2, radius: float, faction_color: Color, selected: bool, inspected: bool) -> void:
	canvas.draw_circle(center, radius + 2.0, Color(0.07, 0.09, 0.1, 0.98))
	var portrait := portrait_for(unit)
	if portrait != null:
		var texture_size := portrait.get_size()
		var frame := BattleTheme.portrait_frame(portrait)
		var points := PackedVector2Array()
		var uvs := PackedVector2Array()
		for index in range(64):
			var direction := Vector2.from_angle(TAU * float(index) / 64.0)
			points.append(center + direction * radius)
			uvs.append((frame.position + (direction + Vector2.ONE) * 0.5 * frame.size) / texture_size)
		canvas.draw_polygon(points, PackedColorArray([Color.WHITE]), uvs, portrait)
	else:
		canvas.draw_circle(center, radius, Color(0.16, 0.2, 0.23))
		var name := unit.get_display_name().left(2)
		var font := canvas.get_theme_default_font()
		var text_size := font.get_string_size(name, HORIZONTAL_ALIGNMENT_CENTER, -1, 15)
		canvas.draw_string(font, center + Vector2(-text_size.x * 0.5, 5), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.94, 0.92, 0.86))
	canvas.draw_arc(center, radius, 0.0, TAU, 64, faction_color, 2.5, true)
	if selected:
		canvas.draw_arc(center, radius + 4.0, 0.0, TAU, 64, Color(0.87, 0.76, 0.45), 2.0, true)
	if inspected:
		canvas.draw_arc(center, radius + 7.0, 0.0, TAU, 64, Color(0.94, 0.83, 0.57), 1.5, true)
