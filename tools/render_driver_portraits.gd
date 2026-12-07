extends SceneTree
## Renders the driver portrait atlas that ui/driver_portraits.gd cuts up: one
## head-and-shoulders portrait per driver, posed in the race kart so every portrait matches
## what races show. Rerun it on a GPU renderer after a driver model or the roster changes:
##
##   godot --path . --script tools/render_driver_portraits.gd
##
## Pass `-- --out=res://build/portraits.png` to write somewhere else for a look first, and
## `--only=7,12` to render just those drivers into it. `--hard-exit` ends the process as soon
## as the atlas is written, for software renderers whose shutdown can hang.
## Headless runs have no renderer, so they stop without writing.

const DriverRoster := preload("res://racing/driver_roster.gd")
const KartCatalog := preload("res://racing/kart_catalog.gd")
const Kart := preload("res://racing/kart.gd")
const Portraits := preload("res://ui/driver_portraits.gd")
const ROUTE := [Vector3(0, 0, -12), Vector3(0, 0, 12), Vector3(12, 0, 12)]
## Each portrait renders at this multiple of the cell size, then shrinks to the cell.
const SUPERSAMPLE := 2
## A short telephoto from the driver's front right, a little above the eyes.
const FOV := 22.0
const YAW := 0.42
const PITCH := 0.13
## The head's share of the portrait height. The rest shows the collar and shoulders.
const HEAD_FILL := 0.62
## How far the framing drops below the head centre, as a share of the head height. This
## leaves a small margin over the head and shows more of the shoulders.
const DROP := 0.2
const SETTLE_FRAMES := 3
## Steps of the stopped idle the driver settles through before the shot.
const IDLE_STEPS := 30

var _view: SubViewport
var _camera: Camera3D
var _lights: Array[DirectionalLight3D] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() == "dummy":
		push_error("Driver portraits need a GPU renderer; run without --headless.")
		quit(1)
		return
	var out := Portraits.ATLAS_PATH
	var only: Array[int] = []
	var hard_exit := false
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
		elif argument == "--hard-exit":
			hard_exit = true
		elif argument.begins_with("--only="):
			for part in argument.trim_prefix("--only=").split(",", false):
				only.append(int(part))
	_build_stage()
	var size := Portraits.atlas_size()
	var atlas := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	var started := Time.get_ticks_msec()
	for driver in DriverRoster.TOTAL:
		if not only.is_empty() and not only.has(driver):
			continue
		var portrait := await _portrait(driver)
		if portrait == null:
			push_error("No portrait rendered for driver %d" % driver)
			quit(1)
			return
		# The bust is cut off by the bottom of the frame. Raise it by the gutter so a clear band
		# separates it from the portrait below; the framing leaves the headroom for that.
		if portrait.get_used_rect().position.y < Portraits.GUTTER * 2:
			push_error("Driver %d's portrait leaves no headroom for the gutter; raise DROP" % driver)
		var cell := Portraits.region_for(driver)
		atlas.blit_rect(portrait, Rect2i(0, Portraits.GUTTER, Portraits.CELL, Portraits.CELL - Portraits.GUTTER),
			Vector2i(cell.position))
		print("Portrait %d/%d %s at %.1f s" % [driver + 1, DriverRoster.TOTAL, DriverRoster.name_for(driver),
			(Time.get_ticks_msec() - started) / 1000.0])
	var error := atlas.save_png(ProjectSettings.globalize_path(out))
	if error != OK:
		push_error("Could not write %s (error %d)" % [out, error])
		quit(1)
		return
	print("Driver portraits: %dx%d atlas -> %s" % [size.x, size.y, out])
	if hard_exit:
		OS.kill(OS.get_process_id())
	quit(0)


func _build_stage() -> void:
	_view = SubViewport.new()
	_view.size = Vector2i.ONE * Portraits.CELL * SUPERSAMPLE
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_view)
	var stage := WorldEnvironment.new()
	stage.environment = Environment.new()
	stage.environment.background_mode = Environment.BG_CLEAR_COLOR
	stage.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	stage.environment.ambient_light_color = Color("#d9dce6")
	stage.environment.ambient_light_energy = 0.5
	stage.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	stage.environment.tonemap_exposure = 1.1
	_view.add_child(stage)
	# Key from the camera's upper left, a cool fill from its right and a rim from behind.
	for setup: Array in [[Color("#fff1dc"), 1.55, true], [Color("#c7dcff"), 0.55, false], [Color("#ffffff"), 1.3, false]]:
		var light := DirectionalLight3D.new()
		light.light_color = setup[0]
		light.light_energy = setup[1]
		light.shadow_enabled = setup[2]
		light.directional_shadow_max_distance = 6.0
		_view.add_child(light)
		_lights.append(light)
	_camera = Camera3D.new()
	_camera.fov = FOV
	_camera.near = 0.05
	_camera.far = 30.0
	_view.add_child(_camera)
	_camera.make_current()


func _portrait(driver: int) -> Image:
	var kart := Kart.new()
	_view.add_child(kart)
	var paint: Color = KartCatalog.TEAM_COLORS[driver % KartCatalog.TEAM_COLORS.size()]
	kart.setup(PackedVector3Array(ROUTE), 0, paint, false, 0, KartCatalog.SIGNATURE_WHEEL, driver, KartCatalog.TEAM_KART)
	kart.position = Vector3.ZERO
	kart.rotation = Vector3.ZERO
	for i in IDLE_STEPS:
		kart.animate_stopped(1.0 / IDLE_STEPS)
	var driver_root: Node3D = kart._driver
	var head: Node3D = kart._helmet
	# Only the driver sits for the portrait: the steering wheel and bodywork would cut across
	# the chest.
	for node in kart.find_children("*", "GeometryInstance3D", true, false):
		var geometry := node as GeometryInstance3D
		if not driver_root.is_ancestor_of(geometry):
			geometry.visible = false
	var bounds := _bounds(head)
	if bounds.size == Vector3.ZERO:
		kart.queue_free()
		return null
	_frame(bounds)
	for i in SETTLE_FRAMES:
		await RenderingServer.frame_post_draw
	var image := _view.get_texture().get_image()
	kart.queue_free()
	await process_frame
	if image == null or image.is_empty():
		return null
	image.convert(Image.FORMAT_RGBA8)
	# Shrink while the colour is still premultiplied, so edges blend against nothing.
	image.resize(Portraits.CELL, Portraits.CELL, Image.INTERPOLATE_LANCZOS)
	_unpremultiply(image)
	return image


## The world-space box around every visible mesh under [param node].
func _bounds(node: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for child in node.find_children("*", "GeometryInstance3D", true, false):
		var geometry := child as GeometryInstance3D
		if not geometry.is_visible_in_tree():
			continue
		var local := geometry.get_aabb()
		if local.size == Vector3.ZERO:
			continue
		var world := geometry.global_transform * local
		box = world if first else box.merge(world)
		first = false
	return box


## Aims the camera and the lights at the head inside [param bounds]. The head faces +z.
func _frame(bounds: AABB) -> void:
	var height := maxf(bounds.size.y, maxf(bounds.size.x, bounds.size.z) * 0.9)
	var target := bounds.get_center() - Vector3.UP * height * DROP
	var span := height / HEAD_FILL
	var distance := span * 0.5 / tan(deg_to_rad(FOV) * 0.5)
	var toward := Vector3(sin(YAW) * cos(PITCH), sin(PITCH), cos(YAW) * cos(PITCH))
	_camera.position = target + toward * distance
	_camera.look_at(target, Vector3.UP)
	var forward := -_camera.global_basis.z
	var right := _camera.global_basis.x
	var up := _camera.global_basis.y
	var offsets := [-right * 0.75 + up * 0.85 - forward * 0.9, right * 0.95 + up * 0.1 - forward * 0.7,
		up * 0.7 + forward * 1.1 + right * 0.45]
	for i in _lights.size():
		var from: Vector3 = offsets[i]
		_lights[i].global_basis = Basis.looking_at(-from.normalized(), Vector3.UP if absf(from.normalized().y) < 0.98 else Vector3.FORWARD)


## The viewport resolves against a clear, transparent black, so edge pixels carry
## premultiplied colour. Dividing by alpha gives the straight colour PNG and the importer
## expect, so the edges do not darken into a fringe over light panels.
func _unpremultiply(image: Image) -> void:
	var data := image.get_data()
	for i in range(0, data.size(), 4):
		var alpha := data[i + 3]
		if alpha == 0 or alpha == 255:
			continue
		for c in 3:
			data[i + c] = mini(255, roundi(data[i + c] * 255.0 / alpha))
	image.set_data(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8, data)
