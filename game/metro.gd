extends RefCounted

# Fixed logical network, streamed scenery. One cell between four junctions.
const R := 63
const LIMIT := 4582.0
const N := 128
const CUT := 1
const CIRCLE := 2
static var network: AStar2D
static var enabled := false

static func kind(cell: Vector2i) -> int:
	if maxi(absi(cell.x),absi(cell.y))<=1: return 0
	if posmod(cell.x-cell.y,7)==2: return CUT
	if posmod(cell.x+cell.y*2,9)==3: return CIRCLE
	return 3 if posmod(cell.x,4)==2 else (4 if posmod(cell.y,5)==2 else 0)

static func half_width(cell: Vector2i) -> float:
	return [26.0,0.0,9.0,20.0,29.0][kind(cell)]

static func build() -> void:
	if network!=null: return
	network=AStar2D.new()
	network.reserve_space(26000)
	for y in range(N):
		for x in range(N):
			var id := y*N+x
			var at := Vector2(x,y)*72.0-Vector2.ONE*4572
			network.add_point(id,at)
			if x>0: network.connect_points(id-1,id)
			if y>0: network.connect_points(id-N,id)
			if x==0 or y==0: continue
			var type := kind(Vector2i(x-64,y-64))
			if type==CUT: network.connect_points(id-N-1,id)
			if type!=CIRCLE: continue
			var base := N*N+id*8
			for j in 8:
				var p := at-Vector2.ONE*36+Vector2.from_angle(j*PI/4)*21
				network.add_point(base+j,p)
				if j>0: network.connect_points(base+j-1,base+j)
				if j%2==1: network.connect_points(base+j,[id,id-1,id-N-1,id-N][j>>1])
			network.connect_points(base,base+7)
