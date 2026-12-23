extends RefCounted
class_name AdventureChapterArt

## Crop the skyline above the foreground party. Also used in compact event sheets.
static func skyline(chapter: int, height := 92) -> TextureRect:
	var view := TextureRect.new()
	view.custom_minimum_size.y = height
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_chapter(view, chapter)
	return view


static func set_chapter(view: TextureRect, chapter: int) -> void:
	var plate: Texture2D = MenuTheme.PLATES[clampi(chapter, 0, 2)]
	if view.texture is AtlasTexture and view.texture.atlas == plate:
		return
	var crop := AtlasTexture.new()
	crop.atlas = plate
	var bounds := plate.get_size()
	crop.region = Rect2(bounds * Vector2(0.405, 0.103), bounds * Vector2(0.59, 0.416))
	view.texture = crop
