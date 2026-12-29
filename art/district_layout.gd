extends RefCounted
# Pure deterministic art layout; never changes Metro occupancy or routing.
const Metro=preload("res://game/metro.gd")
const CITY:=0
const GARDEN:=1
const INDUSTRIAL:=2
const TERRACE:=3
const WATERFRONT:=4
const BUILDING:=0
const RIVER:=1
const PARK:=2
const PLAZA:=3
const OPENING_RIVER_CELLS:=[Vector2i(0,1),Vector2i(-1,1),Vector2i(-2,1)]
const RIVER_CELLS:=[Vector2i(0,1),Vector2i(-1,1),Vector2i(-2,1),Vector2i(-2,-1),Vector2i(-3,-1),Vector2i(2,2),Vector2i(4,3)]
const BROADWAY_CELLS:=[Vector2i(0,0),Vector2i(-1,0),Vector2i(-2,0),Vector2i(1,-1),Vector2i(-3,1)]
const PREVIEW_CELLS:=[Vector2i(-2,0),Vector2i(-3,1),Vector2i(-4,0),Vector2i(2,1),Vector2i(0,-4)]

# Stable integer hash, no global RNG or repeated checkerboard.
static func sample(cell:Vector2i,salt:=0)->float:
	var h:=posmod(cell.x*741103597+cell.y*1597334677+salt*3812015801,2147483647)
	h=posmod((h^(h>>16))*48271,2147483647)
	h=posmod((h^(h>>13))*69621,2147483647)
	return float(h)/2147483647.0

static func reserve(cell:Vector2i)->bool:
	return maxi(absi(cell.x),absi(cell.y))<=1 or BROADWAY_CELLS.has(cell) or PREVIEW_CELLS.has(cell)

# Meandering north/south water corridors. Lots split at streets, bridges are
# implied at intersections: no continuous physical river across road lanes.
static func river_center(y:int,band:int)->int:
	return band*15+2+roundi(2.0*sin(float(y)*0.21+float(band)*1.72)+1.3*sin(float(y)*0.09-float(band)*2.16))

static func river_axis_distance(cell:Vector2i)->int:
	var band:=roundi(float(cell.x-2)/15.0)
	return absi(cell.x-river_center(cell.y,band))

static func district(cell:Vector2i)->int:
	if river_axis_distance(cell)<=1 or RIVER_CELLS.has(cell) or (cell.y in [0,1,2] and cell.x in [-2,-1,0]): return WATERFRONT
	# Correlated 6x6 art neighborhoods, jittered boundaries rather than
	# assigning a completely unrelated style to each street.
	var shift:=Vector2i(roundi(sin(float(cell.y)*0.31)*1.7),roundi(cos(float(cell.x)*0.24)*1.9))
	var region:=Vector2i(floori(float(cell.x+shift.x)/6.0),floori(float(cell.y+shift.y)/6.0))
	var v:=sample(region,51)
	if v<0.27:return GARDEN
	if v<0.53:return CITY
	if v<0.75:return INDUSTRIAL
	return TERRACE

static func feature(cell:Vector2i)->int:
	if Metro.half_width(cell)<20.0:return BUILDING
	if RIVER_CELLS.has(cell):return RIVER
	if reserve(cell):return BUILDING
	var dist:=river_axis_distance(cell)
	if dist==0:return RIVER
	var d:=district(cell)
	var v:=sample(cell,29)
	if (d==WATERFRONT and v<0.36) or (d==GARDEN and v<0.31) or v<0.045:return PARK
	if v>0.962 or (d==CITY and v>0.92):return PLAZA
	return BUILDING

static func variant(cell:Vector2i)->int:
	return mini(6,int(sample(cell,71)*7.0))

static func street_face(cell:Vector2i)->int:
	return mini(3,int(sample(cell,82)*4.0))

# Guaranteed central opaque building square with height >=11m. Return zero
# for uncertain geometry (including optional imported previews and courtyards).
# Pursuit spawn safety can use this conservative visual classification;
# it does not assert that all blocked Metro lots contain opaque architecture.
static func opaque_core(cell:Vector2i)->float:
	var w:=Metro.half_width(cell)
	if w<20.0 or maxi(absi(cell.x),absi(cell.y))<=1 or PREVIEW_CELLS.has(cell):return 0.0
	if feature(cell)!=BUILDING or district(cell)!=CITY or variant(cell)==3:return 0.0
	return w*0.675-2.0
