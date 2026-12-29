extends SceneTree

const Hud = preload("res://game/hud.gd")
const Car = preload("res://game/car.gd")
const Run = preload("res://game/run.gd")
const Graph = preload("res://ai/road_graph.gd")
const Block = preload("res://game/block.gd")
const Pursuit = preload("res://ai/pursuit.gd")

var checks := 0
var failed := 0
func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,what: String) -> void:
	checks+=1
	if not ok:
		failed+=1
		printerr("FAIL ",what)

func route_hint(origin: Vector2,waypoints: Array[Vector2],objective: Vector2) -> Vector2:
	return Hud.next_route_point(origin,waypoints,objective,true)

func run() -> void:
	var g := Run.new(true,true,true)
	var target := route_hint(g.player.position,g.route,g.objective())
	check(target.is_equal_approx(g.objective()),"opening route targets cargo directly")
	check(Hud.turn_cue(g.player.forward(),target-g.player.position)=="STRAIGHT","initial westward cargo cue straight")
	# On the XZ world plane, positive signed angle is the car's actual D/right
	# input (clockwise on a top-down map); negative angle is A/left.
	for heading in [0.0,PI/2.0,PI,PI*1.5]:
		var nose:=Vector2.from_angle(heading)
		check(Hud.turn_cue(nose,nose.rotated(-0.8)*20.0)=="STEER LEFT","left consistent at cardinal headings")
		check(Hud.turn_cue(nose,nose.rotated(0.8)*20.0)=="STEER RIGHT","right consistent at cardinal headings")
	check(Hud.turn_cue(Vector2.RIGHT,Vector2.LEFT*20.0)=="TURN AROUND","behind target asks turn around")
	check(Hud.turn_cue(Vector2.RIGHT,Vector2.ZERO)=="AT WAYPOINT","zero delta doesn't falsely ask steer")
	var corner_origin:=Vector2(27.0,24.0)
	var corner_waypoints:Array[Vector2]=[Vector2(30.0,29.0),Vector2(24.0,27.0)]
	check(not Block.line_clear(corner_origin,corner_waypoints[1],0.35,true),"test corner second point actually blocked")
	check(route_hint(corner_origin,corner_waypoints,corner_waypoints[1])==corner_waypoints[0],"near waypoint not skipped across wall")
	var straight_waypoints:Array[Vector2]=[Vector2(5,36),Vector2(16,36)]
	check(route_hint(Vector2(0,36),straight_waypoints,straight_waypoints[1])==straight_waypoints[1],"near waypoint skipped only when next visible")
	var no_route:Array[Vector2]=[]
	check(route_hint(Vector2(36,36),no_route,Vector2(0,0))==Vector2(36,36),"empty blocked route never offers direct path")
	# A deliberately yaw-offset view reproduces the apparent mismatch: the
	# next point is left of the vehicle's forward heading, but projects right
	# of the vehicle on screen. Both cues now have explicit, different meaning.
	var camera:=Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	camera.position=Vector3(-5,5,40)
	camera.look_at(Vector3(3,1,27))
	var car_position:=Vector2(0,36)
	var waypoint:=Vector2(12,28)
	var car_px:=Hud.waypoint_screen_position(camera,car_position,true)
	var target_px:=Hud.waypoint_screen_position(camera,waypoint,true)
	print("Offset camera projection: car ",car_px," waypoint ",target_px)
	check(Hud.turn_cue(Vector2.RIGHT,waypoint-car_position)=="STEER LEFT","waypoint is car-relative left")
	check(car_px.x>=0 and target_px.x>car_px.x,"same waypoint projects to screen-right of car in yawed camera")
	check(Hud.waypoint_screen_position(camera,Vector2(-40,36),true)==Vector2(-1,-1),"behind camera suppressed")
	check(Hud.waypoint_screen_position(camera,Vector2(0,0),true)==Vector2(-1,-1),"through-building projected cue suppressed")
	check(Hud.contact_title(true,12.01)=="CLOSE CONTACT","fast hard contact wording")
	check(Hud.contact_title(true,12.0)=="BOXED IN" and Hud.contact_title(false,20.0)=="BOXED IN","low and classic contact wording retained")
	check(is_equal_approx(Hud.contact_ratio(Pursuit.HOLD_TIME*0.5),0.5),"contact % uses authoritative capture hold")
	check(Hud.contact_ratio(Pursuit.HOLD_TIME*1.5)==1.0 and Hud.contact_ratio(-0.4)==0.0,"contact ratio clamped")
	print("%d route/contact guidance checks, %d failures" % [checks,failed])
	quit(1 if failed else 0)
