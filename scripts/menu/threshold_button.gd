extends Button

const GOLD := MenuTheme.ACCENT
var _light := 0.0
var _tween: Tween


func _ready() -> void:
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	custom_minimum_size.y = 46
	add_theme_font_override("font", MenuTheme.titles())
	add_theme_font_size_override("font_size", 23)
	add_theme_color_override("font_disabled_color", Color("8d8b7c"))
	for state in ["normal", "pressed", "hover", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	focus_entered.connect(_highlight.bind(true))
	focus_exited.connect(_highlight.bind(false))
	mouse_entered.connect(_hover)
	pressed.connect(FolioMotion.cue.bind(&"click"))


func _hover() -> void:
	if disabled:
		return
	if not has_focus():
		FolioMotion.cue(&"lift")
	grab_focus()


func _highlight(lit: bool) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_method(_set_light, _light, 1.0 if lit else 0.0, FolioMotion.duration(0.12))


func _set_light(value: float) -> void:
	_light = value
	queue_redraw()


func _draw() -> void:
	if _light <= 0.0 or disabled:
		return
	var p := size * 0.5
	var glow := Color(GOLD, _light)
	var extent := 105 + 36 * _light
	for i in range(-32, 33):
		var c := Color(GOLD, (1 - absi(i) / 33.0) * _light * (0.32 if button_pressed else 0.17))
		draw_rect(Rect2(p.x + i * 5 - 2.5, 3, 5, size.y - 6), c)
	for side in [-1, 1]:
		var point := p + Vector2(side * 87, 0)
		var d := Vector2(side, 0)
		draw_line(point + d * 9, p + d * extent, glow, 1.0, true)
		draw_colored_polygon([point + Vector2.UP * 5, point + d * 5, point + Vector2.DOWN * 5, point - d * 5], glow)
		for edge in [-1, 1]:
			var h := p + Vector2(0, edge * (p.y - 3))
			draw_line(h, h + d * (extent - 32), Color(glow, glow.a * 0.55), 1.0)
