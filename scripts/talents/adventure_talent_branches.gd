extends Control

## 每一层是同一组选择，树枝从中间分向两侧。可学与否始终由 TalentCatalog 决定。
signal preview(key: String)

const Folio := preload("res://scripts/adventure/adventure_folio.gd")
const MARKS := preload("res://assets/art/ui/folio/talent_marks.svg")
const GLYPHS := [
	"taunt", "kick", "swap", "bloodlust", "protection", "forbidden_copy", "revelation", "muster",
	"wrath", "swap_training", "holy_flame", "forge", "blood_finisher", "veteran", "immortal", "blood_throne",
	"master_arms", "war_god", "initiative", "frenzy", "ambidextrous", "moon_hunter", "secret_recipes", "eternal_hunt",
	"trap_master", "moon_favor", "endless_hunt", "chameleon", "hunt_goddess", "inspiration", "blood_moon", "regrowth",
	"sun_moon", "cycle_ritual", "orbit", "mana_surge", "world_tree", "burn_forest", "unity", "nature_god",
]
const COLORS := [Folio.CORAL, Folio.GOLD, Folio.JADE]
const HEADING := 44
const RAIL := 44
const PAD := 8
var buttons: Dictionary[String, Button] = {}
var _hero: CharacterState
var _rows: Array
var _focus := ""


static func mark(key: String) -> AtlasTexture:
	var index := GLYPHS.find(key)
	assert(index >= 0, "缺少天赋图标 " + key)
	var cell := MARKS.get_size() / Vector2(8, 5)
	var result := AtlasTexture.new()
	result.atlas = MARKS
	result.region = Rect2(Vector2(index % 8, index / 8) * cell, cell)
	result.filter_clip = true
	return result


func setup(member: CharacterState) -> void:
	name = "Branches"
	_hero = member
	_rows = TalentCatalog.tree(member)
	custom_minimum_size = Vector2(474, 414)
	size_flags_vertical = SIZE_EXPAND_FILL
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var group := ButtonGroup.new()
	for i in _rows.size():
		for j in 3:
			var key: String = _rows[i][j]
			var button := MenuTheme.button("", key)
			button.toggle_mode = true
			button.button_group = group
			var talent: Dictionary = TalentCatalog.DETAILS[key]
			button.accessibility_name = "第 %d 层 · %s · %s" % [i, TalentCatalog.LABELS[j], talent.name]
			button.tooltip_text = talent.effect
			for state in ["normal", "hover", "hover_pressed", "pressed", "focus"]:
				button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
			button.custom_minimum_size = Vector2.ZERO
			button.pressed.connect(preview.emit.bind(key))
			button.draw.connect(_draw_talent.bind(button, key, mark(key), i, j))
			buttons[key] = button
			add_child(button)
	resized.connect(_place)
	_place()


func focus_talent(key: String) -> void:
	_focus = key
	for id in buttons:
		buttons[id].set_pressed_no_signal(id == key)
		buttons[id].queue_redraw()
	queue_redraw()


func _place() -> void:
	var span := (size.x - RAIL - PAD) / 3
	var step := (size.y - HEADING - PAD) / _rows.size()
	for i in _rows.size():
		for j in 3:
			var button := buttons[_rows[i][j]]
			var h := minf(54, step - 21)
			var rect := Rect2(RAIL + span * j + 5, HEADING + (_rows.size()-i-0.5)*step - h/2, span-10, h)
			button.position = rect.position.round()
			button.size = rect.size.floor()
	queue_redraw()


func _draw() -> void:
	if _rows.is_empty():
		return
	var font := MenuTheme.titles()
	var span := (size.x - RAIL - PAD) / 3
	var step := (size.y - HEADING - PAD) / _rows.size()
	var x := RAIL + 1.5 * span
	var y := HEADING + step * 0.5
	var foot := size.y - PAD
	var line := Color("746141")
	draw_line(Vector2(x,y), Vector2(x,foot), line, 2, true)
	draw_line(Vector2(RAIL/2,y), Vector2(RAIL/2,foot-step/2), line, 1, true)
	for j in 3:
		var p := Vector2(RAIL + (j+0.5)*span, 22)
		var ink: Color = COLORS[j]
		for side in [-1, 1]:
			var a := p+Vector2(30*side,0)
			var b := p+Vector2((span*0.5-14)*side,0)
			draw_line(a,b,Color(ink,0.52),1,true)
			Folio.diamond(self,b,3,ink)
		draw_string(font,p+Vector2(-28,7),TalentCatalog.LABELS[j],HORIZONTAL_ALIGNMENT_CENTER,56,19,ink)
	for i in _rows.size():
		var mid := HEADING + (_rows.size()-i-0.5)*step
		var point := Vector2(RAIL/2, mid)
		var pending := TalentCatalog.pending_route(_hero,i)
		var ready := i == _hero.learned_talents.size() and not pending.is_empty()
		var active := i < TalentCatalog.unlocked_count(_hero)
		var color := (Folio.GOLD if active else Color("817965"))
		Folio.diamond(self,point,17,color)
		Folio.diamond(self,point,15,Color("774327") if ready else MenuTheme.DARK)
		draw_string(get_theme_default_font(),point+Vector2(-12,5),str(i),HORIZONTAL_ALIGNMENT_CENTER,24,15,Folio.GOLD if active else MenuTheme.MUTED)
		var joint := Vector2(x,mid+step/2)
		Folio.diamond(self,joint,4 if ready else 3,color)
		for j in [0,2]:
			var dir := float(j-1)
			var branch := PackedVector2Array()
			for n in 17:
				var t := float(n)/16.0
				branch.append(joint.bezier_interpolate(joint+Vector2(dir*span*0.32,-9),
					joint+Vector2(dir*span,12), Vector2(x+dir*span,mid),t))
			var lit := TalentCatalog.unlocked(_hero,i,_rows[i][j]) or _hero.learned_talents.has(_rows[i][j])
			draw_polyline(branch, Color(COLORS[j], 0.95) if lit else Color("736144"),2.3 if lit else 1.3,true)
			if lit:
				var p := branch[6]
				draw_colored_polygon([p,p+Vector2(dir*7,-5),p+Vector2(dir*16,-7),p+Vector2(dir*11,-2)],COLORS[j])
				draw_colored_polygon([p,p+Vector2(dir*12,0),p+Vector2(dir*18,5),p+Vector2(dir*9,4)],COLORS[j])


func _draw_talent(b: Button, key: String, glyph: Texture2D, i: int, j: int) -> void:
	var learned := _hero.learned_talents.has(key)
	var unlocked := TalentCatalog.unlocked(_hero,i,key) and TalentCatalog.available(key)
	var ready := unlocked and i == _hero.learned_talents.size()
	var chosen := _focus == key
	var hover := b.is_hovered() or b.has_focus()
	var accent: Color = COLORS[j]
	var lit := learned or ready
	var w := b.size.x
	var h := b.size.y
	var y := floorf(h * 0.5)
	var ink := accent if lit or chosen or hover else (Color(accent,0.88) if unlocked else Color("adb5aa"))
	var fill := Color("142428")
	if learned or ready:
		fill = fill.lerp(accent, 0.16)
	if hover or chosen:
		fill = fill.lerp(accent, 0.21)
	var outline := accent if lit or chosen or hover else Color(accent, 0.56 if unlocked else 0.22)
	var bevel := 8
	var shape := PackedVector2Array([Vector2(1,bevel),Vector2(bevel,1),Vector2(w-bevel,1),
		Vector2(w-1,bevel),Vector2(w-1,h-bevel),Vector2(w-bevel,h-1),Vector2(bevel,h-1),Vector2(1,h-bevel),Vector2(1,bevel)])
	b.draw_colored_polygon(shape.slice(0,-1),fill)
	b.draw_polyline(shape,outline,2 if chosen or learned else 1,true)
	if chosen:
		b.draw_line(Vector2(10,h-4),Vector2(w-10,h-4),Color(accent,0.8),1,true)
		Folio.diamond(b,Vector2(w/2,h-3),4,accent)
	var small := w < 161
	var font_size := 14 if small else 16
	var side := 24 if small else 30
	var px := 9 if small else 12
	var edge := px + side
	var stamp := Vector2(px + side/2, y)
	b.draw_circle(stamp, side/2+3, Color("0d181ce0"),true,-1,true)
	b.draw_circle(stamp, side/2+3, Color(accent,0.58 if lit or chosen else 0.16),false,1,true)
	b.draw_texture_rect(glyph,Rect2(px,y-side/2,side,side),false,ink if lit or hover or chosen else Color(accent,0.78 if unlocked else 0.59))
	var caption: String = TalentCatalog.DETAILS[key].name
	b.draw_string(get_theme_default_font(),Vector2(edge+2,y+font_size*0.36),caption,HORIZONTAL_ALIGNMENT_CENTER,w-edge-18,font_size,Color("fff2cf") if chosen else ink)
	var mark_pos := Vector2(w-13, y)
	if learned:
		b.draw_polyline([mark_pos+Vector2(-5,0),mark_pos+Vector2(-2,4),mark_pos+Vector2(5,-5)],accent,2.3,true)
	elif unlocked:
		Folio.diamond(b,mark_pos,5,accent)
		if not ready:
			Folio.diamond(b,mark_pos,3,fill)
