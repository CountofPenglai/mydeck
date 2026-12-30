extends Button

## 金色原价与红眼折价有独立的点击区域。查看、购买、受咒分别由货架处理。
signal hover(terms: bool)
signal departed
signal inspect
signal bargain

const Folio := preload("res://scripts/adventure/adventure_folio.gd")
const SMOKE := preload("res://scripts/folio/curse_smoke.gdshader")
const CURSE_BACK := preload("res://assets/art/ui/folio/market_curse.webp")
const ELIXIRS := preload("res://assets/art/ui/folio/market_elixirs.webp")
const RECIPES := [&"stone", &"haste", &"insight", &"small", &"giant", &"invisibility", &"flight", &"breath"]
const SIDE := Color("ebba70")
const RED := Color("fd9a72")
const IVORY := Color("ffefc8")
const GOODS_SCALE := 0.94
var card: CardData
var item: ItemData
var deal_curse: CurseDefinition
var sold := false
var price := 0
var market := false
var chosen := false
var _art := Control.new()
var _face: BattleCardFace
var _icon: TextureRect
var _deal: Button
var _curse_face: TextureButton
var _eye := Folio.tile(Folio.SEALS, Folio.Seal.CURSE)
var _affordable := true
var _half_ok := true
var _half := 0
var _price_box := Rect2()
var _hot := false
var _curse_name: Label
var _smoke: ColorRect
var _name := ""
var _tint := IVORY
var _art_box := Rect2()
var _hit_box := Rect2()
var _tag_y := 0.0
var _move: Tween


func _init() -> void:
	size_flags_horizontal = SIZE_EXPAND_FILL
	size_flags_vertical = SIZE_EXPAND_FILL
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	for state in ["normal", "focus", "pressed", "hover", "disabled"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_art.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_art)
	resized.connect(_position_art)
	_watch(self, false)


func _watch(button: BaseButton, terms: bool) -> void:
	button.mouse_entered.connect(_enter.bind(terms))
	button.mouse_exited.connect(_exit)
	button.focus_entered.connect(func() -> void:
		if not button.is_hovered():
			_enter(terms))
	button.focus_exited.connect(func() -> void:
		if not button.is_hovered():
			_exit())
	button.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			button.accept_event()
			if terms:
				bargain.emit()
			else:
				inspect.emit())


func _enter(terms: bool) -> void:
	_hot = true
	_lift(true)
	hover.emit(terms)


func _exit() -> void:
	_hot = false
	_lift(false)
	departed.emit()


func _has_point(point: Vector2) -> bool:
	if _hit_box.grow(7).has_point(point) or _price_box.grow(3).has_point(point):
		return true
	if _icon and point.y > _tag_y - 49 and point.y < _tag_y - 14:
		return absf(point.x - size.x * 0.5) < minf(size.x * 0.47, maxf(_hit_box.size.x * 0.56, 76))
	return false


func configure(entry: Dictionary, black: bool, curse: CurseDefinition, gold: int, full: bool) -> void:
	market = black
	price = entry.price
	sold = entry.sold
	_affordable = not full and gold >= price
	if entry.kind == "card":
		show_card(CardRegistry.get_card(StringName(entry.card_id)))
	else:
		item = load(entry.path) as ItemData
		_name = item.item_name
		_icon = TextureRect.new()
		_icon.texture = illustration(item)
		_icon.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_icon.mouse_filter = MOUSE_FILTER_IGNORE
		_art.add_child(_icon)
		if item is EquipmentData:
			_tint = RarityRim.LIGHT[item.rarity]
			RarityRim.frame_icon(_icon, item.rarity)
		elif item is CurioData:
			_tint = [Folio.JADE, Color("e3b6ed"), Folio.GOLD][item.quality]
		elif market:
			_tint = Color("d4b9ed")
	if curse != null and not sold:
		deal_curse = curse
		_half = AdventureShopService.half_price(price)
		_half_ok = not full and gold >= _half
		_add_deal(curse)
	_art.modulate = Color("8b817988") if sold else Color.WHITE
	_readout()
	_position_art()


## 货架的大药瓶和快捷栏图标使用相同的配方键和轮廓。
static func illustration(data: ItemData) -> Texture2D:
	if not data is ConsumableData or not data.recipe_id in RECIPES:
		return data.icon
	var i := RECIPES.find(data.recipe_id)
	var bottle := AtlasTexture.new()
	bottle.atlas = ELIXIRS
	bottle.region = Rect2(i % 4 * 192, i / 4 * 192, 192, 192)
	bottle.filter_clip = true
	return bottle


func show_card(data: CardData) -> void:
	card = data
	_name = card.card_name
	_face = BattleCardFace.new(true)
	_art.add_child(_face)
	_face.bind_card(card)
	_face.name_label.add_theme_font_override("font", InspectionLeaf.reading(600))
	_readout()
	_position_art()


func _add_deal(curse: CurseDefinition) -> void:
	_deal = Button.new()
	_deal.name = "HalfPrice"
	_deal.accessibility_name = "%s受咒半价 %d 金" % [_name, _half]
	_deal.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	for state in ["normal", "focus", "pressed", "hover", "disabled"]:
		_deal.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	add_child(_deal)
	_watch(_deal, true)
	_deal.pressed.connect(bargain.emit)
	_smoke = ColorRect.new()
	_smoke.mouse_filter = MOUSE_FILTER_IGNORE
	var mist := ShaderMaterial.new()
	mist.shader = SMOKE
	mist.set_shader_parameter("still", FolioMotion.speed == 2)
	_smoke.material = mist
	_art.add_child(_smoke)
	_smoke.hide()
	_curse_face = TextureButton.new()
	_curse_face.name = "CurseCard"
	_curse_face.texture_normal = CURSE_BACK
	_curse_face.ignore_texture_size = true
	_curse_face.stretch_mode = TextureButton.STRETCH_SCALE
	_curse_face.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_curse_face.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	_curse_face.accessibility_name = curse.industry_card.card_name
	_curse_face.focus_mode = FOCUS_NONE
	_curse_face.pressed.connect(bargain.emit)
	_watch(_curse_face, true)
	_art.add_child(_curse_face)
	_curse_face.rotation = 0.145
	_curse_face.hide()
	_curse_name = Folio.label(curse.industry_card.card_name, 16, Color("ffdf96"))
	_curse_name.add_theme_font_override("font", MenuTheme.titles())
	_curse_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_curse_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_curse_face.add_child(_curse_name)


func highlight(active: bool) -> void:
	chosen = active
	if _curse_face:
		_smoke.visible = chosen
		_curse_face.visible = chosen
		if chosen:
			FolioMotion.reveal(_curse_face, 0.14)
	if _face:
		_face.set_highlighted(_hot and not sold)
	_layout_price()
	queue_redraw()


func _readout() -> void:
	var cost := "%d 金" % price if price > 0 else ""
	if sold:
		cost = "售罄"
	elif _curse_face:
		cost = "原价 %d 金" % price
	accessibility_name = _name + " " + cost


func _lift(over: bool) -> void:
	queue_redraw()
	if _face:
		_face.set_highlighted(over and not sold)
	if sold or FolioMotion.speed == 2:
		return
	if _move and _move.is_valid():
		_move.kill()
	_move = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_move.tween_property(_art, "position:y", -4.0 if over else 0.0, FolioMotion.duration(0.13))


func _position_art() -> void:
	if size.x < 2 or size.y < 2:
		return
	_tag_y = size.y - (20 if market else 17)
	var top := 12 if market else 7
	var bottom := size.y - (41 if market else 34) if price > 0 else size.y - 6
	var w := size.x
	# 只缩货架插画，删牌页和原有点选范围保持原尺寸。
	var ratio := GOODS_SCALE if price > 0 else 1.0
	if _face:
		var h := floorf(minf(bottom - top, minf((w - 10) / 0.77, 250)) * ratio)
		var extent := Vector2(roundf(h * 0.77), h)
		_face.set_face_size(extent, true)
		_face.position = Vector2((w - extent.x) * 0.5, top + (bottom - top - h) * 0.5).round()
		var label := _face.name_label
		var font := label.get_theme_font("font")
		var points := clampi(int(h * 0.112), 12, 17) if price > 0 else clampi(int(h * 0.112), 13, 18)
		while points > 12 and font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x > label.size.x:
			points -= 1
		label.add_theme_font_size_override("font_size", points)
		_art_box = _face.get_rect()
	elif _icon:
		bottom -= 33 if market else 26
		var h := maxf(1, bottom - top)
		var art_w := minf(w * (0.66 if _curse_face else 0.86), h * _icon.texture.get_size().aspect()) * ratio
		if market and item is CurioData:
			art_w *= 0.84
		var art_h := art_w / _icon.texture.get_size().aspect()
		_icon.size = Vector2(art_w, art_h).floor()
		var x := (w - art_w) * 0.5
		if _curse_face:
			var cw := minf(h * 0.50, clampf(w * 0.30, 56, 126)) * ratio
			var ch := cw * 4 / 3
			x -= minf(cw * 0.09, 8)
			_curse_face.size = Vector2(cw, ch).round()
			_curse_name.add_theme_font_size_override("font_size", clampi(int(cw * 0.19), 11, 17))
			_curse_name.position = Vector2(0, ch * 0.77)
			_curse_name.size = Vector2(cw, ch * 0.215)
			_curse_face.pivot_offset = Vector2(cw, ch) * 0.5
			_curse_face.position = Vector2(x + art_w - cw * 0.60, minf(bottom - ch - 7, top + (h-ch) * 0.81)).round()
			_smoke.size = Vector2(cw * 2.72, _curse_face.position.y + ch * 0.74)
			_smoke.position = Vector2(_curse_face.position.x - cw * 0.62, 0)
		_icon.position = Vector2(x, top + (h - art_h) * 0.5).round()
		_art_box = _icon.get_rect()
	var area := (_art_box.size / ratio).ceil()
	_hit_box = Rect2(_art_box.get_center() - area * 0.5, area)
	_layout_price()
	queue_redraw()


func _layout_price() -> void:
	if price <= 0:
		return
	var w := 76 if market else 66
	var h := 30 if market else 26
	var x := roundf((size.x - w) * 0.5)
	if _deal:
		# 原价的位置保持不动，鼠标移向红眼时只向右伸展折扣文字。
		x = maxf(3, minf(roundf(size.x * 0.5) - w - 4, size.x - w - 132))
		_deal.position = Vector2(x + w + 8, _tag_y - h * 0.5)
		_deal.size = Vector2(minf(153 if chosen else w, size.x - _deal.position.x - 3), h)
	_price_box = Rect2(x, _tag_y - h * 0.5, w, h)


func _draw() -> void:
	if _art_box.size.x <= 0:
		return
	if _face:
		draw_rect(Rect2(_art_box.position + Vector2(1, 3), _art_box.size + Vector2(2, 1)), Color("08060785"))
	else:
		for i in 5:
			draw_set_transform(Vector2(_art_box.get_center().x, _art_box.end.y - 1), 0, Vector2(1, 0.145))
			draw_circle(Vector2.ZERO, _art_box.size.x * (0.35 + i * 0.055), Color("08050831"), true, -1, true)
		draw_set_transform(Vector2.ZERO)
		_caption()
	if price > 0:
		_price(_price_box, false)
		if _deal:
			_price(_deal.get_rect(), true)


func _caption() -> void:
	var font := MenuTheme.titles()
	var points := clampi(roundi(size.y * 0.076), 17, 22) if market else 16
	var display := _name
	var w := size.x - 12
	while points > 14 and font.get_string_size(display, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x > w:
		points -= 1
	if font.get_string_size(display, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x > w:
		display = _name.get_slice(" / ", 0) + "…"
	var pos := Vector2(6, _tag_y - (25 if market else 20))
	draw_string_outline(font, pos, display, HORIZONTAL_ALIGNMENT_CENTER, w, points, 5, Color("130f13"))
	draw_string(font, pos, display, HORIZONTAL_ALIGNMENT_CENTER, w, points, MenuTheme.MUTED if sold else _tint)


func _price(box: Rect2, half: bool) -> void:
	var c := box.get_center()
	var a := box.size.x * 0.5
	var h := box.size.y * 0.5
	var shape := PackedVector2Array([c + Vector2(-a,0),c + Vector2(-a+8,-h),c + Vector2(a-8,-h),
			c + Vector2(a,0),c + Vector2(a-8,h),c + Vector2(-a+8,h),c + Vector2(-a,0)])
	var lit := _hot and not sold
	var ink := RED if half else Color("ffda86")
	var base := Color("3e101d") if half else Color("100f11")
	draw_colored_polygon(shape.slice(0,-1), base.lightened(0.12) if lit else base)
	draw_polyline(shape, ink if lit else ink.darkened(0.34), 1.4 if lit else 1.0, true)
	var font := MenuTheme.numbers()
	if sold:
		draw_string(font, c + Vector2(-a,5), "售罄", HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 15, MenuTheme.MUTED)
		return
	var value := _half if half else price
	var affordable := _half_ok if half else _affordable
	var compact := half and chosen and box.size.x < 146
	var glyph := Vector2(box.position.x + (16 if compact else 20), c.y)
	if half:
		draw_texture_rect(_eye, Rect2(glyph - Vector2(12,12), Vector2(24,24)), false)
	else:
		draw_circle(glyph, 8, Color("99591e"), true, -1, true)
		draw_circle(glyph, 7, Color("ffcc62"), true, -1, true)
		draw_circle(glyph, 5, Color("b47529"), true, -1, true)
		Folio.diamond(self, glyph, 4, Color("ffdb78"))
	var points := 16 if compact else (20 if market else 18)
	var start := glyph + Vector2(13, roundf(points * 0.355))
	draw_string(font, start, str(value), HORIZONTAL_ALIGNMENT_LEFT, -1, points, ink if affordable else Color("ec8279"))
	if half and chosen and box.size.x >= 114:
		var x := box.position.x + (54 if compact else 67)
		var width := box.end.x - x - 6
		draw_line(Vector2(x,c.y-8),Vector2(x,c.y+8), Color("ae5649"),1)
		var deal_size := 15
		while deal_size > 10 and font.get_string_size("50% OFF", HORIZONTAL_ALIGNMENT_LEFT, -1, deal_size).x > width - 4:
			deal_size -= 1
		draw_string(font, Vector2(x,c.y+5), "50% OFF", HORIZONTAL_ALIGNMENT_CENTER, width, deal_size, RED)
