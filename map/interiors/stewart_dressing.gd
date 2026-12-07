extends "res://map/interiors/interior_props.gd"
## Race-day dressing for the Stewart Center foyer. A gold terrazzo border runs
## along both lane edges, with brass stanchions and velvet ropes behind it and
## spectators packed behind them. Every prop is batched by the shared interior
## helper and clears the lane quads of the course being built.

const AREA := Rect2(11.75, 149.0, 63.5, 54.1)
const FLOOR := 0.09
const CEILING := 4.82
const STANCHION_DEPTH := 1.2
const STANCHION_STEP := 2.4
const ROWS := [1.85, 2.5, 3.15]
const ROW_ODDS := [1.0, 0.6, 0.28]
const CLUSTER_STEP := 2.9
const ROPES := ["#8e2433", "#7a1f2c"]
# Lane-edge floor border: a gold terrazzo band and a brass line, in metres
# beyond the lane edge, inside the stanchions.
const BORDER := Vector2(0.12, 0.86)
const BORDER_LINE := Vector2(0.86, 0.94)
const BORDER_COLOR := "#cdb68a"


func build(campus: Node) -> void:
	if not _begin(campus, AREA, FLOOR, 2):
		return
	_fixtures()
	for index in _chains.size():
		for side: float in [1.0, -1.0]:
			inlay_lane_band(_chains[index], side, BORDER.x, BORDER.y, Color(BORDER_COLOR), 0.5, BAND_LIFT)
			inlay_lane_band(_chains[index], side, BORDER_LINE.x, BORDER_LINE.y, Color(BRASS), 1.0, LINE_LIFT)
			_stanchion_line(_chains[index], side)
	for index in _chains.size():
		for side: float in [1.0, -1.0]:
			_spectators(_chains[index], side, index)
	_finish()


## Keeps props off the shell's pillars, benches, reading room, gallery and
## entrances.
func _fixtures() -> void:
	for x: float in [15.65, 66.35]:
		for z: float in [158.2, 173.9, 189.4, 202.0]:
			block(Rect2(x - 0.5, z - 0.5, 1.0, 1.0))
	for z: float in [158.7, 182.1, 199.5]:
		block(Rect2(12.0, z - 1.9, 1.1, 3.8))
	for x: float in [20.5, 55.8, 63.5]:
		block(Rect2(x - 2.55, 149.9, 5.1, 1.5))
	block(Rect2(34.0, 179.3, 12.0, 21.1))
	for i in 5:
		block(Rect2(73.1, 157.6 + 9.3 * i - 2.2, 2.3, 4.4))
	for i in 4:
		block(Rect2(66.9, 160.65 + 9.3 * i - 0.8, 2.7, 1.6))
	block(Rect2(28.4, 148.5, 21.2, 1.4))
	for x: float in [13.0, 26.7, 51.3, 67.9]:
		block(Rect2(x - 0.4, 148.5, 0.8, 0.6))
	for x: float in [25.0, 56.0]:
		block(Rect2(x - 7.4, 202.0, 14.8, 2.5))


# --- Lane edges --------------------------------------------------------------

func _stanchion_line(chain: Dictionary, side: float) -> void:
	var total: float = chain.length
	var count := maxi(1, floori(total / STANCHION_STEP))
	var previous := Vector3.ZERO
	var linked := false
	var color := Color(ROPES[0] if side > 0.0 else ROPES[1])
	for n in count + 1:
		var frame := lane_frame(chain, total * n / count, side, STANCHION_DEPTH)
		var p := _plan(frame.origin)
		if not take(p, 0.18):
			linked = false
			continue
		_prop()
		stanchion(frame)
		var top := frame.origin + Vector3.UP * 0.93
		if linked and previous.distance_to(top) < 3.3:
			rope(previous, top, color)
		previous = top
		linked = true


func _spectators(chain: Dictionary, side: float, index: int) -> void:
	var total: float = chain.length
	var slots := maxi(1, floori(total / CLUSTER_STEP))
	for n in slots:
		var random := rng(index, int(side), n)
		var s := (n + 0.5) * total / slots
		var turn := _bend(chain, s) * side
		# The inside of the hairpin and the run-in to it draw the biggest crowds.
		var odds := 0.92 if turn > 0.15 else 0.74
		if random.randf() > odds:
			continue
		var count := random.randi_range(2, 5)
		var accent := pick(SIGNS, random)
		var placed := 0
		for k in count:
			var along := (k - (count - 1) * 0.5) * 0.62 + random.randf_range(-0.08, 0.08)
			for row in ROWS.size():
				if row > 0 and random.randf() > ROW_ODDS[row]:
					break
				var depth: float = ROWS[row] + random.randf_range(-0.05, 0.1)
				var frame := lane_frame(chain, s + along + row * 0.3, side, depth)
				var p := _plan(frame.origin)
				if not take(p, 0.27):
					continue
				var pose := crowd_pose(random, 0.14 if row == 0 else 0.06)
				person(frame, Vector3.ZERO, side * 0.22 + random.randf_range(-0.3, 0.3), pose, random, accent)
				placed += 1
		if placed > 0:
			_prop()


## Signed turn rate of the chain near `s`, positive turning right.
func _bend(chain: Dictionary, s: float) -> float:
	var a := lane_frame(chain, s - 6.0, 1.0, 0.0)
	var b := lane_frame(chain, s + 6.0, 1.0, 0.0)
	# Each frame's +X runs with travel on the right side.
	return -a.basis.x.cross(b.basis.x).y
