extends RefCounted
class_name FolioTrim

## Frames are drawn inside their host. No added nodes participate in input or layout.
static func frame(panel: PanelContainer, fill := MenuTheme.DEEP, edge := MenuTheme.LINE, spacing := 0) -> void:
	var box := MenuTheme.box(fill, edge)
	box.set_content_margin_all(spacing)
	box.set_corner_radius_all(5)
	box.shadow_size = 6
	box.shadow_color = Color("040b0d70")
	panel.add_theme_stylebox_override("panel", box)
	panel.draw.connect(_corners.bind(panel, edge))


static func _corners(panel: Control, edge: Color) -> void:
	var tone := edge.lightened(0.32)
	for dx in [1, -1]:
		for dy in [1, -1]:
			var p := Vector2(0 if dx > 0 else panel.size.x, 0 if dy > 0 else panel.size.y)
			var x := Vector2(dx, 0)
			var y := Vector2(0, dy)
			panel.draw_polyline([p + x * 29 + y * 4, p + x * 11 + y * 4,
				p + x * 4 + y * 11, p + y * 29 + x * 4], tone, 1.0, true)
			var c := p + (x + y) * 5
			panel.draw_colored_polygon([c - x*2.5, c - y*2.5, c + x*2.5, c + y*2.5], tone)


static func emphasize(button: Button) -> void:
	var style := MenuTheme.box(Color("723823"), Color("cd9758"))
	style.set_content_margin_all(6)
	style.content_margin_left = 14
	style.content_margin_right = 14
	button.add_theme_stylebox_override("normal", style)
	var hover := style.duplicate() as StyleBoxFlat
	hover.bg_color = Color("934932")
	hover.border_color = MenuTheme.ACCENT
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_color_override("font_color", Color("ffedbc"))


static func seal(kind: String, extent := 32) -> Control:
	var icon := Control.new()
	icon.custom_minimum_size = Vector2(extent, extent)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.draw.connect(_draw_seal.bind(icon, kind))
	return icon


static func _draw_seal(icon: Control, kind: String) -> void:
	var color := Color("ebc27c")
	if kind in ["danger", "curse"]:
		color = Color("eb9477")
	if kind in ["camp", "flask"]:
		color = Color("92cebb")
	var dark := MenuTheme.DARK
	var p := icon.size * 0.5
	icon.draw_set_transform(p, 0, Vector2.ONE * minf(icon.size.x, icon.size.y)/32)
	match kind:
		"gold":
			for n in [Vector2(-4,2), Vector2(4,-2)]:
				icon.draw_circle(n, 10, dark, true, -1, true)
				icon.draw_arc(n, 9, 0, TAU, 32, color, 1.8, true)
				icon.draw_arc(n, 6.5, 0, TAU, 32, color, 0.8, true)
			icon.draw_colored_polygon([Vector2(4,-7), Vector2(7,-2), Vector2(4,3), Vector2(1,-2)], color)
		"camp":
			icon.draw_polyline([Vector2(-13,9), Vector2(2,-10), Vector2(14,9), Vector2(-13,9)], color, 2, true)
			icon.draw_line(Vector2(2,-10), Vector2(-1,9), color, 2, true)
			icon.draw_line(Vector2(1,0), Vector2(6,9), color, 2, true)
		"danger", "curse":
			icon.draw_colored_polygon([Vector2(-14,1),Vector2(-8,-5),Vector2(1,-8),Vector2(14,1),Vector2(7,6),Vector2(-2,8)], color)
			icon.draw_circle(Vector2.ZERO, 6, dark, true, -1, true)
			icon.draw_line(Vector2(0,-4), Vector2(0,4), color, 2)
			for i in [-1,0,1]:
				icon.draw_line(Vector2(i*6,-8), Vector2(i*8,-13), color, 1.5, true)
		"weapon":
			icon.draw_colored_polygon([Vector2(-6,2),Vector2(9,-12),Vector2(13,-13),Vector2(12,-7),Vector2(-2,6)], color)
			icon.draw_line(Vector2(-10,-2),Vector2(2,10),color,2,true)
			icon.draw_line(Vector2(-4,4),Vector2(-12,12),color,3,true)
		"cards":
			for angle in [-0.35,0.06,0.38]:
				icon.draw_set_transform(p, angle, Vector2.ONE * minf(icon.size.x, icon.size.y)/32)
				var box := Rect2(-7 + 10*angle, -11, 15, 22)
				icon.draw_rect(box, dark)
				icon.draw_rect(box, color, false, 1.5, true)
			icon.draw_circle(Vector2(4,0), 3, color, true, -1, true)
		"flask":
			icon.draw_polyline([Vector2(-5,-12), Vector2(-4,-6), Vector2(-10,3), Vector2(-7,11),
				Vector2(7,11), Vector2(10,3), Vector2(4,-6), Vector2(5,-12), Vector2(-5,-12)], color, 2, true)
			icon.draw_line(Vector2(-8,3),Vector2(8,3),color,2)
		_:
			icon.draw_rect(Rect2(-11,-7,22,18),color,false,2)
			icon.draw_arc(Vector2(0,-7),5,PI,TAU,16,color,2,true)
			icon.draw_line(Vector2(-11,0),Vector2(11,0),color,2)
			icon.draw_rect(Rect2(-3,-2,6,6),color)
	icon.draw_set_transform(Vector2.ZERO)
