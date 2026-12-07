extends RefCounted
## Head-and-shoulders portraits of every driver, cut from one atlas in driver id order.
## tools/render_driver_portraits.gd renders the atlas from the race karts, so rerun it
## whenever a driver model, its materials or the roster changes.

const DriverRoster := preload("res://racing/driver_roster.gd")
const ATLAS_PATH := "res://art/ui/driver-portraits.png"
## Each portrait is a CELL-pixel square on a transparent background, COLUMNS to a row.
const CELL := 256
const COLUMNS := 5
## Every portrait stays at least this many pixels clear of its cell's edges, so mipmaps
## don't bleed a neighbour's shoulders into a portrait drawn at list-row sizes.
const GUTTER := 6


## The portrait for [param driver] as a region of the shared atlas. Draw it with
## [constant CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS] when it is much smaller than
## [constant CELL], so the face stays clean at list-row sizes.
static func texture_for(driver: int) -> AtlasTexture:
	return Cells.texture(driver)


## The atlas pixels that hold [param driver]'s portrait.
static func region_for(driver: int) -> Rect2:
	return Cells.region(driver)


## The atlas size that fits the whole roster.
static func atlas_size() -> Vector2i:
	return Vector2i(COLUMNS * CELL, ceili(DriverRoster.TOTAL / float(COLUMNS)) * CELL)


## Whether [param driver] has a portrait to show: a driver in the roster whose atlas cell
## exists and isn't empty. Screens show the driver's monogram or helmet otherwise.
static func has_portrait(driver: int) -> bool:
	return Cells.filled(driver)


## The id of the driver whose roster name is [param driver_name], or -1 for a name
## outside the roster, such as a time-trial row.
static func driver_named(driver_name: String) -> int:
	for driver in DriverRoster.TOTAL:
		if DriverRoster.name_for(driver) == driver_name:
			return driver
	return -1


## The drivers whose cells in [param image], an atlas, are fully transparent or past its edge.
static func blank_cells(image: Image) -> PackedInt32Array:
	return Cells.blank(image)


## The atlas cells and which of them hold a portrait. The script's static functions and
## [Portrait] both go through this class, since an inner class can't call its script's
## static functions.
class Cells:
	## Drivers whose cells are empty or missing, found once from the atlas.
	static var _blank := {}
	static var _scanned := false

	static func region(driver: int) -> Rect2:
		var cell := clampi(driver, 0, DriverRoster.TOTAL - 1)
		return Rect2((cell % COLUMNS) * CELL, (cell / COLUMNS) * CELL, CELL, CELL)

	static func texture(driver: int) -> AtlasTexture:
		var portrait := AtlasTexture.new()
		portrait.atlas = load(ATLAS_PATH)
		portrait.region = region(driver)
		return portrait

	static func filled(driver: int) -> bool:
		if driver < 0 or driver >= DriverRoster.TOTAL:
			return false
		if not _scanned:
			_scan()
		return not _blank.has(driver)

	static func blank(image: Image) -> PackedInt32Array:
		var pixels := image.duplicate() as Image
		pixels.clear_mipmaps()
		if pixels.is_compressed():
			pixels.decompress()
		pixels.convert(Image.FORMAT_RGBA8)
		var bounds := Rect2i(Vector2i.ZERO, pixels.get_size())
		var empty := PackedInt32Array()
		for driver in DriverRoster.TOTAL:
			var cell := Rect2i(region(driver))
			if not bounds.encloses(cell) or pixels.get_region(cell).is_invisible():
				empty.append(driver)
		return empty

	## Reads the atlas once to find its empty cells. A rendered game reads the imported
	## texture back; a headless run, which keeps no texture pixels, reads the source PNG
	## when the project has it, or else trusts every cell inside the atlas.
	static func _scan() -> void:
		_scanned = true
		_blank.clear()
		var atlas: Texture2D = load(ATLAS_PATH) if ResourceLoader.exists(ATLAS_PATH) else null
		if atlas == null:
			for driver in DriverRoster.TOTAL:
				_blank[driver] = true
			return
		var image := atlas.get_image()
		if image == null or image.is_empty():
			var source := ProjectSettings.globalize_path(ATLAS_PATH)
			image = Image.load_from_file(source) if FileAccess.file_exists(source) else null
		if image != null and not image.is_empty():
			for driver in blank(image):
				_blank[driver] = true
			return
		var bounds := Rect2(Vector2.ZERO, atlas.get_size())
		for driver in DriverRoster.TOTAL:
			if not bounds.encloses(region(driver)):
				_blank[driver] = true


## A driver's portrait filling the control, drawn with mipmaps so the face stays clean at
## icon sizes, with an optional dark outline around the silhouette like MK8D's character
## icons and an optional small tag, such as "P1", on its lower left. It draws nothing for
## a driver without a portrait, so the screen can show a monogram or helmet instead.
class Portrait extends Control:
	const RIM_COLOR := Color("#10131f")
	const TAG_EDGE := Color("#10131f")
	## The driver shown, or -1.
	var driver := -1
	## The driver's cell of the atlas, or null when there is no portrait to show.
	var texture: AtlasTexture
	## How far the dark outline reaches past the silhouette, in pixels; 0 leaves it off.
	var rim := 0.0
	var retro := false
	var tag := ""
	var tag_fill := Color.WHITE
	var tag_font: Font
	var tag_pixels := 14
	var _tag_width := 0.0
	var _tag_style := StyleBoxFlat.new()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	## Shows [param id]'s portrait and returns whether there is one.
	func show_driver(id: int) -> bool:
		driver = id
		texture = Cells.texture(id) if Cells.filled(id) else null
		queue_redraw()
		return texture != null

	## Retro Arcade samples the nearest mipmap texel, so the face turns to chunky pixels
	## instead of shimmering.
	func set_retro(value: bool) -> void:
		retro = value
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS if retro \
			else CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		queue_redraw()

	## A tag lettered in white on [param fill]; an empty [param text] removes it.
	func set_tag(text: String, fill: Color, font: Font, pixels: int) -> void:
		tag = text
		tag_fill = fill
		tag_font = font
		tag_pixels = pixels
		_tag_width = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x if font and not text.is_empty() else 0.0
		queue_redraw()

	## Where the tag sits, in the portrait's own coordinates; empty without a tag.
	func tag_box() -> Rect2:
		if tag.is_empty() or tag_font == null:
			return Rect2()
		var height := roundf(tag_pixels * 1.25)
		return Rect2(-2.0, size.y - height, roundf(_tag_width + tag_pixels * 0.7), height)

	func _draw() -> void:
		if texture == null:
			return
		var box := Rect2(Vector2.ZERO, size)
		if rim > 0.0:
			for index in 8:
				var offset := Vector2.from_angle(index * TAU / 8.0) * rim
				draw_texture_rect(texture, Rect2(box.position + (offset.round() if retro else offset), box.size), false,
					RIM_COLOR)
		draw_texture_rect(texture, box, false)
		var label := tag_box()
		if label.has_area():
			# A pill with a dark edge, square in Retro Arcade.
			_tag_style.bg_color = tag_fill
			_tag_style.border_color = TAG_EDGE
			_tag_style.set_border_width_all(2)
			_tag_style.set_corner_radius_all(0 if retro else roundi(label.size.y * 0.5))
			_tag_style.corner_detail = 6
			_tag_style.anti_aliasing = not retro
			draw_style_box(_tag_style, label)
			var at := Vector2(label.get_center().x - _tag_width * 0.5, label.get_center().y + tag_pixels * 0.36).round()
			draw_string_outline(tag_font, at, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, tag_pixels, 4, TAG_EDGE)
			draw_string(tag_font, at, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, tag_pixels, Color.WHITE)
