extends RefCounted

## 旅途界面共用的徽记、镶边和角色选择。图集只切取区域，原纹理由所有角色共用。
enum Seal { TREE, BAG, DECK, CURSE }
const SEALS := preload("res://assets/art/ui/folio/travel_seals.webp")
const SLOTS := preload("res://assets/art/ui/folio/travel_slots.webp")
const COMMANDS := preload("res://assets/art/ui/folio/travel_commands.svg")
const CORAL := Color("f1a080")
const GOLD := Color("f3cd83")
const JADE := Color("8bd3c4")
const LINE := Color("6c6049")


static func tile(texture: Texture2D, index: int) -> AtlasTexture:
	var half := texture.get_size() * 0.5
	var result := AtlasTexture.new()
	result.atlas = texture
	result.region = Rect2(Vector2(index % 2, index / 2) * half, half)
	result.filter_clip = true
	return result


static func seal(index: int, extent: int) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = tile(SEALS, index)
	icon.custom_minimum_size = Vector2.ONE * extent
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


static func label(text: String, height: int, tint := MenuTheme.INK) -> Label:
	var result := MenuTheme.label(text, height)
	result.add_theme_color_override("font_color", tint)
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result


static func plate(fill: Color, edge: Color, pad := 0) -> StyleBoxFlat:
	var box := MenuTheme.box(fill, edge)
	box.set_content_margin_all(pad)
	box.set_corner_radius_all(3)
	return box


static func style(button: Button, prominent := false) -> void:
	var base := Color("71371f") if prominent else Color("203336")
	var edge := Color("d19b53") if prominent else Color("72654e")
	var over := Color("924823") if prominent else Color("364642")
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var fill := base
		var rim := edge
		match state:
			"hover", "hover_pressed":
				fill = over
				rim = GOLD
			"pressed":
				fill = Color("503924")
				rim = MenuTheme.ACCENT
			"disabled":
				fill = Color("192729")
				rim = Color("374443")
			"focus":
				fill = Color.TRANSPARENT
				rim = GOLD
		var box := plate(fill, rim, 3)
		box.content_margin_left = 7
		box.content_margin_right = 7
		button.add_theme_stylebox_override(state, box)
	button.add_theme_color_override("font_color", Color("fff0c2") if prominent else MenuTheme.INK)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


static func action(text: String, callback: Callable, height := 32, prominent := false) -> Button:
	var button := MenuTheme.button(text)
	style(button, prominent)
	button.custom_minimum_size.y = height
	button.pressed.connect(callback)
	return button


static func command(caption: String, callback: Callable, index: int) -> Button:
	var result := action(caption, callback, 33)
	var art := AtlasTexture.new()
	art.atlas = COMMANDS
	art.region = Rect2(index * 96, 0, 96, 96)
	result.icon = art
	result.expand_icon = true
	result.custom_minimum_size.x = caption.length() * 16 + 43
	result.add_theme_constant_override("icon_max_width", 21)
	result.add_theme_constant_override("h_separation", 6)
	result.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return result


static func member_tabs(row: HBoxContainer, party: Array, hero: CharacterState, select: Callable) -> void:
	row.add_theme_constant_override("separation", 5)
	var group := ButtonGroup.new()
	for member: CharacterState in party:
		if member == null:
			continue
		var tab := MenuTheme.button(member.get_character_name())
		style(tab)
		tab.custom_minimum_size.y = 39
		if member != hero:
			tab.pressed.connect(select.bind(member.adventure_character_id))
		tab.icon = BattleTheme.portrait_crop(MenuTheme.bust_for(member))
		tab.expand_icon = true
		tab.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		tab.add_theme_constant_override("icon_max_width", 30)
		tab.add_theme_constant_override("h_separation", 6)
		tab.add_theme_font_size_override("font_size", 16)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.clip_text = true
		tab.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		tab.tooltip_text = tab.text
		tab.toggle_mode = true
		tab.button_group = group
		tab.set_pressed_no_signal(member == hero)
		row.add_child(tab)


static func diamond(surface: Control, p: Vector2, r: float, color: Color) -> void:
	surface.draw_colored_polygon([p+Vector2.UP*r, p+Vector2.RIGHT*r, p+Vector2.DOWN*r, p+Vector2.LEFT*r], color)


static func rule() -> Control:
	var line := Control.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.custom_minimum_size = Vector2(16, 9)
	line.draw.connect(func() -> void:
		var y := floorf(line.size.y * 0.5)
		line.draw_line(Vector2(4, y), Vector2(line.size.x - 4, y), LINE, 1)
		for x in [4, line.size.x - 4]:
			diamond(line, Vector2(x, y), 2.7, MenuTheme.ACCENT)
	)
	return line
