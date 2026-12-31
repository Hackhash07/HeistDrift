extends Control

const Metro = preload("res://game/metro.gd")
const Run = preload("res://game/run.gd")
const DistrictLayout = preload("res://art/district_layout.gd")
const DISTRICT_NAMES := ["NEON CITY","GARDEN QUARTER","FOUNDRY DISTRICT","TERRACE HEIGHTS","CANAL DISTRICT"]
const Pursuit = preload("res://ai/pursuit.gd")
const Block = preload("res://game/block.gd")
const CYAN := Color("45ffdf")
const GOLD := Color("ffc572")
const RED := Color("ff5470")
const RIVAL_TINT := Color("77adff")
const RoadProfile=preload("res://game/road_profile.gd")
const ICE := Color("e8f3ff")
const MUTED := Color("a8bdd3")
const PANEL := Color("061023e8")

var game: Run
var drone_preview := false
var metro_atlas := false
var follow_camera: Camera3D
var playback := false
var best_survival := 0.0
var muted := false
var mobile_mode:=false
var debug_on := false
var overview := false
var frame_ms := 0.0
var samples := 0
var sample_start := Time.get_ticks_usec()
# Optional rolling wall-clock frame intervals. The HUD's ordinary FPS
# is only a 250ms average; F7 shows recent tail latency and sample count.
var perf_overlay:=false
var perf_frames:=PackedFloat64Array()
var perf_cursor:=0
var perf_previous:=Time.get_ticks_usec()
var perf_refresh:=0
var perf_median:=0.0
var perf_p95:=0.0
var perf_slow:=0

func reset_performance()->void:
	perf_frames.clear()
	perf_cursor=0
	perf_previous=Time.get_ticks_usec()
	perf_refresh=0
	perf_median=0.0
	perf_p95=0.0
	perf_slow=0

func record_frame_interval(ms:float)->void:
	# Keep actual wall time, including stalls; bounded six hundred-frame
	# ring and one sort every 30 samples. No test claims about GPU timing.
	if ms<=0.0:return
	if perf_frames.size()<600:perf_frames.append(ms)
	else:
		perf_frames[perf_cursor]=ms
		perf_cursor=(perf_cursor+1)%600
	perf_refresh+=1
	if perf_refresh>=30 or perf_frames.size()==1:
		if perf_refresh>=30:perf_refresh=0
		var sorted:=perf_frames.duplicate()
		sorted.sort()
		perf_median=sorted[(sorted.size()-1)>>1]
		perf_p95=sorted[ceili(sorted.size()*0.95)-1]
		perf_slow=0
		for interval in sorted:
			if interval>33.333:perf_slow+=1




func _process(_dt: float) -> void:
	samples += 1
	var now := Time.get_ticks_usec()
	if perf_overlay and game!=null and game.started and not game.finished():record_frame_interval((now-perf_previous)/1000.0)
	perf_previous=now
	var elapsed := now - sample_start
	if elapsed >= 250000:
		frame_ms = elapsed / (1000.0 * samples)
		sample_start = now
		samples = 0
	queue_redraw()


func label(x: float, y: float, content: String, pixels: int, tint := ICE, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	draw_string(ThemeDB.fallback_font, Vector2(x, y), content, align, width, pixels, tint)


func panel(x: float, y: float, w: float, h: float, accent: Color) -> void:
	draw_rect(Rect2(x, y, w, h), PANEL)
	draw_rect(Rect2(x, y, 5, h), accent)


func _draw() -> void:
	if game == null:
		return
	if mobile_mode:
		draw_mobile()
		draw_crash_notice()
		return
	if game.rival!=null and not overview and not game.finished():draw_rival_marker(false)
	var p := game.pursuit
	var title := "STEAL THE CARGO"
	var hint := "Drive through the amber ring"
	var tint := GOLD
	var fill := 0.0
	var distance := roundi(game.player.position.distance_to(game.objective()))
	if game.stage == Run.HUNT:
		title = "LOSE THE POLICE"
		tint = RED
		hint = ("Break ALL sight for %.1f s" if game.hard_mode else "Break sight for %.2f seconds") % game.escape_seconds()
		if p.state == Pursuit.LOST:
			title = "SEARCHING     %.1f s" % maxf(0.0,game.escape_seconds()-p.unseen_time)
			hint = "Stay out of sight"
			tint = GOLD
			fill = p.unseen_time/game.escape_seconds()
		elif p.contact_time > 0.0:
			title = contact_title(game.hard_mode,game.player.velocity.length())
			fill = contact_ratio(p.contact_time)
			hint = "Contact %d%% · Break close contact" % roundi(fill*100.0)
	elif game.stage >= Run.RETURN:
		title = "REACH THE SAFEHOUSE"
		hint = "Safehouse unlocked  /  Follow teal route"
		tint = CYAN
	if game.metro and game.stage==Run.HUNT and not game.finished() and p.contact_time==0:
		title = "DELIVER CARGO" if game.mission else "EVADE THE SQUAD"
		hint = "Searching · Stay moving" if p.state==Pursuit.LOST else "Police in pursuit"
		tint = GOLD if p.state==Pursuit.LOST else RED
	if game.metro and not game.mission and not game.finished():
		if not game.started:
			title = "POLICE PURSUIT"
			hint = "Drive to start · Survive the chase"
		elif p.contact_time==0.0:
			title = "SWEEPING THE STREETS" if p.state==Pursuit.LOST else "POLICE PURSUIT"
			hint = "Break sight · Police keep searching" if p.state==Pursuit.LOST else "Keep moving · Watch the streets ahead"
		panel(748,40,424,104 if game.damage_capture else 76,CYAN)
		if game.rival!=null:
			label(748,73,"BLUE FERRARI  %dm"%roundi(game.rival.gap(game.player)),27,RIVAL_TINT,HORIZONTAL_ALIGNMENT_CENTER,424)
			var target_status:="%d km/h  ·  %s  ·  %.1fs"%[roundi(game.rival.car.velocity.length()*3.6),rival_bearing(game),game.elapsed]
			if game.rival.lock_time>0.0:target_status="CATCHING  %d%%"%roundi(game.rival.progress()*100.0)
			label(748,102,target_status,18,ICE,HORIZONTAL_ALIGNMENT_CENTER,424)
		else:
			label(748,73,"SURVIVED   %06.1f s" % game.elapsed,27,ICE,HORIZONTAL_ALIGNMENT_CENTER,424)
			label(748,102,"SESSION BEST   %.1f s" % maxf(game.elapsed,best_survival),18,MUTED,HORIZONTAL_ALIGNMENT_CENTER,424)
		if game.damage_capture:
			var district:=DistrictLayout.district(Vector2i((game.player.position/72.0).round()))
			var crossing_text:="OPEN ASPHALT"
			if game.plain_asphalt:
				var cross:=game.squad.crossing
				if cross.dodges>0:crossing_text="CLEAN DODGES   %d"%cross.dodges
				match cross.cue(game.elapsed):
					"SWERVE":crossing_text="INTERCEPT   /   CHANGE LINE"
					"EVADED":crossing_text="EVADED   +1"
			label(748,130,crossing_text if game.plain_asphalt else ("GOLDEN HIGHWAY" if game.road_only else DISTRICT_NAMES[district]),18,CYAN,HORIZONTAL_ALIGNMENT_CENTER,424)
	if game.damage_capture:
		fill=game.squad.police_damage
		var damage_pct:=100.0 if fill>=1.0 else minf(99.9,fill*100.0)
		tint=RED if fill>=0.75 else GOLD if fill>=0.35 else CYAN
		title="TARGET CAUGHT" if game.won_rival() else ("VEHICLE DISABLED" if game.finished() else ("CRITICAL DAMAGE" if fill>=0.75 else ("POLICE SEARCHING" if p.state==Pursuit.LOST else "POLICE PURSUIT")))
		hint="POLICE DAMAGE    %.1f / 100" % damage_pct
		if game.player_invulnerable and not game.finished():
			hint="HEALTH    999999999"
		if game.started and not game.finished() and game.elapsed-game.squad.latest_damage_time<0.9:
			hint+="  +%.1f" % (game.squad.latest_damage_amount*100.0)
	if overview:
		draw_rect(Rect2(0,0,1920,1080),Color("020c1bd6"))
		map_view(Vector2(960,540),3.81,true)
	else:
		map_view(Vector2(1738,873),1.24,false)
	panel(42,40,436,142,tint)
	label(67,74,"HEIST / DRIFT  ·  %s  ·  %s" % ["CARGO" if game.mission else "CHASE","HARD" if game.hard_mode else "CLASSIC"],18,MUTED)
	label(67,121,title,29,tint)
	label(67,157,hint,20)
	if game.damage_capture:
		draw_rect(Rect2(47,170,431,12),Color("2a3847"))
		draw_rect(Rect2(47,170,431*clampf(fill,0.0,1.0),12),tint)
	else:
		draw_rect(Rect2(47,175,431*minf(fill,1.0),7),tint)
	if game.mission:
		var goal := "CARGO" if game.stage == Run.PICKUP else "SAFEHOUSE"
		panel(1559,40,319,100 if game.stage==Run.HUNT else 55,CYAN)
		label(1582,77,"%s     %03d m" % [goal,distance],22,ICE)
		if game.stage==Run.HUNT:
			label(1582,127,"DROP OPEN · PURSUIT LIVE" if game.metro else "CARGO SECURED · LOCKED",18,GOLD)
	if game.hard_mode and game.stage==Run.HUNT:
		squad_panel(1559,154 if game.mission else 40)
	if game.mission and not overview and not game.finished() and game.started:
		var next := next_route_point(game.player.position,game.route,game.objective(),game.player.district)
		var delta := next-game.player.position
		var cue := turn_cue(game.player.forward(),delta)
		var unavailable := game.route.is_empty() and delta.length()<0.05 and distance>1
		var nav_color := GOLD if game.stage==Run.PICKUP else CYAN
		draw_waypoint(next,nav_color)
		panel(744,40,432,100,nav_color)
		label(762,71,"ROUTE UPDATING" if unavailable else "CAR: %s   %d m" % [cue,roundi(delta.length())],23,nav_color)
		label(762,99,"TURN RELATIVE TO CAR, NOT CAMERA",16,MUTED)
		label(762,124,"CHECK THE MINIMAP" if unavailable else ("SAFEHOUSE LOCKED / ROUTE DIAMOND" if game.stage==Run.HUNT and not game.metro else "FOLLOW THE ROUTE DIAMOND"),16,ICE)
		if game.escape_notice>0.0:
			panel(678,144,564,64,CYAN)
			label(678,184,"PURSUIT ENDED · UNITS DISENGAGED",22,CYAN,HORIZONTAL_ALIGNMENT_CENTER,564)
	if debug_on:
		panel(42,199,387,105,CYAN)
		label(65,239,"A* PRIMARY  /  %02d POINTS" % (game.driver.path.size() if game.stage==Run.HUNT else 0),20,CYAN)
		label(65,278,"SIGHT    /    %s" % ("OFF" if game.stage!=Run.HUNT else ("LOST" if p.unseen_time>0 else "LOCKED")),20,GOLD)
	if perf_overlay:
		panel(42,322,387,97,CYAN)
		label(64,349,"FRAME INTERVALS · %d SAMPLES" % perf_frames.size(),17,CYAN)
		label(64,376,"MED %.1f ms  /  P95 %.1f ms" % [perf_median,perf_p95],20,ICE)
		label(64,402,">33ms %d · P/F7 HIDE" % perf_slow,18,MUTED)
	var speed := roundi(game.player.velocity.length()*3.6)
	panel(42,916,259,122,CYAN if game.player.impact<0.15 else RED)
	if game.player.sport and not game.finished():
		var fraction:=clampf(game.player.velocity.length()/game.player.speed_limit(),0.0,1.0)
		for i in 12:
			var on:=fraction>float(i)/12.0
			var shade:=RED if game.player.braking else (GOLD if i>=10 else CYAN)
			draw_rect(Rect2(67+i*17.5,925,14.0,5.0),shade if on else Color("294158"))
	label(66,994,"---" if game.finished() else "%03d" % speed,61)
	label(203,993,"END" if game.finished() else "KM/H",22,MUTED)
	if game.player.impact>0.15:
		label(200,956,"HIT",19,RED)
	elif game.player.sliding:
		label(200,956,"SLIP",19,GOLD)
	var fps := roundi(1000.0/frame_ms) if frame_ms>0.0 else 0
	label(67,1024,"SCRIPTED REPLAY" if playback else "%d FPS     %.2f ms" % [fps,frame_ms],17,MUTED)
	if overview:
		label(57,380,"OPEN ASPHALT / RADAR" if game.plain_asphalt else (("METRO / 9.16 KM" if metro_atlas else "METRO / LOCAL") if Metro.enabled else "DISTRICT   /   09"),26,ICE)
		label(57,426,"TAB    Return to street",20,CYAN)
		label(57,462,"F3      Police route",20,GOLD)
		label(57,498,"Red: pursuit / cyan: intercept",20,ICE)
		label(57,534,"M       Toggle sound",20,ICE)
		label(57,570,"R        Restart",20,ICE)
		label(57,604,"Orange: oncoming" if game.plain_asphalt else "Orange: oncoming / Gold: roadblock",18,MUTED)
		if Metro.enabled and not game.plain_asphalt:
			label(57,643,"Z     Map / local zoom",20,CYAN)
		if Metro.enabled and not game.road_only:
			draw_rect(Rect2(58,660,15,15),feature_tint(DistrictLayout.RIVER))
			label(82,674,"Waterfront / river",18,ICE)
			draw_rect(Rect2(58,689,15,15),feature_tint(DistrictLayout.PARK))
			label(82,703,"Trees / park",18,ICE)
			draw_rect(Rect2(58,718,15,15),feature_tint(DistrictLayout.PLAZA))
			label(82,732,"Plaza",18,ICE)
	elif not game.started:
		panel(398,927,1124,109,CYAN)
		label(398,971,"W Drive    S Brake/reverse    A D Steer    SPACE Drift    SHIFT Rear    Q/E Sides",22,ICE,HORIZONTAL_ALIGNMENT_CENTER,1124)
		label(398,1013,("CATCH BLUE FERRARI · STAY WITHIN 7m FOR 0.65s · R RESTART" if game.rival!=null else ("TAB Map   F3 Debug   V Lens   P Frame Times   R Restart   M Sound" if game.road_only else "TAB Map   F3 Debug   4 Skyline   R Restart   M Sound")),20,MUTED,HORIZONTAL_ALIGNMENT_CENTER,1124)
	elif game.stage == Run.HUNT:
		panel(745,980,430,53,tint)
		if game.damage_capture:
			# Only real mobile units count as chase pressure. A distant
			# fixed roadblock is not a chaser and cannot skew the display.
			var stats:=mobile_metrics(game)
			var caption:="NEAREST CRUISER  %d m" % roundi(stats.nearest) if is_finite(stats.nearest) else "NO MOBILE CRUISER"
			if stats.nearby>0: caption="%d NEARBY  /  CLOSEST %d m" % [stats.nearby,roundi(stats.nearest)]
			var threat:=incoming(game)
			if not threat.is_empty():caption="INCOMING  ·  "+threat
			label(745,1016,caption,22,GOLD if not threat.is_empty() else tint,HORIZONTAL_ALIGNMENT_CENTER,430)
		else:
			var gap:=roundi(game.nearest_gap())
			label(745,1016,("%d/%d DISPATCHED  /  NEAR %02d m" % [game.squad.count_active(),game.squad.cars.size(),gap]) if game.hard_mode else ("CRUISER     %02d m" % gap),22,tint,HORIZONTAL_ALIGNMENT_CENTER,430)
	if game.hard_mode and not overview and not game.finished() and game.drift_chain<=0.0:
		label(67,902,"DRY ASPHALT" if game.road_only else ("WET %d%% · %s" % [roundi(game.player.surface_grip*100.0),game.player.surface_name]) if game.metro else ("WET GRIP  %d%%" % roundi(game.player.surface_grip*100.0)),16,Color("81bce9"))
	if game.started and not overview and not game.finished():
		var score := roundi(game.drift_points)
		if game.drift_chain > 0.0:
			panel(42,820,259,78,GOLD)
			label(63,852,"DRIFT CHAIN  +%d" % roundi(game.drift_chain),21,GOLD)
			label(63,880,"BANKED   %d" % score,17,MUTED)
		elif score > 0:
			label(63,872,"DRIFT   %d pts" % score,18,CYAN)
	if drone_preview and not overview:
		label(65,748,"DRONE SKYLINE · ON",16,CYAN)
	if game.player.damage>0.01 and not overview and not game.damage_capture:
		label(65,777,"DAMAGE   %d%%" % roundi(game.player.damage*100),18,RED)
	if muted:
		label(64,800,"MUTED",18,ICE)
	if game.finished():
		var result := "CAUGHT" if p.state==Pursuit.CAUGHT else ("TARGET CAUGHT" if game.won_rival() else ("DELIVERED" if game.mission else "ESCAPED"))
		draw_rect(Rect2(0,0,1920,1080),Color(0.01,0.02,0.06,0.53))
		var color := RED if result=="CAUGHT" else CYAN
		panel(638,421,644,238,color)
		label(638,524,result,48 if game.won_rival() else 64,color,HORIZONTAL_ALIGNMENT_CENTER,644)
		label(638,582,("%.2f s  /  At capture %d km/h  /  R Restart" % [game.elapsed,roundi(game.capture_speed)]) if result=="CAUGHT" else ("%.2f s     /     R   Restart" % game.elapsed),25,ICE,HORIZONTAL_ALIGNMENT_CENTER,644)
		if result=="CAUGHT" and game.damage_capture:
			label(638,622,capture_damage_caption(game.squad.damaging_hits),19,RED,HORIZONTAL_ALIGNMENT_CENTER,644)
		elif result=="CAUGHT" and game.hard_mode:
			label(638,622,"%d of %d dispatched   /   R Restart" % [game.squad.count_active(),game.squad.cars.size()],19,MUTED,HORIZONTAL_ALIGNMENT_CENTER,644)
		elif game.won_rival():
			label(638,622,"BLUE FERRARI CAUGHT · DAMAGE %.1f%%"%(game.squad.police_damage*100.0),19,RIVAL_TINT,HORIZONTAL_ALIGNMENT_CENTER,644)
		else:
			label(638,622,"DRIFT %d pts   /   BEST %d   /   R Restart" % [roundi(game.drift_points),roundi(game.best_chain)],19,MUTED,HORIZONTAL_ALIGNMENT_CENTER,644)

	draw_crash_notice()


func draw_crash_notice()->void:
	if not game.plain_asphalt or game.squad==null or game.finished():return
	var age:float=game.squad.elapsed-game.squad.crashes.last_time
	if age<0.0 or age>2.0:return
	var fade:=1.0-smoothstep(1.3,2.0,age)
	var direction:=""
	if follow_camera!=null:
		var p:Vector2=game.squad.crashes.last_position
		var world:=Vector3(p.x,RoadProfile.height(p)+1.2,p.y)
		if follow_camera.is_position_behind(world):direction="  ·  BEHIND"
		else:
			var projected:=follow_camera.unproject_position(world)
			var viewport:=get_viewport().get_visible_rect().size
			if projected.x<0 or projected.x>viewport.x or projected.y<0 or projected.y>viewport.y:
				direction="  ·  LEFT" if projected.x<viewport.x*0.5 else "  ·  RIGHT"
	var caption:="POLICE WRECKED"+direction
	if mobile_mode:
		var u:=clampf(size.x/390.0,0.78,1.4) if size.y>size.x else clampf(size.y/390.0,0.72,1.3)
		mobile_text(Vector2(size.x*0.5,size.y*0.28+18*u),caption,12,u,Color(GOLD,fade),1)
	else:
		label(720,193,caption,22,Color(GOLD,fade),HORIZONTAL_ALIGNMENT_CENTER,480)


static func capture_damage_caption(hits:int)->String:
	return "100%% POLICE DAMAGE  ·  %d DAMAGING HITS" % hits


func unit_tint(status: String) -> Color:
	if status=="CONTACT" or status=="TRACKING": return RED
	if status=="INTERCEPT": return CYAN
	if status=="RADIO SEARCH": return GOLD
	if status=="PENDING": return MUTED
	return Color("91c7ef")


# Plain asphalt has its own expanded mobile fleet. Legacy Metro retains
# 20 mobile + 2 parked roadblocks; compact hard mode has four actual cars.
static func fleet_mobile_count(g:Run)->int:
	if g.squad==null:return 1
	var configured:Variant=g.squad.get("mobile_count")
	return mini(g.squad.cars.size(),int(configured) if configured!=null else Run.Squad.MOBILE)


# Phone layout uses true viewport CSS-sized coordinates rather than
# shrinking the old 1920px desktop HUD. Utility and driving buttons occupy
# their own regions below these cards.
static func mobile_rects(view:Vector2)->Dictionary:
	if view.y>view.x:
		var u:=clampf(view.x/390.0,0.78,1.4)
		var radar:=Rect2(9*u,105*u,108*u,108*u)
		var pressure:=Rect2(view.x-137*u,105*u,128*u,108*u)
		return {"top":Rect2(9*u,9*u,view.x-18*u,80*u),"radar":radar,
			"status":Rect2(radar.end.x+5*u,105*u,pressure.position.x-radar.end.x-10*u,104*u),"pressure":pressure,"unit":u}
	var u:=clampf(view.y/390.0,0.72,1.3)
	var radar:=Rect2(view.x-211*u,78*u,100*u,100*u)
	var pressure:=Rect2(view.x-349*u,78*u,132*u,100*u)
	return {"top":Rect2(9*u,9*u,view.x-18*u,62*u),"radar":radar,
		"status":Rect2(108*u,78*u,maxf(80*u,minf(192*u,pressure.position.x-119*u)),100*u),"pressure":pressure,"unit":u}

func mobile_card(rect:Rect2,tint:=CYAN)->void:
	var style:=StyleBoxFlat.new()
	style.bg_color=Color(0.024,0.040,0.062,0.88)
	style.border_color=Color(tint.r,tint.g,tint.b,0.54)
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	draw_style_box(style,rect)

func mobile_text(p:Vector2,value:String,font_px:float,u:float,tint:=ICE,align:=0)->void:
	var pixels:=maxi(11,roundi(font_px*u))
	var font:=ThemeDB.fallback_font
	var span:=font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x
	var x:=p.x-span*0.5 if align==1 else (p.x-span if align==2 else p.x)
	draw_string(font,Vector2(x,p.y),value,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels,tint)

func mobile_radar(rect:Rect2,u:float)->void:
	mobile_card(rect,Color("65869d"))
	var center:=rect.get_center()+Vector2(0,5*u)
	var radius:=minf(rect.size.x,rect.size.y)*0.40
	draw_circle(center,radius,Color("102235"))
	draw_arc(center,radius,0,TAU,64,Color("608095"),1.2,true)
	draw_arc(center,radius*0.5,0,TAU,48,Color("365166"),1.0,true)
	draw_line(center-Vector2(0,radius),center+Vector2(0,radius),Color("2d4555"),1.0,true)
	draw_line(center-Vector2(radius,0),center+Vector2(radius,0),Color("2d4555"),1.0,true)
	mobile_text(Vector2(center.x,rect.position.y+12*u),"RADAR",11,u,MUTED,1)
	var forward:=game.player.forward()
	var right:=forward.rotated(PI*0.5)
	var cars:Array=game.squad.cars if game.squad!=null else [game.police]
	var edges:Array[Dictionary]=[]
	if game.stage==Run.HUNT:
		for i in cars.size():
			if game.squad!=null and not game.squad.active[i]:continue
			var delta:Vector2=cars[i].position-game.player.position
			var radial:=Vector2(delta.dot(right),-delta.dot(forward))
			var color:=RED
			if game.squad!=null:
				color=GOLD if i>=fleet_mobile_count(game) else (Color("ff894d") if is_oncoming(game,i) else (CYAN if game.squad.intercepting[i] else RED))
			if radial.length()<=200.0:
				var at:=center+radial*(radius/200.0)
				draw_circle(at,2.8*u,color)
				if game.plain_asphalt and i==game.squad.crossing.unit:
					draw_circle(at,6*u,GOLD,false,1.5,true)
			elif radial.length()<430.0:
				edges.append({"radial":radial,"distance":radial.length_squared(),"color":color})
		edges.sort_custom(func(a,b):return a.distance<b.distance)
		for i in mini(4,edges.size()):
			var direction:Vector2=edges[i].radial.normalized()
			var p:=center+direction*(radius-2*u)
			draw_colored_polygon(PackedVector2Array([p+direction*3*u,p-direction*3*u+direction.orthogonal()*3*u,p-direction*3*u-direction.orthogonal()*3*u]),edges[i].color)
	if game.rival!=null:
		var delta:=game.rival.car.position-game.player.position
		var radial:=Vector2(delta.dot(right),-delta.dot(forward))
		var target_at:=center+(radial*(radius/200.0)).limit_length(radius-4*u)
		map_diamond(target_at,5*u,RIVAL_TINT)
	draw_colored_polygon(PackedVector2Array([center+Vector2(0,-5*u),center+Vector2(-4*u,4*u),center+Vector2(4*u,4*u)]),ICE)

static func mobile_result_rect(view:Vector2)->Rect2:
	var u:=clampf(view.x/390.0,0.78,1.4) if view.y>view.x else clampf(view.y/390.0,0.72,1.3)
	return Rect2(view.x*0.10,view.y*(0.37 if view.y>view.x else 0.41),view.x*0.80,100*u)


func draw_mobile()->void:
	var boxes:=mobile_rects(size)
	var u:float=boxes.unit
	var top:Rect2=boxes.top
	var portrait:=size.y>size.x
	if game.rival!=null and not game.finished():draw_rival_marker(true)
	var p:=game.pursuit
	var damage:=clampf(game.squad.police_damage if game.damage_capture and game.squad!=null else game.player.damage,0.0,1.0)
	var damage_color:=RED if damage>=0.75 else (GOLD if damage>=0.35 else CYAN)
	mobile_card(top,damage_color)
	var left:=top.position.x+10*u
	var center:=top.get_center().x
	var right:=top.end.x-10*u
	var y:=top.position.y
	mobile_text(Vector2(left,y+15*u),"HEALTH" if game.player_invulnerable else "DAMAGE",11,u,MUTED)
	mobile_text(Vector2(left,y+36*u),"999999999" if game.player_invulnerable else "%d / 100"%floori(damage*100.0),11 if game.player_invulnerable else 18,u,damage_color)
	var track:=Rect2(left,y+43*u,86*u,6*u)
	draw_rect(track,Color("2c4153"));draw_rect(Rect2(track.position,Vector2(track.size.x*(1.0 if game.player_invulnerable else damage),track.size.y)),damage_color)
	if game.rival!=null:
		mobile_text(Vector2(center,y+15*u),"TARGET · %.0fs"%game.elapsed,11,u,RIVAL_TINT,1)
		mobile_text(Vector2(center,y+39*u),"%dm"%roundi(game.rival.gap(game.player)),22,u,RIVAL_TINT,1)
		if portrait:mobile_text(Vector2(center,y+64*u),("CATCH %d%%"%roundi(game.rival.progress()*100.0) if game.rival.lock_time>0.0 else rival_bearing(game)),11,u,ICE,1)
	else:
		mobile_text(Vector2(center,y+15*u),"SURVIVED",11,u,MUTED,1)
		mobile_text(Vector2(center,y+39*u),"%.1f s"%game.elapsed,22,u,ICE,1)
		if portrait:mobile_text(Vector2(center,y+64*u),"BEST %.1fs"%maxf(game.elapsed,best_survival),11,u,MUTED,1)
	mobile_text(Vector2(right,y+15*u),"SPEED",11,u,MUTED,2)
	mobile_text(Vector2(right,y+39*u),"%d km/h"%roundi(game.player.velocity.length()*3.6),19,u,ICE,2)
	if portrait:mobile_text(Vector2(right,y+64*u),"DRIFT %d"%roundi(game.drift_points+game.drift_chain),11,u,GOLD,2)
	mobile_radar(boxes.radar,u)
	var stats:=mobile_metrics(game)
	var status:Rect2=boxes.status
	var pressure:Rect2=boxes.pressure
	var status_color:=RED if game.finished() else GOLD if p.state==Pursuit.LOST else CYAN
	mobile_card(status,status_color)
	var title:="CAUGHT" if game.finished() and p.state==Pursuit.CAUGHT else ("ESCAPED" if game.finished() else ("SEARCHING" if p.state==Pursuit.LOST else "PURSUIT"))
	var threat:=incoming(game)
	if game.plain_asphalt and not game.squad.crossing.cue(game.elapsed).is_empty():
		title=game.squad.crossing.cue(game.elapsed)
		status_color=GOLD if title=="SWERVE" else CYAN
	elif not threat.is_empty():
		title="! "+threat
		status_color=GOLD
	mobile_text(Vector2(status.get_center().x,status.position.y+19*u),"HOLD GAS" if not game.started and portrait else title,12,u,status_color,1)
	mobile_text(Vector2(status.get_center().x,status.position.y+42*u),"%dm"%roundi(stats.nearest) if is_finite(stats.nearest) else "—",21,u,ICE,1)
	mobile_text(Vector2(status.get_center().x,status.position.y+62*u),"CLOSEST",11,u,MUTED,1)
	mobile_text(Vector2(status.get_center().x,status.position.y+84*u),"%d TRACKING"%game.squad.seen_count if game.squad!=null else "PRIMARY",11,u,GOLD,1)
	mobile_card(pressure,RED)
	var active:=game.squad.count_active() if game.squad!=null else 1
	var mobile_active:=active
	if game.squad!=null:
		mobile_active=0
		for i in fleet_mobile_count(game):mobile_active+=int(game.squad.active[i])
	mobile_text(Vector2(pressure.position.x+8*u,pressure.position.y+20*u),"%d / %d POLICE"%[mobile_active,fleet_mobile_count(game)],12,u,ICE)
	mobile_text(Vector2(pressure.position.x+8*u,pressure.position.y+42*u),"%d NEARBY"%stats.nearby,12,u,CYAN)
	mobile_text(Vector2(pressure.position.x+8*u,pressure.position.y+63*u),"%d INBOUND"%stats.oncoming,12,u,GOLD)
	mobile_text(Vector2(pressure.position.x+8*u,pressure.position.y+84*u),"%d AHEAD"%stats.ahead,12,u,RED)
	if not portrait and not game.started and not game.finished():
		var message:=Rect2(size.x*0.25,size.y*(0.34 if portrait else 0.46),size.x*0.50,38*u)
		mobile_card(message,CYAN)
		mobile_text(Vector2(message.get_center().x,message.position.y+24*u),"HOLD GAS TO START",13,u,ICE,1)
	if game.finished():
		var message:=mobile_result_rect(size)
		mobile_card(message,RED if p.state==Pursuit.CAUGHT else CYAN)
		mobile_text(Vector2(message.get_center().x,message.position.y+29*u),"TARGET CAUGHT" if game.won_rival() else ("VEHICLE DISABLED" if p.state==Pursuit.CAUGHT and game.damage_capture else title),19,u,RED if p.state==Pursuit.CAUGHT else CYAN,1)
		mobile_text(Vector2(message.get_center().x,message.position.y+55*u),("%.1f s  •  %.0f%% DAMAGE"%[game.elapsed,game.squad.police_damage*100.0] if game.won_rival() else "%.1f s  •  %d km/h"%[game.elapsed,roundi(game.capture_speed)]),14,u,ICE,1)
		mobile_text(Vector2(message.get_center().x,message.position.y+82*u),"TAP RESTART",14,u,GOLD,1)


# Truthful spatial indicators; no claim that a dispatched or distant unit
# is actually visible. Approach count is physical relative closing speed.
# Estimate time and separation at closest approach. The label describes
# where the threat comes from relative to the nose, never a steering order.
static func incoming(g:Run)->String:
	if not g.plain_asphalt or not g.started or g.finished():return ""
	var soonest:=1.75
	var bearing:=""
	var nose:=g.player.forward()
	for i in g.squad.mobile_count:
		if not g.squad.active[i]:continue
		var unit:=g.squad.cars[i]
		var delta:=unit.position-g.player.position
		var closing:=g.player.velocity-unit.velocity
		if closing.length_squared()<49.0:continue
		var t:=delta.dot(closing)/closing.length_squared()
		if t<=0.0 or t>=soonest or (delta-closing*t).length_squared()>12.25:continue
		soonest=t
		var axis:=delta.normalized()
		if absf(nose.cross(axis))>0.44:
			bearing="LEFT" if nose.cross(axis)<0 else "RIGHT"
		else:
			bearing="FRONT" if nose.dot(axis)>0 else "REAR"
	return bearing


static func mobile_metrics(g:Run) -> Dictionary:
	var nearest:=INF
	var nearby:=0
	var ahead:=0
	var oncoming:=0
	var closing:=0
	if g.squad==null:
		var delta:=g.police.position-g.player.position
		nearest=delta.length()
		if nearest<=200.0:nearby=1
		if nearest<=230.0 and delta.dot(g.player.forward())>12.0:ahead=1
		if nearest>1.0 and nearest<=500.0 and (g.player.velocity-g.police.velocity).dot(delta/nearest)>5.0:closing=1
	else:
		for i in fleet_mobile_count(g):
			if not g.squad.active[i]: continue
			var unit:=g.squad.cars[i]
			var delta:=unit.position-g.player.position
			var distance:=delta.length()
			nearest=minf(nearest,distance)
			if distance<=200.0: nearby+=1
			if distance<=230.0 and delta.dot(g.player.forward())>12.0:
				ahead+=1
				if unit.velocity.dot(g.player.forward())< -5 and unit.velocity.dot(delta)< -4*distance:
					oncoming+=1
			if distance>1.0 and distance<=500.0 and (g.player.velocity-unit.velocity).dot(delta/distance)>5.0: closing+=1
	return {"nearest":nearest,"nearby":nearby,"ahead":ahead,"closing":closing,"oncoming":oncoming}

func squad_panel(x: float,y: float) -> void:
	var squad := game.squad
	if game.metro:
		panel(x,y,319,150 if game.damage_capture else (136 if not game.mission else 104),RED)
		label(x+17,y+30,("%d MOBILE POLICE" % fleet_mobile_count(game) if game.plain_asphalt else "20 MOBILE   /   2 BLOCK"),21,ICE)
		label(x+17,y+62,"%d TRACKING YOU" % squad.seen_count,19,GOLD)
		if game.damage_capture:
			var stats:=mobile_metrics(game)
			label(x+17,y+88,"%d NEARBY  /  %d AHEAD" % [stats.nearby,stats.ahead],18,CYAN)
			label(x+17,y+115,("%d ONCOMING / %d CLOSING" % [stats.oncoming,stats.closing]) if squad.opposing_waves else ("%d CLOSING  /  %d INTERCEPT" % [stats.closing,squad.intercepting.count(true)]),17,ICE)
			label(x+17,y+139,("Orange head-on · Cyan intercept" if game.plain_asphalt else "Orange head-on · Gold block"),16,MUTED)
		elif game.mission:
			label(x+17,y+88,"Pursuit lasts to delivery",17,MUTED)
		else:
			var ahead := 0
			for i in fleet_mobile_count(game):
				var delta := squad.cars[i].position-game.player.position
				if squad.active[i] and delta.length()<230.0 and delta.dot(game.player.forward())>12.0: ahead+=1
			label(x+17,y+88,"%d AHEAD  /  %d INTERCEPT" % [ahead,squad.intercepting.count(true)],17,CYAN)
			label(x+17,y+114,"Cyan intercept · Gold block",17,MUTED)
		return
	panel(x,y,319,208,RED)
	label(x+21,y+29,"DISPATCH   %d/%d" % [squad.count_active(),squad.cars.size()],23,ICE)
	label(x+21,y+54,"%d TRACKING YOU" % squad.seen_count,17,MUTED)
	for i in squad.cars.size():
		var row := y+86+i*31
		var status := squad.status_name(i)
		var tint := unit_tint(status)
		var detail := "%d m" % roundi(squad.cars[i].position.distance_to(game.player.position)) if squad.active[i] else "%.1f s" % squad.dispatch_eta(i)
		draw_circle(Vector2(x+25,row-6),4.0,tint)
		label(x+38,row,"%02d  %s" % [i+1,status],18,tint)
		label(x+210,row,detail,18,ICE,HORIZONTAL_ALIGNMENT_RIGHT,87)


func map_view(center: Vector2, zoom: float, full: bool) -> void:
	if Metro.enabled:
		if full and metro_atlas and not game.plain_asphalt: metro_city_atlas(center)
		else: metro_map(center,full)
		return
	var bounds := Rect2(center-Vector2.ONE*128*zoom,Vector2.ONE*256*zoom)
	draw_rect(bounds,Color("051328ed"))
	draw_rect(bounds,Color("4b6782"),false,1.6)
	for index in [-108,-36,36,108]:
		for axis in [Vector2.RIGHT,Vector2.DOWN]:
			var middle: Vector2 = center+axis*float(index)*zoom
			var span: Vector2 = axis.orthogonal()*118*zoom
			draw_line(middle-span,middle+span,Color("254467"),18*zoom)
			draw_line(middle-span,middle+span,Color("477398"),1.1)
	for a in [-108,-36,36,108]:
		for b in [-108,-36,36,108]:
			draw_circle(center+Vector2(a,b)*zoom,2.0*zoom,Color("83aacb"))
	var here := center+game.player.position*zoom
	if game.mission:
		var mark := center+game.objective()*zoom
		var color := GOLD if game.stage==Run.PICKUP else CYAN
		var prev := here
		for wp in game.route:
			var next := center+wp*zoom
			draw_line(prev,next,color,4.0 if full else 2.5,true)
			prev=next
		var route_target := next_route_point(game.player.position,game.route,game.objective(),game.player.district)
		var route_marker := center+route_target*zoom
		if game.player.position.distance_to(route_target)>1.0:
			var diamond_radius := 8.0 if full else 5.0
			var diamond := PackedVector2Array([route_marker+Vector2.UP*diamond_radius,route_marker+Vector2.RIGHT*diamond_radius,route_marker+Vector2.DOWN*diamond_radius,route_marker+Vector2.LEFT*diamond_radius,route_marker+Vector2.UP*diamond_radius])
			draw_polyline(diamond,color,2.0,true)
		draw_circle(mark,10.0 if full else 7.0,color,false,3,true)
		if full:
			label(mark.x+18,mark.y-14,"CARGO" if game.stage==Run.PICKUP else "SAFEHOUSE",20,color)
	if game.stage==Run.HUNT:
		if game.hard_mode:
			var squad := game.squad
			for i in squad.cars.size():
				if not squad.active[i]: continue
				var pos := center+squad.cars[i].position*zoom
				var tint := unit_tint(squad.status_name(i))
				if debug_on: police_path(pos, center, zoom, squad.drivers[i].path, tint)
				draw_circle(pos,10.0 if full else 8.0,Color("051328"))
				draw_circle(pos,10.0 if full else 8.0,tint,false,2.0,true)
				label(pos.x-8,pos.y+5,str(i+1),14 if full else 13,tint,HORIZONTAL_ALIGNMENT_CENTER,16)
		else:
			var unit := center+game.police.position*zoom
			draw_circle(unit,8.0 if full else 5.5,RED)
			if debug_on: police_path(unit,center,zoom,game.driver.path,Color("79cdff"))
		if debug_on: draw_circle(center+game.pursuit.last_seen*zoom,8.0,GOLD,false,2.0)
	var dir := game.player.forward()*(14.0 if full else 10.0)
	var side := dir.orthogonal()*0.65
	draw_circle(here,dir.length()+2.0,Color("042132"))
	draw_colored_polygon(PackedVector2Array([here+dir,here-dir*0.72+side,here-dir*0.72-side]),ICE)


func police_path(origin: Vector2,center: Vector2,zoom: float,path: Array[Vector2],tint: Color) -> void:
	var previous := origin
	for point in path:
		var finish := center+point*zoom
		draw_dashed_line(previous,finish,Color(tint,0.62),2.1,7.0)
		previous=finish


# Route points closer than 7m are normally reached, but don't jump across a
# blocked corner to a point the car cannot see yet. This is a read-only cue;
# the actual navigation, collision and mission state remain untouched.
static func next_route_point(origin: Vector2,route: Array[Vector2],objective: Vector2,district: bool) -> Vector2:
	if route.is_empty():
		return objective if Block.line_clear(origin,objective,0.0,district) else origin
	for i in route.size()-1:
		var point := route[i]
		if point.distance_to(origin)>7.0 or not Block.line_clear(origin,route[i+1],0.35,district):
			return point
	return route.back()


static func turn_cue(forward: Vector2,delta: Vector2) -> String:
	if delta.length()<0.05: return "AT WAYPOINT"
	var angle := forward.angle_to(delta)
	if absf(angle)<0.38: return "STRAIGHT"
	if absf(angle)>2.55: return "TURN AROUND"
	return "STEER LEFT" if angle<0.0 else "STEER RIGHT"


# Separate viewport cue from the car-relative steering words. The marker is
# only a projection of the actual next route point, not a second turn cue.
static func waypoint_screen_position(camera: Camera3D,point: Vector2,district: bool) -> Vector2:
	if camera==null: return Vector2(-1,-1)
	var world := Vector3(point.x,0.32,point.y)
	if camera.is_position_behind(world): return Vector2(-1,-1)
	var from := Vector2(camera.global_position.x,camera.global_position.z)
	if not Block.line_clear(from,point,0.0,district): return Vector2(-1,-1)
	var viewport := camera.get_viewport().get_visible_rect()
	if viewport.size.x<=0.0 or viewport.size.y<=0.0: return Vector2(-1,-1)
	var projected := camera.unproject_position(world)
	return (projected-viewport.position)/viewport.size*Vector2(1920,1080)


func draw_waypoint(point: Vector2,tint: Color) -> void:
	if game.player.position.distance_to(point)<1.0: return
	var px := waypoint_screen_position(follow_camera,point,game.player.district)
	# Top/bottom and side UI panels have priority; the minimap still has a
	# route diamond when the waypoint is off-screen, occluded or in the HUD.
	if not Rect2(80,220,1760,670).has_point(px): return
	if Rect2(42,200,460,118).has_point(px) or Rect2(1558,145,320,220).has_point(px): return
	if Rect2(1570,700,330,340).has_point(px) or Rect2(42,815,259,220).has_point(px): return
	var diamond := PackedVector2Array([px+Vector2.UP*15.0,px+Vector2.RIGHT*15.0,px+Vector2.DOWN*15.0,px+Vector2.LEFT*15.0,px+Vector2.UP*15.0])
	draw_polyline(diamond,Color("061023"),6.0,true)
	draw_polyline(diamond,tint,2.5,true)
	draw_circle(px,2.5,tint)


# The threshold changes wording only; the pursuit meter remains authoritative.
static func contact_title(hard: bool,speed_mps: float) -> String:
	return "CLOSE CONTACT" if hard and speed_mps>12.0 else "BOXED IN"


static func contact_ratio(elapsed_contact: float) -> float:
	return clampf(elapsed_contact/Pursuit.HOLD_TIME,0.0,1.0)


# Read-only landmark colors from actual seeded lot categories. The water
# display is a location aid, not a navigation objective or fake pickup.
static func feature_tint(feature:int)->Color:
	match feature:
		DistrictLayout.RIVER: return Color("236b91")
		DistrictLayout.PARK: return Color("36774a")
		DistrictLayout.PLAZA: return Color("77746b")
		_: return Color("081b30")


static func is_oncoming(g:Run,index:int)->bool:
	if not g.damage_capture or not g.metro or index>=fleet_mobile_count(g):return false
	var unit:=g.squad.cars[index]
	var forward:=g.player.velocity.normalized() if g.player.velocity.length()>7.0 else g.player.forward()
	var delta:=unit.position-g.player.position
	return delta.dot(forward)>8.0 and absf(delta.cross(forward))<18.0 and unit.forward().dot(forward)<-0.6 and unit.velocity.dot(forward)<-2.0

func metro_map(center: Vector2, full: bool) -> void:
	var radius := 450.0 if full else 152.0
	var scale_px := 0.78 if full else 0.84
	var origin := game.player.position
	var frame := Rect2(center-Vector2.ONE*radius,Vector2.ONE*radius*2)
	draw_rect(frame,Color("061326f5"))
	if not game.plain_asphalt:
		var cell := Vector2i((origin/72.0).round())
		var extent := 9 if full else 4
		for x in range(cell.x-extent,cell.x+extent+1):
			for z in range(cell.y-extent,cell.y+extent+1):
				var id := Vector2i(x,z)
				if maxi(absi(x),absi(z))>Metro.R: continue
				var spot := center+(Vector2(id)*72-origin)*scale_px
				var size := Metro.half_width(id)*scale_px
				var tile := Rect2(spot-Vector2.ONE*36*scale_px,Vector2.ONE*72*scale_px)
				if not frame.intersects(tile): continue
				draw_rect(frame.intersection(tile),Color("294969"))
				if size>0:
					var feature:=DistrictLayout.BUILDING if game.road_only else DistrictLayout.feature(id)
					draw_rect(frame.intersection(Rect2(spot-Vector2.ONE*size,Vector2.ONE*size*2)),(Color("927e62") if game.road_only else feature_tint(feature)))
					if full and frame.encloses(tile) and feature==DistrictLayout.RIVER and id in [Vector2i(0,1),Vector2i(-1,1),Vector2i(-2,1)]:
						# Opening source-geometry river is identifiable on the map.
						draw_circle(spot,4.5,Color("8ce0f0"))
				if frame.encloses(tile):
					if Metro.kind(id)==Metro.CUT: draw_line(tile.position,tile.end,Color("819abb"),3)
					if Metro.kind(id)==Metro.CIRCLE: draw_arc(spot,21*scale_px,0,TAU,24,Color("819abb"),2)
	var prev := center
	if game.mission:
		var color:=GOLD if game.stage==Run.PICKUP else CYAN
		for point in game.route:
			var p := center+(point-origin)*scale_px
			var clipped:=clip_map_segment(prev,p,frame.grow(-6.0))
			if clipped.size()==2: draw_line(clipped[0],clipped[1],color,3,true)
			if not frame.grow(-6.0).has_point(p): break
			prev=p
		var target := center+((game.objective()-origin)*scale_px).limit_length(radius-9)
		draw_circle(target,7,color,false,2.5)
		var next:=center+(next_route_point(origin,game.route,game.objective(),true)-origin)*scale_px
		if next.distance_to(center)>2.0 and frame.grow(-8).has_point(next): map_diamond(next,5.5,color)
	if game.stage==Run.HUNT:
		var cars := game.squad.cars if game.metro else [game.police]
		var approaching: Array[Dictionary]=[]
		for i in cars.size():
			if game.metro and not game.squad.active[i]: continue
			var offset:Vector2=cars[i].position-origin
			var at: Vector2 = center+offset*scale_px
			var opposing:=is_oncoming(game,i) if game.metro else false
			var color:=GOLD if game.metro and i>=fleet_mobile_count(game) else (Color("ff894d") if opposing else (CYAN if game.metro and game.squad.intercepting[i] else RED))
			if frame.grow(-8).has_point(at):
				if game.plain_asphalt and i==game.squad.crossing.unit:
					draw_circle(at,11,GOLD,false,2.0,true)
				if opposing:
					var nose:Vector2=cars[i].forward()
					draw_colored_polygon(PackedVector2Array([at+nose*7.0,at-nose*4.0+nose.orthogonal()*4.0,at-nose*4.0-nose.orthogonal()*4.0]),color)
				else: draw_circle(at,5,color)
			elif game.metro and not game.mission and not full and i<fleet_mobile_count(game) and offset.length()<430.0:
				approaching.append({"at":at,"distance":offset.length_squared(),"color":color})
		# A limited number of directional edge ticks reveals real nearby
		# cars just beyond the minimap, not fake radar/spawn events.
		approaching.sort_custom(func(a,b):return a.distance<b.distance)
		for i in mini(4,approaching.size()):
			var data:=approaching[i]
			var line:=clip_map_segment(center,data.at,frame.grow(-9))
			if line.size()!=2: continue
			var edge:=line[1]
			var dir:Vector2=(edge-center).normalized()
			draw_colored_polygon(PackedVector2Array([edge+dir*4,edge-dir*5+dir.orthogonal()*4,edge-dir*5-dir.orthogonal()*4]),data.color)
	if game.rival!=null:
		var target_at:=center+(game.rival.car.position-origin)*scale_px
		var clipped:=clip_map_segment(center,target_at,frame.grow(-9))
		if clipped.size()==2:map_diamond(clipped[1],9.0 if full else 7.0,RIVAL_TINT)
	var nose := game.player.forward()*12
	draw_colored_polygon(PackedVector2Array([center+nose,center-nose*0.75+nose.orthogonal()*0.66,center-nose*0.75-nose.orthogonal()*0.66]),ICE)
	draw_rect(frame,Color("7893ac"),false,1.0)


# Real segment clipping; keeps objective lines inside local minimap instead
# of bending them radially toward a misleading screen edge.
static func clip_map_segment(a:Vector2,b:Vector2,rect:Rect2)->PackedVector2Array:
	var d:=b-a
	var enter:=0.0
	var leave:=1.0
	for axis in 2:
		if absf(d[axis])<0.00001:
			if a[axis]<rect.position[axis] or a[axis]>rect.end[axis]: return PackedVector2Array()
			continue
		var t0:float=(rect.position[axis]-a[axis])/d[axis]
		var t1:float=(rect.end[axis]-a[axis])/d[axis]
		enter=maxf(enter,minf(t0,t1));leave=minf(leave,maxf(t0,t1))
		if enter>leave: return PackedVector2Array()
	return PackedVector2Array([a+d*enter,a+d*leave])

func map_diamond(p:Vector2,r:float,tint:Color)->void:
	draw_polyline(PackedVector2Array([p+Vector2.UP*r,p+Vector2.RIGHT*r,p+Vector2.DOWN*r,p+Vector2.LEFT*r,p+Vector2.UP*r]),tint,2.0,true)

static func atlas_position(world:Vector2,center:Vector2,radius:float)->Vector2:
	return center+world.clampf(-Metro.LIMIT,Metro.LIMIT)*(radius/Metro.LIMIT)

func metro_city_atlas(center:Vector2)->void:
	var radius:=425.0
	var rect:=Rect2(center-Vector2.ONE*radius,Vector2.ONE*radius*2.0)
	draw_rect(rect,Color("061326f5"))
	# At whole-city scale, a legible major-road diagram with the exact
	# current route; local zoom displays individual diagonals and circles.
	for n in range(-8,9):
		var v:=float(n)*576.0*(radius/Metro.LIMIT)
		if absf(v)>radius: continue
		draw_line(Vector2(center.x+v,rect.position.y),Vector2(center.x+v,rect.end.y),Color("193149"),1.1)
		draw_line(Vector2(rect.position.x,center.y+v),Vector2(rect.end.x,center.y+v),Color("193149"),1.1)
	var here:=atlas_position(game.player.position,center,radius)
	if game.mission:
		var tint:=GOLD if game.stage==Run.PICKUP else CYAN
		var prev:=here
		for wp in game.route:
			var next:=atlas_position(wp,center,radius)
			draw_line(prev,next,tint,2.5,true)
			prev=next
		var goal:=atlas_position(game.objective(),center,radius)
		map_diamond(goal,7.0,tint)
	if game.stage==Run.HUNT and game.hard_mode:
		for i in game.squad.cars.size():
			if game.squad.active[i]: draw_circle(atlas_position(game.squad.cars[i].position,center,radius),3.0,GOLD if game.metro and i>=fleet_mobile_count(game) else (CYAN if game.squad.intercepting[i] else RED))
	draw_circle(here,7.0,ICE)
	draw_rect(rect,Color("7893ac"),false,1.6)
	label(center.x-radius,center.y-radius-15,("OPEN ROAD NETWORK · Z LOCAL DETAIL" if game.road_only else "WHOLE CITY · MAJOR ROAD DIAGRAM · Z LOCAL DETAIL"),17,MUTED)

static func rival_bearing(g:Run)->String:
	if g.rival==null:return ""
	var delta:=g.rival.car.position-g.player.position
	if delta.length()<0.1:return "CLOSE"
	var angle:=g.player.forward().angle_to(delta)
	if absf(angle)<0.45:return "AHEAD"
	if absf(angle)>2.5:return "BEHIND"
	return "LEFT" if angle<0.0 else "RIGHT"

func draw_rival_marker(mobile:bool)->void:
	if follow_camera==null or game.rival==null:return
	var point:=game.rival.car.position
	if game.rival.gap(game.player)>330.0:return
	var world:=Vector3(point.x,RoadProfile.height(point)+2.0,point.y)
	if follow_camera.is_position_behind(world):return
	var vp:=follow_camera.get_viewport().get_visible_rect().size
	if vp.x<=0.0 or vp.y<=0.0:return
	var px:=follow_camera.unproject_position(world)/vp*size
	var margin:=12.0 if mobile else 25.0
	# Never cover the controls/primary HUD. Radar and bearing remain when
	# the actual world projection is outside the usable road view.
	if mobile:
		if not Rect2(margin,size.y*0.27,size.x-2*margin,size.y*0.34).has_point(px):return
	else:
		if not Rect2(80,215,1760,570).has_point(px):return
		if Rect2(1545,180,355,200).has_point(px):return
	var r:=6.0 if mobile else 12.0
	draw_colored_polygon(PackedVector2Array([px+Vector2.UP*r,px+Vector2.RIGHT*r,px+Vector2.DOWN*r,px+Vector2.LEFT*r]),Color("071b36"))
	map_diamond(px,r,RIVAL_TINT)
	if not mobile:
		label(px.x-92,px.y-17,"TARGET",18,RIVAL_TINT,HORIZONTAL_ALIGNMENT_CENTER,184)
