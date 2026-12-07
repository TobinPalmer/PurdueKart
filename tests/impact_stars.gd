extends SceneTree
## An item hit flings a short burst of stars on every peer: one burst per hit even when
## a LAN guest shows the same hit twice, none for a blocked hit, and nothing left drawing
## once the burst is over.

const ImpactStars := preload("res://racing/impact_stars.gd")
const ItemField := preload("res://racing/item_field.gd")

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failures += 1


func _run() -> void:
	_burst_lifecycle()
	_capacity()
	_item_field()
	await process_frame
	quit(int(_failures > 0))


func _burst_lifecycle() -> void:
	var parent := Node3D.new()
	root.add_child(parent)
	var hit := Vector3(4.0, 0.62, -3.0)
	ImpactStars.burst(parent, hit, true)
	ImpactStars.burst(parent, Vector3.INF)
	_check(not parent.has_node(^"ImpactStars"), "A blocked or invalid hit makes no stars")

	ImpactStars.burst(parent, hit)
	var stars := parent.get_node_or_null(^"ImpactStars") as ImpactStars
	_check(stars != null and stars.active_bursts() == 1 and stars.visible
		and stars.multimesh.visible_instance_count == ImpactStars.STARS and stars.is_processing(),
		"A hit flings one burst of stars")
	_check(stars.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		and stars.multimesh.mesh.get_surface_count() == 2,
		"The stars reuse the dizzy star and glow and cast no shadow")
	ImpactStars.burst(parent, hit + Vector3(0.8, 0.0, 0.5))
	_check(stars.active_bursts() == 1, "The same hit shown again moments later adds no second burst")
	ImpactStars.burst(parent, hit + Vector3(6.0, 0.0, 0.0))
	_check(stars.active_bursts() == 2 and stars.multimesh.visible_instance_count == 2 * ImpactStars.STARS,
		"A hit somewhere else gets its own burst")

	var age := 0.2
	stars.advance(age)
	_check(stars._bursts[0].point == hit and is_equal_approx(stars._bursts[0].age, age),
		"A burst keeps its hit point as it ages")
	# The headless renderer keeps no multimesh transforms, so check the placement itself.
	var nearest := INF
	var smallest := INF
	var lowest := INF
	for s in ImpactStars.STARS:
		var placed := ImpactStars.star_transform(hit, 0.7, s, age)
		nearest = minf(nearest, Vector2(placed.origin.x - hit.x, placed.origin.z - hit.z).length())
		smallest = minf(smallest, placed.basis.get_scale().x)
		lowest = minf(lowest, placed.origin.y)
	_check(nearest > 0.5 and smallest > 0.5 and lowest > hit.y, "The stars fly up and out from the hit at full size")
	_check(ImpactStars.star_transform(hit, 0.7, 0, 0.0).basis.get_scale().x < 0.01
		and ImpactStars.star_transform(hit, 0.7, 0, ImpactStars.LIFETIME).basis.get_scale().x < 0.01,
		"A star pops in from nothing and shrinks away to nothing")

	stars.advance(ImpactStars.MATCH_TIME + 0.01 - age)
	age = ImpactStars.MATCH_TIME + 0.01
	ImpactStars.burst(parent, hit)
	_check(stars.active_bursts() == 3, "A later hit in the same place gets a fresh burst")
	stars.advance(ImpactStars.LIFETIME - 0.01 - age)
	_check(stars.active_bursts() == 3, "Bursts last their whole lifetime")
	stars.advance(0.02)
	_check(stars.active_bursts() == 1, "The first bursts end after their lifetime")
	stars.advance(ImpactStars.LIFETIME)
	_check(stars.active_bursts() == 0 and not stars.visible and stars.multimesh.visible_instance_count == 0
		and not stars.is_processing(), "Spent stars hide and stop updating")
	parent.free()


func _capacity() -> void:
	var parent := Node3D.new()
	root.add_child(parent)
	for i in ImpactStars.MAX_BURSTS + 3:
		ImpactStars.burst(parent, Vector3(i * 5.0, 0.62, 0.0))
	var stars := parent.get_node(^"ImpactStars") as ImpactStars
	_check(stars.active_bursts() == ImpactStars.MAX_BURSTS
		and stars.multimesh.visible_instance_count <= stars.multimesh.instance_count,
		"Bursts beyond the cap retire the oldest")
	_check(parent.get_child_count() == 1, "Every burst shares one multimesh")
	parent.free()


func _item_field() -> void:
	var field := ItemField.new()
	root.add_child(field)
	field.show_impact(Vector3(0.0, 0.0, 2.0), ItemField.Kind.STRAIGHT)
	var stars := field.get_node_or_null(^"ImpactStars") as ImpactStars
	_check(stars != null and stars.active_bursts() == 1, "An item impact flings stars")
	field.show_impact(Vector3(10.0, 0.0, 2.0), ItemField.Kind.STRAIGHT, true)
	_check(stars.active_bursts() == 1, "A blocked impact flings none")
	# A guest's stagger burst and the host's cue for the same hit show one burst between them.
	field.show_stagger(Vector3(20.0, 0.0, 0.0))
	field.show_impact(Vector3(20.6, 0.0, 0.4), ItemField.Kind.FORWARD_SEEKER)
	_check(stars.active_bursts() == 2, "A stagger and its cue share one burst")
	field.clear()
	stars.advance(ImpactStars.LIFETIME)
	_check(not stars.visible, "Stars left after a course reset run out on their own")
	field.free()
