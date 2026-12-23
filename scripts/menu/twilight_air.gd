extends Control

var _time := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	FolioMotion.preferences_changed.connect(_motion_changed)
	_motion_changed()


func _motion_changed() -> void:
	set_process(FolioMotion.speed != 2)
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	if FolioMotion.speed == 2:
		return
	# Offset each mote arithmetically so presentation never advances the run's RNG.
	for i in 46:
		var t := fmod(_time * (0.041 + 0.009 * (i % 6)) + i * 0.713, 1.0)
		var pos := Vector2(fmod(i * 0.631, 0.88) + t * 0.11, 1.04 - fmod(i * 0.37, 0.55) - 0.22 * t) * size
		pos.y += 8.0 * sin(t * TAU + i)
		var shade := Color(1, 0.77, 0.38, sin(t * PI) * 0.68)
		draw_circle(pos, 3.5, Color(shade, shade.a * 0.12), true, -1, true)
		draw_line(pos, pos + Vector2(1 + i % 3, -1.0), shade, 1.4, true)
