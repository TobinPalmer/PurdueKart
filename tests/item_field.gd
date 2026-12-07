extends SceneTree

const ItemField = preload("res://racing/item_field.gd")
const Kind = ItemField.Kind

class TestKart extends Node3D:
	var finished := false
	var progress := 0.0

var _field: Node3D
var _hits: Array = []
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_field = ItemField.new()
	root.add_child(_field)
	_field.hit.connect(_record_hit)
	_straight()
	_graded_projectile()
	_ricochet()
	_seekers()
	_shell_proximity()
	_leader_counters()
	_areas()
	_return_disc()
	_snapshots()
	_impact_cues()
	_detonation_cues()
	if _failures == 0:
		print("Item field checks passed")
	quit(0 if _failures == 0 else 1)


func _graded_projectile() -> void:
	_field.configure_route(PackedVector3Array([
		Vector3.ZERO, Vector3(0.0, 12.0, 36.0), Vector3(30.0, 12.0, 36.0), Vector3(30.0, 0.0, 0.0)
	]))
	_field.spawn(Kind.STRAIGHT, 0, Vector3(0.0, 1.0, 3.0), Vector3.BACK)
	_field.advance(0.25, [])
	var rows: PackedVector4Array = _field.presentation_snapshot()
	_expect(rows.size() == 2 and is_equal_approx(rows[0].y, 4.0),
		"A straight shot follows the road grade")
	_field.clear()
	_field.configure_route(PackedVector3Array())


func _straight() -> void:
	_reset()
	var owner := _kart(Vector3.ZERO)
	var crossing := _kart(Vector3(-4.0, 0, 9.0))
	var tied := _kart(crossing.position)
	var finished := _kart(Vector3(0, 0, 4))
	finished.finished = true
	var slots := [owner, crossing, tied, finished, null]
	var start := ItemField.capture_positions(slots)
	crossing.position.x = 4.0
	tied.position.x = 4.0
	var id: int = _field.spawn(Kind.STRAIGHT, 0, Vector3.ZERO, Vector3.BACK)
	_field.advance(0.5, slots, start)
	_expect(_hit_slots() == [1] and _hits[0].id == id, "Straight shot sweeps moving karts, skips owner and finished slots, and breaks ties by slot")
	_expect(_field.presentation_snapshot().is_empty(), "Straight shot is consumed")

	_reset()
	var target := _kart(Vector3(0, 0, 14))
	var earlier := _kart(Vector3(20, 0, 4))
	var later_id: int = _field.spawn(Kind.STRAIGHT, 0, Vector3.ZERO, Vector3.BACK)
	var earlier_id: int = _field.spawn(Kind.STRAIGHT, 0, Vector3(20, 0, 0), Vector3.BACK)
	_field.advance(0.5, [null, target, earlier])
	_expect(_hits.size() == 2 and _hits[0].id == earlier_id and _hits[1].id == later_id, "Hits across effects are emitted in contact-time order")


func _ricochet() -> void:
	_reset()
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://map/campus_layout.json"))
	for course in layout.routes:
		var route := PackedVector3Array()
		for point in course:
			route.append(Vector3(point[0], 0.0, point[1]))
		_field.configure_route(route)
		var center := route[1].lerp(route[2], 0.5)
		var tangent := route[1].direction_to(route[2])
		var across := tangent.cross(Vector3.UP)
		var target := _kart(center + tangent * 4.75)
		var direction := (across * 2.0 + tangent).normalized()
		_field.spawn(Kind.STRAIGHT, 0, center, direction)
		_field.advance(0.40, [null, target])
		_expect(_hits.is_empty() and _field.presentation_snapshot().is_empty(), "Straight shot stops at the campus rail")
		_field.spawn(Kind.RICOCHET, 0, center, direction)
		_field.advance(0.40, [null, target])
		_expect(_hit_slots() == [1], "Ricochet tests the reflected leg against karts on the same tick")
		_hits.clear()
		var owner := _kart(center)
		_field.spawn(Kind.RICOCHET, 0, center, across)
		_field.advance(1.0, [owner])
		_expect(_hits.is_empty() and _field.presentation_snapshot().is_empty(),
			"Ricochet passes through its owner after bouncing and exhausts its bounce budget")

		var leader := _kart(route[43], 80.0)
		var launch := route[10]
		var forward := launch.direction_to(route[11])
		_field.spawn(Kind.LEADER_SEEKER, 0, launch, forward)
		for _tick in 350:
			_field.advance(1.0 / 60.0, [null, leader])
		_expect(_hit_slots() == [1], "Warned seeker follows the campus route around a corner")
		_hits.clear()


func _seekers() -> void:
	_reset()
	var offset := _kart(Vector3(4, 0, 14))
	var behind := _kart(Vector3(0, 0, -6))
	_field.spawn(Kind.FORWARD_SEEKER, 0, Vector3.ZERO, Vector3.BACK)
	_field.advance(1.0 / 60.0, [null, offset, behind])
	_expect(_field.warning_kind(1) == Kind.FORWARD_SEEKER and _field.warning_kind(2) == -1,
		"Route Finder warns only the kart it is tracking")
	for _tick in 30:
		_field.advance(1.0 / 60.0, [null, offset, behind])
	_expect(_hit_slots() == [1], "Forward seeker turns toward an off-axis target in its cone")
	_expect(_field.warning_kind(1) == -1, "A seeker hit clears the warning")

	_reset()
	_field.spawn(Kind.FORWARD_SEEKER, 0, Vector3.ZERO, Vector3.BACK)
	_field.spawn(Kind.LEADER_SEEKER, 0, Vector3.ZERO)
	_field.advance(0.1, [null, offset])
	_expect(_field.warning_kind(1) == Kind.LEADER_SEEKER, "Lead Signal takes priority over Route Finder")
	offset.position = Vector3(0, 0, 100)
	_field.advance(0.1, [null, offset])
	var chase_rows: PackedVector4Array = _field.presentation_snapshot()
	_expect(chase_rows.size() == 4 and chase_rows[1].w == -2.0 and chase_rows[3].w == 1.0,
		"Route Finder drops its lock when the target leaves range")

	_reset()
	var rival := _kart(Vector3(0, 0, 8), 50.0)
	var leader := _kart(Vector3(0, 0, 20), 120.0)
	var tied := _kart(Vector3(0, 0, 24), 120.0)
	var slots := [null, rival, leader, tied]
	var id: int = _field.spawn(Kind.LEADER_SEEKER, 0, Vector3.ZERO)
	_field.advance(0.25, slots)
	var warning: PackedVector4Array = _field.presentation_snapshot()
	_expect(warning.size() == 2 and int(warning[0].w) == id and warning[0].z == 20.0 and warning[1].w == 2.0, "Leader warning identifies the highest progress and breaks ties by slot")
	rival.progress = 130.0
	leader.position.z = 19.0
	_field.advance(0.75, slots)
	warning = _field.presentation_snapshot()
	_expect(_hits.is_empty() and warning[0].z == 19.0 and warning[1].w == 2.0, "Warning follows the locked leader through a pass and deals no damage")
	_field.advance(0.15, slots)
	for _tick in 45:
		_field.advance(1.0 / 60.0, slots)
	_expect(_hit_slots() == [2], "Warned seeker launches after its lead time and strikes the locked kart")

	_reset()
	_field.spawn(Kind.LEADER_SEEKER, 0, Vector3.ZERO)
	_field.advance(0.2, slots)
	rival.finished = true
	_field.advance(0.2, slots)
	_expect(_field.presentation_snapshot().is_empty() and _hits.is_empty(), "A seeker expires when its warned target finishes")


func _shell_proximity() -> void:
	_reset()
	var guest := ItemField.new(true)
	root.add_child(guest)
	_field.spawn(Kind.RICOCHET, 2, Vector3(0, 0, -15), Vector3.BACK)
	_field.advance(0.01, [])
	var rows: PackedVector4Array = _field.presentation_snapshot()
	_expect(guest.apply_presentation_snapshot(rows), "Green shells send ownership in their visual snapshots")
	for field in [_field, guest]:
		_expect(field.shell_warning(1, Vector3.ZERO, Vector3.ZERO) == Kind.RICOCHET,
			"A nearby green shell closing on the kart warns on host and guest")
		_expect(field.shell_warning(2, Vector3.ZERO, Vector3.ZERO) < 0,
			"The thrower never sees a warning for their own green shell")
		_expect(field.shell_warning(1, Vector3(0, 0, 20), Vector3.ZERO) < 0
			and field.shell_warning(1, Vector3(6, 0, 0), Vector3.ZERO) < 0
			and field.shell_warning(1, Vector3(0, 6, 0), Vector3.ZERO) < 0
			and field.shell_warning(1, Vector3(0, 0, -16), Vector3.ZERO) < 0
			and field.shell_warning(1, Vector3.ZERO, Vector3.BACK * 30) < 0,
			"Distant, off-line, other-level, receding and slowly closing shells stay quiet")
	rows[1].w -= 1.0
	_expect(not guest.apply_presentation_snapshot(rows), "A green shell cannot report a locked target")

	_reset()
	var rival := _kart(Vector3(5, 0, 15), 50.0)
	_field.spawn(Kind.FORWARD_SEEKER, 0, Vector3.ZERO, Vector3.BACK)
	_field.advance(0.01, [null, rival])
	_expect(guest.apply_presentation_snapshot(_field.presentation_snapshot())
		and guest.shell_warning(1, rival.position, Vector3.ZERO) == Kind.FORWARD_SEEKER,
		"A nearby red shell warns its target even before turning onto a direct collision course")
	_field.spawn(Kind.LEADER_SEEKER, 0, Vector3.ZERO)
	_field.advance(0.01, [null, rival])
	_expect(guest.apply_presentation_snapshot(_field.presentation_snapshot())
		and guest.shell_warning(1, rival.position, Vector3.ZERO) == Kind.LEADER_SEEKER,
		"A locked Blue Shell takes priority over a nearby red shell")
	_expect(guest.minimap_items().size() == 2 and guest.minimap_items() == _field.minimap_items(),
		"Host and guest share item minimap markers")
	guest.apply_presentation_snapshot(PackedVector4Array())
	_expect(guest.minimap_items().is_empty() and guest.shell_warning(1, rival.position, Vector3.ZERO) < 0,
		"Removing the corresponding effects clears map items and alerts")
	guest.free()


func _leader_counters() -> void:
	_reset()
	var leader := _kart(Vector3(0, 0, 40), 120.0)
	var slots := [null, leader]
	_field.spawn(Kind.LEADER_SEEKER, 0, Vector3.ZERO)
	_field.advance(0.25, slots)
	_expect(not _field.dodge_leader_shell(1), "A Mushroom used during the early warning cannot dodge")
	_field.spawn_sweep(1, leader.position)
	_field.advance(1.0, slots)
	_expect(_field.warning_kind(1) == Kind.LEADER_SEEKER, "An early horn cannot clear the warning marker")
	leader.position = Vector3(50.0, 12.0, 100.0)
	_field.advance(0.5, slots)
	_expect(_hit_slots() == [1], "Moving off the old line or jumping cannot shake a locked shell")

	_reset()
	leader = _kart(Vector3(0, 0, 40), 120.0)
	slots = [null, leader]
	_field.spawn(Kind.LEADER_SEEKER, 0, Vector3.ZERO)
	_field.advance(ItemField.LEADER_IMPACT_TIME - 0.015, slots)
	_field.spawn_sweep(1, leader.position)
	_field.advance(0.03, slots)
	_expect(_hits.is_empty() and _field.warning_kind(1) == -1,
		"A horn released on the impact tick destroys the descending shell")

	_reset()
	leader = _kart(Vector3(0, 0, 40), 120.0)
	slots = [null, leader]
	_field.spawn(Kind.LEADER_SEEKER, 0, Vector3.ZERO)
	_field.advance(ItemField.LEADER_IMPACT_TIME - ItemField.LEADER_DODGE_WINDOW - 0.01, slots)
	_expect(not _field.dodge_leader_shell(0, 0.02) and _field.dodge_leader_shell(1, 0.02),
		"Only the locked racer can dodge with a Mushroom timed for the final approach")
	_field.advance(0.25, slots)
	_expect(_hits.is_empty() and _field.warning_kind(1) == -1, "A timed dodge removes the incoming shell")


func _areas() -> void:
	_reset()
	var owner := _kart(Vector3.ZERO)
	var target := _kart(Vector3(5, 0, 0))
	var slots := [owner, target]
	_field.spawn(Kind.TRAP, 0, Vector3.ZERO)
	_field.advance(ItemField.TRAP_ARM_TIME, slots)
	_expect(_hits.is_empty(), "Trap arms without hitting its protected owner")
	_field.advance(0.01, slots)
	_expect(_hits.is_empty(), "Trap still respects the full owner grace after arming")
	var start := ItemField.capture_positions(slots)
	target.position.x = -5
	_field.advance(0.02, slots, start)
	_expect(_hit_slots() == [1] and _field.presentation_snapshot().is_empty(), "Armed trap catches a moving kart and is consumed")

	_reset()
	_field.spawn(Kind.TRAP, 0, Vector3.ZERO)
	_field.advance(ItemField.OWNER_GRACE + 0.01, [owner])
	_expect(_hit_slots() == [0], "Owner becomes eligible after the grace period")

	_reset()
	target.position.x = 7
	var second := _kart(Vector3(-4, 0, 0))
	var late := _kart(Vector3(7, 0, 0))
	slots = [null, target, second, late]
	_field.spawn(Kind.TIMED_BLAST, 0, Vector3.ZERO)
	_field.advance(0.9, slots)
	_expect(_hits.is_empty(), "Timed blast has no contact before the fuse")
	start = ItemField.capture_positions(slots)
	target.position.x = -7
	_field.advance(0.2, slots, start)
	_expect(_hit_slots() == [1, 2], "Blast tests every kart at the interpolated fuse time")
	late.position.x = 0
	_field.advance(0.1, slots)
	_expect(_hit_slots() == [1, 2], "Blast afterglow cannot deal damage")

	_reset()
	target.position.x = 4
	second.position.x = -7
	_field.spawn(Kind.RADIUS_SWEEP, 0, Vector3.ZERO)
	_field.advance(0.22, [null, target, second])
	_expect(_hit_slots() == [1], "Sweep reaches the nearer target first")
	_field.advance(0.55, [null, target, second])
	_expect(_hit_slots() == [1, 2] and _field.presentation_snapshot().is_empty(), "Sweep grows, hits each target once, and expires")


func _return_disc() -> void:
	_reset()
	var owner := _kart(Vector3.ZERO)
	var target := _kart(Vector3(0.0, 0.0, 8.0))
	_field.spawn(Kind.RETURN_DISC, 0, Vector3.ZERO, Vector3.BACK)
	for _tick in 65:
		_field.advance(1.0 / 60.0, [owner, target])
	_expect(_hit_slots() == [1], "Return disc passes through a rival, hits once and returns to its owner")
	_expect(_field.presentation_snapshot().is_empty(), "Catching the disc removes it from the field")
	_field.spawn(Kind.TRAP, 1, Vector3(1.0, 0.0, 0.0))
	_field.spawn(Kind.TRAP, 1, Vector3(15.0, 0.0, 0.0))
	var sweep: int = _field.spawn(Kind.RADIUS_SWEEP, 0, Vector3.ZERO)
	_field.clear_hazards(Vector3.ZERO, ItemField.SWEEP_RADIUS, sweep)
	_field.advance(0.4, [owner, target])
	var rows: PackedVector4Array = _field.presentation_snapshot()
	_expect(rows.size() == 4 and rows[0].x == 15.0, "Sweep clears nearby hazards and preserves distant ones")


func _snapshots() -> void:
	_reset()
	var guest := ItemField.new(true)
	root.add_child(guest)
	guest.hit.connect(_record_hit)
	var target := _kart(Vector3(0, 0, 4))
	var id: int = _field.spawn(Kind.TRAP, 0, Vector3.ZERO)
	_field.advance(0.1, [])
	var rows: PackedVector4Array = _field.presentation_snapshot()
	_expect(ItemField.validate_presentation_snapshot(rows) and guest.apply_presentation_snapshot(rows), "Guest accepts host presentation rows")
	var visual: Node3D = guest.get_child(0)
	_field.advance(0.02, [])
	_expect(guest.apply_presentation_snapshot(_field.presentation_snapshot()) and guest.get_child(0) == visual, "Guest reuses the visual for the same ID")
	_expect(guest.spawn(Kind.TRAP, 0, Vector3.ZERO) == 0 and not _field.apply_presentation_snapshot(rows), "Host and guest operations are role guarded")
	guest.advance(10.0, [null, target])
	_expect(_hits.is_empty() and visual.visible, "Guest never advances hit physics")

	var malformed := rows.duplicate()
	malformed[0].x = NAN
	_expect(not guest.apply_presentation_snapshot(malformed) and visual.visible, "Invalid snapshot is rejected atomically")
	malformed = rows.duplicate()
	malformed[1].x = 100
	_expect(not ItemField.validate_presentation_snapshot(malformed), "Unknown kind is rejected")
	malformed = rows.duplicate()
	malformed[1].w = 1
	_expect(not ItemField.validate_presentation_snapshot(malformed), "Traps cannot warn a driver slot")
	malformed = rows + rows
	_expect(not ItemField.validate_presentation_snapshot(malformed), "Duplicate IDs are rejected")
	_expect(not ItemField.validate_presentation_snapshot([]) and not ItemField.validate_presentation_snapshot(rows.slice(0, 1)), "Wrong snapshot type and partial rows are rejected")

	var moved := rows.duplicate()
	moved[0].x += 2.0
	var old_x := visual.global_position.x
	_expect(guest.apply_presentation_snapshot(moved), "Guest accepts a moved item")
	guest._process(1.0 / 60.0)
	_expect(visual.global_position.x > old_x and visual.global_position.x < moved[0].x,
		"Visual motion interpolates between snapshots without altering the hit state")

	_expect(guest.apply_presentation_snapshot(PackedVector4Array()) and not visual.visible, "Empty snapshot hides prior visuals")
	_field.clear()
	_expect(_field.spawn(Kind.TRAP, 0, Vector3(1, 0, 0)) > id, "IDs stay unique after clear")
	_expect(guest.apply_presentation_snapshot(_field.presentation_snapshot()) and guest.get_child(0) == visual and visual.visible, "Guest pools the removed visual by kind")

	_reset()
	for kind in Kind.values():
		_field.spawn(kind, 0, Vector3.ZERO, Vector3.BACK)
	target.position.z = 90.0
	_field.advance(0.1, [null, target])
	_expect(guest.apply_presentation_snapshot(_field.presentation_snapshot()), "Guest builds every visual kind, including the leader warning")
	_expect(guest.blue_shell_positions() == PackedVector3Array([target.position])
		and _field.blue_shell_positions() == guest.blue_shell_positions(),
		"Host and guest display the same Blue Shell minimap position")
	var seeker := _visible_seeker(guest)
	_expect(seeker != null and seeker.get_node("Warning").visible and not seeker.get_node("Body").visible, "Warning reticle is visible during lead time")
	_field.advance(ItemField.LEADER_WARNING - 0.1, [null, target])
	_expect(guest.apply_presentation_snapshot(_field.presentation_snapshot()), "Guest accepts the launched visual phase")
	_expect(seeker != null and seeker == _visible_seeker(guest) and not seeker.get_node("Warning").visible and seeker.get_node("Body").visible, "Leader launch reuses the warning node for the projectile")
	_expect(guest.warning_kind(1) == Kind.LEADER_SEEKER, "The guest HUD stays warned after the reticle disappears")
	_field.clear()
	target.position.z = 20.0
	_field.spawn(Kind.FORWARD_SEEKER, 0, Vector3.ZERO, Vector3.BACK)
	_field.advance(0.1, [null, target])
	_expect(guest.apply_presentation_snapshot(_field.presentation_snapshot())
		and guest.warning_kind(1) == Kind.FORWARD_SEEKER and guest.blue_shell_positions().is_empty(),
		"Guest receives the Route Finder warning and drops the expired Blue Shell marker")
	_expect(guest.apply_presentation_snapshot(PackedVector4Array()) and guest.warning_kind(1) == -1,
		"An empty snapshot clears the guest warning")
	guest.free()

	_reset()
	for kind in range(ItemField.MAX_EFFECTS):
		_expect(_field.spawn(kind % 7, 0, Vector3.ZERO) > 0, "Spawn up to the field capacity")
	_expect(_field.spawn(Kind.TRAP, 0, Vector3.ZERO) == 0, "Capacity bounds active entities")
	_field.advance(13.0, [])
	_expect(_field.presentation_snapshot().is_empty() and _field.spawn(Kind.TRAP, 0, Vector3.ZERO) > 0, "Expiry releases capacity")
	_expect(_field.spawn(-1, 0, Vector3.ZERO) == 0 and _field.spawn(Kind.STRAIGHT, 0, Vector3.ZERO, Vector3.ZERO) == 0, "Invalid kind and direction are rejected")


func _impact_cues() -> void:
	_reset()
	_field.show_impact(Vector3.INF)
	_expect(not _field.has_node("ImpactSparks"), "Invalid impact cannot allocate a visual")
	for index in ItemField.MAX_IMPACTS + 2:
		_field.show_impact(Vector3(index, 0.0, 2.0), Kind.RICOCHET, index % 2 == 0)
	var batch := _field.get_node("ImpactSparks") as MultiMeshInstance3D
	var max_darts := ItemField.MAX_IMPACTS * ItemField.IMPACT_DARTS
	_expect(batch.multimesh.instance_count == max_darts and batch.multimesh.visible_instance_count == max_darts,
		"Multiple impacts share one capped render batch")
	var flashes := (_field.get_node("ImpactFlashes") as MultiMeshInstance3D).multimesh
	var shards := (_field.get_node("ImpactShards") as MultiMeshInstance3D).multimesh
	_expect(flashes.visible_instance_count == ItemField.MAX_IMPACTS
		and shards.visible_instance_count == ItemField.MAX_IMPACTS * ItemField.IMPACT_SHARDS,
		"Each capped impact flashes a star and breaks into shards")
	_field._process(ItemField.IMPACT_LIFETIME + 0.01)
	_expect(batch.multimesh.visible_instance_count == 0 and _field.presentation_snapshot().is_empty(),
		"Impact expiry leaves the authoritative item field untouched")
	_expect(flashes.visible_instance_count == 0 and shards.visible_instance_count == 0, "Impact shards expire too")
	_field.show_impact(Vector3.ZERO)
	_field.clear()
	_expect(batch.multimesh.visible_instance_count == 0, "Course reset also clears cosmetic impacts")

	# A shell that runs out of time breaks up where it stopped, without a hit.
	_field.spawn(Kind.RICOCHET, 0, Vector3.ZERO)
	_field.advance(0.1, [])
	var shell: Vector4 = _field.presentation_snapshot()[0]
	_field.advance(ItemField.LIFETIMES[Kind.RICOCHET], [])
	_expect(flashes.visible_instance_count == 1 and shards.visible_instance_count == ItemField.SHATTER_SHARDS
		and batch.multimesh.visible_instance_count == 0, "An expired shell breaks into shards and a puff")
	_field._process(ItemField.SHATTER_LIFETIME + 0.01)
	_expect(flashes.visible_instance_count == 0 and shards.visible_instance_count == 0, "The break-up clears itself")
	# A hit cue that lands just after the snapshot drops the shell replaces its break-up.
	_field.spawn(Kind.FORWARD_SEEKER, 0, Vector3.ZERO)
	_field.advance(0.1, [])
	shell = _field.presentation_snapshot()[0]
	_field.advance(ItemField.LIFETIMES[Kind.FORWARD_SEEKER], [])
	_field.show_impact(Vector3(shell.x, shell.y, shell.z), Kind.FORWARD_SEEKER)
	_expect(flashes.visible_instance_count == 1 and shards.visible_instance_count == ItemField.IMPACT_SHARDS,
		"A hit replaces the break-up of the shell it stopped")
	# And a shell that leaves right after its hit does not break up again.
	_field._process(ItemField.IMPACT_LIFETIME + 0.01)
	_field.spawn(Kind.RICOCHET, 0, Vector3.ZERO)
	_field.advance(0.1, [])
	shell = _field.presentation_snapshot()[0]
	_field.show_impact(Vector3(shell.x, shell.y, shell.z), Kind.RICOCHET)
	_field.advance(ItemField.LIFETIMES[Kind.RICOCHET], [])
	_expect(flashes.visible_instance_count == 1 and shards.visible_instance_count == ItemField.IMPACT_SHARDS,
		"A shell that was hit does not also break up")
	_field.spawn(Kind.STRAIGHT, 0, Vector3.ZERO)
	_field.advance(0.1, [])
	_field.clear()
	_expect(flashes.visible_instance_count == 0 and shards.visible_instance_count == 0,
		"A course reset removes live shots without breaking them up")
	# A guest's stagger and the host's cue for the same hit show one burst, whichever arrives first.
	_field.show_stagger(Vector3.ZERO)
	_field.show_impact(Vector3(0.6, 0.0, 0.4), Kind.FORWARD_SEEKER)
	_expect(flashes.visible_instance_count == 1 and shards.visible_instance_count == ItemField.IMPACT_SHARDS,
		"A hit cue replaces the stagger burst it follows")
	_field.show_stagger(Vector3(0.3, 0.0, 0.0))
	_expect(flashes.visible_instance_count == 1, "A stagger after its hit cue adds no burst")
	_field._process(ItemField.IMPACT_LIFETIME + 0.01)
	_field.show_stagger(Vector3.ZERO)
	_expect(flashes.visible_instance_count == 1, "A stagger without a cue still shows a burst")
	_field.clear()


func _detonation_cues() -> void:
	_reset()
	var cues: Array = []
	var record := func(kind: int, owner: int, point: Vector3, id: int): cues.append([kind, owner, point, id])
	_field.detonated.connect(record)
	var bomb_position := Vector3(8.0, 0.0, 5.0)
	var bomb_id: int = _field.spawn(Kind.TIMED_BLAST, 3, bomb_position)
	var armed_bomb: PackedVector4Array = _field.presentation_snapshot()
	_field.advance(ItemField.BLAST_FUSE - 0.1, [])
	_expect(cues.is_empty(), "A bomb never detonates before its fuse")
	_field.advance(0.2, [])
	_field.advance(0.2, [])
	_expect(cues == [[Kind.TIMED_BLAST, 3, bomb_position, bomb_id]],
		"A bomb detonates at its position exactly once even with no nearby karts")

	var leader := _kart(Vector3(3.0, 0.0, 10.0), 1.0)
	var shell_id: int = _field.spawn(Kind.LEADER_SEEKER, 0, Vector3.ZERO)
	_field.advance(ItemField.LEADER_IMPACT_TIME, [null, leader])
	_expect(cues.size() == 2 and cues.back() == [Kind.LEADER_SEEKER, 0, leader.position, shell_id],
		"A blue shell detonates at its target once")
	shell_id = _field.spawn(Kind.LEADER_SEEKER, 0, Vector3.ZERO)
	_field.advance(ItemField.LEADER_IMPACT_TIME - 0.1, [null, leader])
	_field.dodge_leader_shell(1)
	_field.advance(0.2, [null, leader])
	_expect(cues.size() == 3 and cues.back() == [Kind.LEADER_SEEKER, 0, leader.position, shell_id]
		and _hit_slots() == [1], "A late dodge leaves a blue shell burst without a second hit")
	_field.spawn_sweep(0, bomb_position)
	_expect(cues.size() == 4 and cues.back() == [Kind.RADIUS_SWEEP, 0, bomb_position, 0],
		"The horn starts its burst at the emitter when used")
	_field.detonated.disconnect(record)

	var guest := ItemField.new(true)
	root.add_child(guest)
	guest.show_explosion(bomb_position, Kind.TRAP)
	_expect(not guest.has_node("ItemExplosions"), "Non-explosive kinds do not create blasts")
	guest.apply_presentation_snapshot(armed_bomb)
	_expect(guest._visuals.has(bomb_id), "The guest renders the armed bomb before the fuse")
	guest.show_explosion(bomb_position, Kind.TIMED_BLAST, bomb_id)
	_expect(not guest._visuals.has(bomb_id), "The reliable detonation retires the bomb immediately")
	guest.apply_presentation_snapshot(armed_bomb)
	_expect(not guest._visuals.has(bomb_id), "A reordered snapshot cannot resurrect the detonated bomb")
	for i in ItemField.MAX_EXPLOSIONS + 1:
		guest.show_explosion(bomb_position + Vector3.RIGHT * i, Kind.TIMED_BLAST)
	var visuals := guest.get_node("ItemExplosions")
	var burst := visuals.get_child(0) as Node3D
	_expect(visuals.get_child_count() == ItemField.MAX_EXPLOSIONS and burst.global_position == bomb_position + Vector3.RIGHT,
		"Guest bursts use the authoritative point and retire the oldest at capacity")
	var flash := burst.get_child(0) as MeshInstance3D
	var initial_scale := flash.scale
	var puffs: Array[ShaderMaterial] = []
	for part in burst.get_children():
		if part is MeshInstance3D and part.material_override is ShaderMaterial \
				and part.material_override.get_shader_parameter(&"kind") != null:
			puffs.append(part.material_override)
	burst._process(0.12)
	_expect(flash.scale.x > initial_scale.x, "The initial flash expands over time")
	_expect(puffs.size() == 2 and puffs[0].get_shader_parameter(&"kind") == 0
		and puffs[1].get_shader_parameter(&"kind") == 1
		and is_equal_approx(puffs[1].get_shader_parameter(&"age"), 0.12),
		"The fireball and smoke layers use the burst clock")
	burst._process(ItemField.ItemExplosion.LIFETIME)
	_expect(burst.is_queued_for_deletion(), "An expired burst removes its visual")
	guest.clear()
	_expect(visuals.get_child_count() == 0, "Course reset clears every remaining blast")
	guest.free()


func _visible_seeker(guest: Node3D) -> Node3D:
	for visual in guest.get_children():
		if visual.visible and visual.has_node("Warning"):
			return visual
	return null


func _kart(point: Vector3, progress: float = 0.0) -> TestKart:
	var kart := TestKart.new()
	kart.position = point
	kart.progress = progress
	root.add_child(kart)
	return kart


func _reset() -> void:
	_field.clear()
	_field.configure_route(PackedVector3Array())
	_hits.clear()


func _record_hit(id: int, kind: int, owner: int, slot: int, point: Vector3) -> void:
	_hits.append({"id": id, "kind": kind, "owner": owner, "slot": slot, "point": point})


func _hit_slots() -> Array:
	var slots := []
	for record in _hits:
		slots.append(record.slot)
	return slots


func _expect(condition: bool, description: String) -> void:
	if not condition:
		_failures += 1
		push_error(description)
