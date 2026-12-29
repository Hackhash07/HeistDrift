extends RefCounted

# All simulation coordinates are (world X, world Z), in metres.
const Metro = preload("res://game/metro.gd")
const INNER := 26.0
const OUTER := 46.0
const CENTERLINE := (INNER + OUTER) / 2.0
const PADDING := 3.0
# Plain asphalt default uses unlimited continuous driving, no invisible lots.
static var unbounded := false


static func outside_island(point: Vector2, half_width: float) -> Vector2:
	if absf(point.x) >= half_width or absf(point.y) >= half_width:
		return point
	if absf(point.x) > absf(point.y):
		point.x = half_width if point.x >= 0.0 else -half_width
	else:
		point.y = half_width if point.y >= 0.0 else -half_width
	return point


# Slab intersection. A ray starting on a face and heading out is clear.
static func ray_limit(origin: Vector2, direction: Vector2, reach: float, padding := 0.0) -> float:
	var half_width := INNER + padding
	var entry := 0.0
	var leave := reach
	for axis in range(2):
		if absf(direction[axis]) < 0.00001:
			if absf(origin[axis]) >= half_width:
				return reach
			continue
		var a := (-half_width - origin[axis]) / direction[axis]
		var b := (half_width - origin[axis]) / direction[axis]
		entry = maxf(entry, minf(a, b))
		leave = minf(leave, maxf(a, b))
		if entry >= leave:
			return reach
	return entry


static func line_clear(start: Vector2, end: Vector2, padding := 0.0, district := false) -> bool:
	var offset := end - start
	return trace(start, offset, 1.0, padding, district) >= 1.0


static func view_distance(origin: Vector2, direction: Vector2, reach: float, district := false) -> float:
	var limit := trace(origin, direction, reach, 0.0, district)
	var extent := boundary() if district else OUTER
	for axis in range(2):
		if absf(direction[axis]) > 0.00001:
			var edge := extent if direction[axis] > 0.0 else -extent
			limit = minf(limit, (edge - origin[axis]) / direction[axis])
	return limit


const PITCH := 72.0
const LIMIT := 118.0


static func boundary() -> float:
	return 100000000.0 if unbounded else (Metro.LIMIT if Metro.enabled else LIMIT)


static func center(p: Vector2) -> Vector2:
	if Metro.enabled: return (p/PITCH).round().clampf(-Metro.R,Metro.R)*PITCH
	return (p / PITCH).round().clamp(Vector2(-1, -1), Vector2(1, 1)) * PITCH


static func curb(p: Vector2, radius: float, district: bool) -> Vector2:
	if unbounded:return p
	var extent := (boundary() if district else OUTER) - radius
	var clamped := p.clampf(-extent, extent)
	var tile := center(clamped) if district else Vector2.ZERO
	if Metro.enabled and district:
		var size := Metro.half_width(Vector2i(tile/PITCH))
		if size==0.0: return clamped
		return tile + outside_island(clamped-tile,size+radius)
	return tile + outside_island(clamped - tile, INNER + radius)


static func trace(origin: Vector2, direction: Vector2, reach: float, padding: float, district: bool) -> float:
	if unbounded:return reach
	if not district:
		return ray_limit(origin, direction, reach, padding)
	var limit := reach
	if Metro.enabled:
		# The streamed skyline extends beyond the playable city, but its
		# navigation/visibility rays must stop at the same padded perimeter
		# as car collision. A ray beginning outside is not a clear segment.
		var extent := Metro.LIMIT-maxf(padding,0.0)
		if absf(origin.x)>extent+0.0001 or absf(origin.y)>extent+0.0001: return 0.0
		for axis in range(2):
			if absf(direction[axis])>0.00001:
				var edge := signf(direction[axis])*extent
				limit=minf(limit,maxf(0.0,(edge-origin[axis])/direction[axis]))
		if limit<=0.0: return 0.0
		var end := origin+direction*limit
		var first := Vector2i(center(origin)/PITCH)
		var last := Vector2i(center(end)/PITCH)
		for ix in range(mini(first.x,last.x),maxi(first.x,last.x)+1):
			for iz in range(mini(first.y,last.y),maxi(first.y,last.y)+1):
				var cell := Vector2i(ix,iz)
				var size := Metro.half_width(cell)
				if size>0.0:
					limit=minf(limit,ray_limit(origin-Vector2(cell)*PITCH,direction,limit,padding+size-INNER))
		return limit
	for x in range(-1, 2):
		for z in range(-1, 2):
			var local := origin - Vector2(x, z)*PITCH
			limit = minf(limit, ray_limit(local, direction, limit, padding))
	return limit
