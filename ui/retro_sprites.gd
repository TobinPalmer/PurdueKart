extends RefCounted

const HeldItem := preload("res://racing/held_item.gd")
const ItemCatalog := preload("res://racing/item_catalog.gd")
const ATLAS := preload("res://art/ui/retro-item-icons.png")
const CELL_SIZE := 32

static var _icons: Dictionary = {}


static func item_icon(retro: bool, role: ItemCatalog.Role, item := "") -> AtlasTexture:
	if not retro:
		return HeldItem.icon_for(role, item)
	if role == ItemCatalog.Role.NONE:
		return null
	var cell: int = HeldItem.STACK_CELLS.get(item, role - 1)
	if not _icons.has(cell):
		var texture := AtlasTexture.new()
		var column: int = cell % HeldItem.COLUMNS
		var row: int = cell / HeldItem.COLUMNS
		texture.atlas = ATLAS
		texture.region = Rect2(column * CELL_SIZE, row * CELL_SIZE, CELL_SIZE, CELL_SIZE)
		texture.filter_clip = true
		_icons[cell] = texture
	return _icons[cell]
