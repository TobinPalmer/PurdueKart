extends SceneTree
## The driver portrait atlas must hold a whole portrait for every driver, in the cells
## ui/driver_portraits.gd cuts, and nothing past the roster.

const DriverRoster := preload("res://racing/driver_roster.gd")
const Portraits := preload("res://ui/driver_portraits.gd")
## A head-and-shoulders portrait covers well over this share of its cell.
const MIN_COVER := 0.15


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var failures := 0
	# Read the source PNG: headless runs keep no pixels for imported textures.
	var atlas := Image.load_from_file(ProjectSettings.globalize_path(Portraits.ATLAS_PATH))
	if atlas == null or atlas.is_empty():
		push_error("Missing driver portrait atlas %s" % Portraits.ATLAS_PATH)
		quit(1)
		return
	if atlas.get_size() != Portraits.atlas_size():
		push_error("Portrait atlas is %s; the roster needs %s" % [atlas.get_size(), Portraits.atlas_size()])
		quit(1)
		return
	atlas.convert(Image.FORMAT_RGBA8)
	var seen := {}
	for driver in DriverRoster.TOTAL:
		var driver_name := DriverRoster.name_for(driver)
		var region := Portraits.region_for(driver)
		var portrait := atlas.get_region(Rect2i(region))
		var cover := _cover(portrait)
		if cover < MIN_COVER:
			push_error("%s's portrait covers only %d%% of its cell" % [driver_name, roundi(cover * 100.0)])
			failures += 1
		# The framing leaves headroom, so a portrait that crowds its cell's edges means the
		# camera or the head moved. The gutter also keeps mipmaps from bleeding neighbours in.
		var used := portrait.get_used_rect()
		var inner := Rect2i(Vector2i.ONE * Portraits.GUTTER, Vector2i.ONE * (Portraits.CELL - Portraits.GUTTER * 2))
		if used.size == Vector2i.ZERO or not inner.encloses(used):
			push_error("%s's portrait reaches into its cell's %d-pixel gutter (%s)" % [driver_name,
				Portraits.GUTTER, used])
			failures += 1
		var key := hash(portrait.get_data())
		if seen.has(key):
			push_error("%s's portrait repeats %s's" % [driver_name, seen[key]])
			failures += 1
		seen[key] = driver_name
		var texture := Portraits.texture_for(driver)
		if texture.atlas == null or texture.region != region:
			push_error("%s's portrait texture does not cut its atlas cell" % driver_name)
			failures += 1
	var cells := (atlas.get_width() / Portraits.CELL) * (atlas.get_height() / Portraits.CELL)
	for cell in range(DriverRoster.TOTAL, cells):
		var spare := Rect2i((cell % Portraits.COLUMNS) * Portraits.CELL, (cell / Portraits.COLUMNS) * Portraits.CELL,
			Portraits.CELL, Portraits.CELL)
		if not atlas.get_region(spare).is_invisible():
			push_error("Portrait atlas cell %d is past the roster but not empty" % cell)
			failures += 1
	if failures == 0:
		print("Driver portrait checks passed (%d portraits)" % DriverRoster.TOTAL)
	quit(0 if failures == 0 else 1)


## The share of [param portrait]'s pixels that are mostly opaque.
func _cover(portrait: Image) -> float:
	var data := portrait.get_data()
	var opaque := 0
	for i in range(3, data.size(), 4):
		if data[i] > 128:
			opaque += 1
	return opaque / float(portrait.get_width() * portrait.get_height())
