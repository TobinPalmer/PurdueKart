extends Node3D
## The equipped prop attaches to the driver’s animated hand socket.

const ItemCatalog := preload("res://racing/item_catalog.gd")
const ItemModel := preload("res://racing/item_model.gd")
const ATLAS := preload("res://art/ui/campus-item-icons.png")
const ICON_SIZE := 96
const COLUMNS := 7
const STACK_CELLS := {"Turbo Trio": 21, "Marker Trio": 22, "Bank Trio": 23, "Finder Trio": 24}
static var _icons: Dictionary = {}

var _item := ""
var _model_count := 0
var _model: Node3D

static func icon_for(role: ItemCatalog.Role, item := "") -> AtlasTexture:
	if role == ItemCatalog.Role.NONE:
		return null
	var cell: int = STACK_CELLS.get(item, role - 1)
	if not _icons.has(cell):
		var texture := AtlasTexture.new()
		texture.atlas = ATLAS
		texture.region = Rect2((cell % COLUMNS) * ICON_SIZE, (cell / COLUMNS) * ICON_SIZE, ICON_SIZE, ICON_SIZE)
		texture.filter_clip = true
		_icons[cell] = texture
	return _icons[cell]


func _ready() -> void:
	hide()


func show_item(item: String, charges := 1) -> void:
	var role := ItemCatalog.get_role(item)
	var count := clampi(charges, 1, 3) if STACK_CELLS.has(item) else 1
	if item == _item and count == _model_count:
		return
	_item = item
	_model_count = count
	if is_instance_valid(_model):
		remove_child(_model)
		_model.queue_free()
		_model = null
	visible = role != ItemCatalog.Role.NONE
	if visible:
		_model = Node3D.new()
		_model.rotation.y = PI
		add_child(_model)
		if count == 1:
			ItemModel.mount(_model, role, Vector3(0.0, 0.20, 0.0), 0.40)
			return
		for i in count:
			var offset := float(i) - float(count - 1) * 0.5
			ItemModel.mount(_model, role, Vector3(offset * 0.15, 0.20 + absf(offset) * 0.08, -absf(offset) * 0.09), 0.26)
