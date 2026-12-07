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
	var portrait := AtlasTexture.new()
	portrait.atlas = load(ATLAS_PATH)
	portrait.region = region_for(driver)
	return portrait


## The atlas pixels that hold [param driver]'s portrait.
static func region_for(driver: int) -> Rect2:
	var cell := clampi(driver, 0, DriverRoster.TOTAL - 1)
	return Rect2((cell % COLUMNS) * CELL, (cell / COLUMNS) * CELL, CELL, CELL)


## The atlas size that fits the whole roster.
static func atlas_size() -> Vector2i:
	return Vector2i(COLUMNS * CELL, ceili(DriverRoster.TOTAL / float(COLUMNS)) * CELL)
