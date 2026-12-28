extends RefCounted
class_name RarityRim

## Rarity stays inside the card even when the outer edge is highlighted.
## Basic paper, silver, enamel, amethyst, and a gilt sun use different silhouettes.
const EDGE := {
	CardEnums.Rarity.BASIC: Color("795331"),
	CardEnums.Rarity.COMMON: Color("48585b"),
	CardEnums.Rarity.RARE: Color("176568"),
	CardEnums.Rarity.EPIC: Color("663958"),
	CardEnums.Rarity.LEGENDARY: Color("a35415")
}
const LIGHT := {
	CardEnums.Rarity.BASIC: Color("d3b378"),
	CardEnums.Rarity.COMMON: Color("d5dfda"),
	CardEnums.Rarity.RARE: Color("74cfc3"),
	CardEnums.Rarity.EPIC: Color("e2a1cc"),
	CardEnums.Rarity.LEGENDARY: Color("ffcf51")
}


static func draw(canvas: Control, bounds: Rect2, rarity: int) -> void:
	if not EDGE.has(rarity) or bounds.size.x <= 0:
		return
	var edge: Color = EDGE[rarity]
	var light: Color = LIGHT[rarity]
	var inset := 2.0 if bounds.size.x < 104 else 3.0
	canvas.draw_rect(bounds.grow(-inset/2), edge, false, inset)
	canvas.draw_rect(bounds.grow(-inset), light, false, 1)
	if rarity == CardEnums.Rarity.BASIC:
		return
	var at := Vector2(bounds.get_center().x, bounds.end.y - 1)
	var r := clampf(bounds.size.x * 0.054, 3.3, 7)
	var span := minf(4.8 * r, bounds.size.x * 0.29)
	for dx: int in [-1, 1]:
		var wing := Vector2.RIGHT * dx
		canvas.draw_colored_polygon([at, at+wing*span, at+wing*r+Vector2.UP*r*0.64],edge)
		if rarity == CardEnums.Rarity.EPIC or rarity == CardEnums.Rarity.LEGENDARY:
			for step: float in [1.9, 2.8]:
				_gem(canvas, at+wing*r*step, r*0.54, edge)
				_gem(canvas, at+wing*r*step, r*0.31, light)
	if rarity == CardEnums.Rarity.COMMON:
		canvas.draw_circle(at, r*0.72, edge, true, -1, true)
		canvas.draw_circle(at, r*0.36, light, true, -1, true)
		return
	if rarity == CardEnums.Rarity.LEGENDARY:
		for i in 8:
			var dir := Vector2.UP.rotated(TAU*i/8)
			canvas.draw_line(at+dir*r*0.8, at+dir*r*1.65, light, 1.6, true)
		canvas.draw_circle(at, r, edge, true, -1, true)
		canvas.draw_circle(at, r*0.65, light, true, -1, true)
	else:
		_gem(canvas, at, r*1.17, edge)
		_gem(canvas, at, r*0.84, light)
		_gem(canvas, at, r*0.43, edge)


static func _gem(canvas: Control, p: Vector2, r: float, ink: Color) -> void:
	canvas.draw_colored_polygon([p+Vector2.UP*r, p+Vector2.RIGHT*r, p+Vector2.DOWN*r, p+Vector2.LEFT*r], ink)


static func frame_icon(icon: TextureRect, rarity: int) -> void:
	icon.draw.connect(func() -> void:
		var bounds := Rect2(Vector2.ZERO, icon.size)
		if icon.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED and icon.texture:
			var texture_size := icon.texture.get_size()
			var ratio := icon.size / texture_size
			bounds.size = texture_size * minf(ratio.x, ratio.y)
			bounds.position = (icon.size - bounds.size) * 0.5
		draw(icon, bounds, rarity)
	)


## Match the card's central crop without storing a second bitmap for the list.
static func thumbnail(art: Texture2D) -> Texture2D:
	if art == null or art.get_width() == art.get_height():
		return art
	var tile := AtlasTexture.new()
	tile.atlas = art
	var edge := mini(art.get_width(), art.get_height())
	var extent := Vector2(edge, edge)
	tile.region = Rect2(((art.get_size() - extent) * 0.5).floor(), extent)
	return tile


## 与 ItemList 在同一次绘制中定位卡图和稀有度边框。项矩形在内容坐标中，
## 滚动条的偏移只扣一次，半截露出的行交给列表本身裁切。
static func frame_grid(list: ItemList) -> void:
	list.draw.connect(_draw_grid.bind(list))


static func grid_icon_rect(list: ItemList, index: int) -> Rect2:
	var item := list.get_item_rect(index, false)
	var icon := Vector2(list.fixed_icon_size)
	var origin := Vector2(floorf(item.get_center().x - icon.x * 0.5),
		item.position.y + floorf(list.get_theme_constant("v_separation") * 0.5))
	var offset := Vector2(list.get_h_scroll_bar().value, list.get_v_scroll_bar().value)
	return Rect2(origin - offset.floor(), icon)


static func _draw_grid(list: ItemList) -> void:
	var viewport := Rect2(Vector2.ZERO, list.size)
	for i in list.item_count:
		var rect := grid_icon_rect(list, i)
		if rect.position.y >= viewport.end.y:
			break
		if viewport.intersects(rect):
			draw(list, rect, int(list.get_item_metadata(i)))
