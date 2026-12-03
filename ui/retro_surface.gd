extends StyleBox
## Draws the arcade plate from the same state that drives the standard skin.

const GRAIN := preload("res://art/ui/retro-panel-grain.png")
var source: StyleBoxFlat


func _init(flat: StyleBoxFlat) -> void:
	source = flat
	source.changed.connect(_sync_margins)
	_sync_margins()


func _sync_margins() -> void:
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		set_content_margin(side, source.get_margin(side))
	emit_changed()


## Keep status and player colors. Retint the neutral campus green palette.
static func tint(color: Color) -> Color:
	if color.g > color.r and color.g > color.b and color.v < 0.82:
		var shade := color.g
		return Color(shade * 0.57, shade * 0.80, shade * 1.08 + 0.06, color.a)
	return color


func _draw(canvas: RID, bounds: Rect2) -> void:
	var box := bounds.grow_individual(source.expand_margin_left, source.expand_margin_top,
		source.expand_margin_right, source.expand_margin_bottom)
	if box.size.x < 10.0 or box.size.y < 10.0:
		if source.draw_center:
			_draw_rect(canvas, box.position, box.size, tint(source.bg_color))
		return

	var depth := float(source.border_width_bottom)
	if source.draw_center and source.bg_color.a > 0.0:
		_draw_plate(canvas, Rect2(box.position + Vector2(0, 3), box.size), Color("#050817bc"))
		var background := tint(source.bg_color)
		_draw_plate(canvas, box, background)
		var grain_box := box.grow(-4)
		RenderingServer.canvas_item_add_texture_rect(canvas, grain_box, GRAIN.get_rid(), true,
			Color(1.0, 1.0, 1.0, 0.58 * background.a))
		var light := background.lightened(0.17)
		var dark := background.darkened(0.38)
		_draw_rect(canvas, box.position + Vector2(6, 2), Vector2(box.size.x - 12, 1), light)
		_draw_rect(canvas, box.position + Vector2(5, box.size.y - 3),
			Vector2(box.size.x - 10, maxf(depth - 1.0, 1.0)), dark)

	var frame := tint(source.border_color)
	if source.border_width_top > 0:
		_draw_rect(canvas, box.position + Vector2(4, 0), Vector2(box.size.x - 8, 2), frame)
	if source.border_width_bottom > 0:
		_draw_rect(canvas, box.position + Vector2(4, box.size.y - 2), Vector2(box.size.x - 8, 2), frame)
	if source.border_width_left > 0:
		_draw_edge(canvas, box.position, box.size.y, 1, frame)
	if source.border_width_right > 0:
		_draw_edge(canvas, box.position + Vector2(box.size.x - 2, 0), box.size.y, -1, frame)


static func _draw_plate(canvas: RID, box: Rect2, color: Color) -> void:
	_draw_rect(canvas, box.position + Vector2(0, 4), box.size - Vector2(0, 8), color)
	_draw_rect(canvas, box.position + Vector2(2, 2), Vector2(box.size.x - 4, 2), color)
	_draw_rect(canvas, box.position + Vector2(2, box.size.y - 4), Vector2(box.size.x - 4, 2), color)
	_draw_rect(canvas, box.position + Vector2(4, 0), Vector2(box.size.x - 8, 2), color)
	_draw_rect(canvas, box.position + Vector2(4, box.size.y - 2), Vector2(box.size.x - 8, 2), color)


static func _draw_edge(canvas: RID, at: Vector2, height: float, side: int, color: Color) -> void:
	_draw_rect(canvas, at + Vector2(0, 4), Vector2(2, height - 8), color)
	_draw_rect(canvas, at + Vector2(side * 2, 2), Vector2(2, 2), color)
	_draw_rect(canvas, at + Vector2(side * 2, height - 4), Vector2(2, 2), color)


static func _draw_rect(canvas: RID, at: Vector2, size: Vector2, color: Color) -> void:
	RenderingServer.canvas_item_add_rect(canvas, Rect2(at, size), color)
