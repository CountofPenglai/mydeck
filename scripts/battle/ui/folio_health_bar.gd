extends ProgressBar

## 斜切铜边的红釉生命槽，标签和护甲由上面的独立控件排版。
func _rim(box: Rect2, r: float) -> PackedVector2Array:
	var p := box.position
	var x := Vector2.RIGHT * box.size.x
	var y := Vector2.DOWN * box.size.y
	var a := Vector2.RIGHT * r
	var b := Vector2.DOWN * r
	return PackedVector2Array([p+a, p+x-a, p+x+b, p+x+y-b, p+x+y-a, p+y+a, p+y-b, p+b])


func _draw() -> void:
	if size.x < 12 or size.y < 8: return
	var rect := Rect2(Vector2.ZERO, size)
	draw_colored_polygon(_rim(rect, 5), Color("dcb36f"))
	draw_colored_polygon(_rim(rect.grow(-1), 4), Color("301c20"))
	var well := rect.grow(-2)
	well.size.x = roundf(well.size.x * ratio)
	if well.size.x >= 1:
		draw_colored_polygon(_rim(well, minf(well.size.x * 0.4, 3)), Color("952e22"))
		if well.size.x > 7:
			draw_line(well.position + Vector2(3, 1), well.position + Vector2(well.size.x - 3, 1), Color("dc7354"))
			draw_line(well.end - Vector2(3, 1), well.end - Vector2(well.size.x - 3, 1), Color("63231f"), 2)
	for quarter in range(1, 4):
		var x := roundf(size.x * quarter * 0.25)
		draw_line(Vector2(x, size.y - 3), Vector2(x, size.y - 1), Color("e9ba78"))
