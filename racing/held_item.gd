extends Node3D
## A small item capsule attaches to the model's animated hand socket.

const ItemCatalog := preload("res://racing/item_catalog.gd")
const ATLAS := preload("res://art/ui/campus-item-icons.png")
const ICON_SIZE := 96
const COLUMNS := 7
static var _icons: Dictionary = {}

var _role: ItemCatalog.Role = ItemCatalog.Role.NONE
var _case_material := StandardMaterial3D.new()
var _front: Sprite3D
var _back: Sprite3D


static func icon_for(role: ItemCatalog.Role) -> AtlasTexture:
	if role == ItemCatalog.Role.NONE:
		return null
	if not _icons.has(role):
		var cell := role - 1
		var texture := AtlasTexture.new()
		texture.atlas = ATLAS
		texture.region = Rect2((cell % COLUMNS) * ICON_SIZE, (cell / COLUMNS) * ICON_SIZE, ICON_SIZE, ICON_SIZE)
		texture.filter_clip = true
		_icons[role] = texture
	return _icons[role]


func _ready() -> void:
	var casing := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.31, 0.31, 0.105)
	casing.mesh = mesh
	casing.position.y = 0.17
	casing.rotation.z = PI * 0.25
	_case_material.metallic = 0.35
	_case_material.roughness = 0.32
	casing.material_override = _case_material
	casing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(casing)
	_front = _add_emblem(1.0)
	_back = _add_emblem(-1.0)
	hide()


func _add_emblem(side: float) -> Sprite3D:
	var emblem := Sprite3D.new()
	emblem.position = Vector3(0.0, 0.17, side * 0.055)
	emblem.rotation.y = 0.0 if side > 0.0 else PI
	emblem.pixel_size = 0.004
	emblem.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	emblem.double_sided = false
	add_child(emblem)
	return emblem


func show_item(item: String) -> void:
	var role := ItemCatalog.get_role(item)
	if role == _role:
		return
	_role = role
	visible = role != ItemCatalog.Role.NONE
	if not visible:
		return
	var texture := icon_for(role)
	_front.texture = texture
	_back.texture = texture
	var tint: Color = ItemCatalog.PRESENTATION[role][1]
	_case_material.albedo_color = tint.lerp(Color("#151720"), 0.68)
