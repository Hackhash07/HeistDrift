extends Control
# Standalone solo-chase touchscreen input/visuals. No lobby, network,
# pickups or arena dependency. Finger indices hold independent actions.
signal restart_requested
signal mute_requested
signal mode_changed
const LABELS:={"left":"LEFT","right":"RIGHT","throttle":"GO","brake":"BRAKE","drift":"DRIFT","rear":"REAR","restart":"RESTART","mute":"SOUND"}
var touch_mode:=false
var muted:=false
var zones:Dictionary={}
var fingers:Dictionary={}
var actions:Dictionary={}
var last_view:=Vector2.ZERO
var force_touch:=false

static func layout(view:Vector2)->Dictionary:
	var short:=minf(view.x,view.y)
	var portrait:=view.y>view.x
	var side:float
	var margin:float
	var gap:float
	if portrait:
		margin=maxf(8.0,view.x*0.030)
		gap=maxf(6.0,view.x*0.023)
		side=maxf(26.0,minf((view.x-2.0*margin-3.0*gap)/4.0,view.y*0.125))
	else:
		side=maxf(26.0,minf(short*0.205,view.x*0.218))
		margin=maxf(5.0,short*0.035)
		gap=side*0.12
	var y:=view.y-margin-side
	var right:=view.x-margin-side
	var inner:=right-side-gap
	var result:Dictionary={"left":Rect2(margin,y,side,side),"right":Rect2(margin+side+gap,y,side,side),
		"throttle":Rect2(right,y-side-gap,side,side),"brake":Rect2(right,y,side,side),
		"drift":Rect2(inner,y-side-gap,side,side),"rear":Rect2(inner,y,side,side)}
	var u:=clampf(view.x/390.0,0.78,1.4)
	var utility_y:=219.0*u if portrait else 18.0+65.0*clampf(short/390.0,0.72,1.30)
	var utility_width:=maxf(64.0,74.0*u) if portrait else 84.0
	var utility_height:=maxf(48.0,42.0*u)
	result["restart"]=Rect2(margin,utility_y,utility_width,utility_height)
	result["mute"]=Rect2(view.x-margin-utility_width,utility_y,utility_width,utility_height)
	if portrait:
		for action in ["restart","mute"]:
			var key:String="left" if action=="restart" else "right"
			result[action]=Rect2(result[key].position.x,y-gap-utility_height,side,utility_height)
	return result

func _ready()->void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()

func configure(view:Vector2,automatic:bool=true)->void:
	if view.x<1 or view.y<1:return
	if last_view.distance_to(view)>1.0:clear_holds()
	last_view=view
	zones=layout(view)
	var before:=touch_mode
	if automatic:
		touch_mode=force_touch or view.y>view.x or DisplayServer.is_touchscreen_available() or (OS.has_feature("web") and view.x<950.0)
	visible=touch_mode
	queue_redraw()
	if before!=touch_mode:mode_changed.emit()

func action_at(p:Vector2,include_utility:=true)->String:
	for action in zones:
		if not include_utility and action in ["restart","mute"]:continue
		var rect:Rect2=zones[action]
		if rect.has_point(p):return str(action)
	return ""

func press(index:int,p:Vector2,pressed:bool)->bool:
	if pressed:
		var action:=action_at(p)
		if action=="restart":
			restart_requested.emit();return true
		if action=="mute":
			mute_requested.emit();return true
		fingers[index]=true
		if action.is_empty():actions.erase(index)
		else:actions[index]=action
		queue_redraw()
		return not action.is_empty()
	var known:=fingers.has(index)
	fingers.erase(index);actions.erase(index);queue_redraw()
	return known

func drag(index:int,p:Vector2)->bool:
	if not fingers.has(index):return false
	var action:=action_at(p,false)
	if action.is_empty():actions.erase(index)
	else:actions[index]=action
	queue_redraw()
	return true

func state()->Dictionary:
	var flags:Dictionary={}
	for action in actions.values():flags[action]=true
	return {"throttle":float(flags.has("throttle"))-float(flags.has("brake")),
		"turn":float(flags.has("right"))-float(flags.has("left")),"drift":flags.has("drift"),"rear":flags.has("rear")}

func clear_holds()->void:
	actions.clear();fingers.clear();queue_redraw()

func _input(event:InputEvent)->void:
	if event is InputEventScreenTouch:
		if not touch_mode:
			force_touch=true
			configure(get_viewport().get_visible_rect().size)
		if press(event.index,event.position,event.pressed and not event.canceled):
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and touch_mode:
		if drag(event.index,event.position):get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and touch_mode and event.button_index==MOUSE_BUTTON_LEFT and event.device!=InputEvent.DEVICE_ID_EMULATION:
		if press(-999,event.position,event.pressed):get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and touch_mode:
		if drag(-999,event.position):get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_T:
		force_touch=not touch_mode
		clear_holds()
		configure(get_viewport().get_visible_rect().size)
		get_viewport().set_input_as_handled()

func _notification(what:int)->void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT or what==NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		clear_holds()

func _draw()->void:
	if not touch_mode:return
	var font:=ThemeDB.fallback_font
	for action in zones:
		var rect:Rect2=zones[action]
		var pressed:=actions.values().has(action)
		var accent:Color={"throttle":Color("6ce0bb"),"brake":Color("ffab87"),"drift":Color("e6b5ff"),"rear":Color("aed7f3"),"restart":Color("ffc47e"),"mute":Color("a2c9ee")}.get(action,Color("aee8f6"))
		var style:=StyleBoxFlat.new()
		style.bg_color=Color(accent.r*0.23,accent.g*0.23,accent.b*0.23,0.9) if pressed else Color(0.022,0.038,0.055,0.78)
		style.border_color=accent if pressed else Color(accent.r,accent.g,accent.b,0.78)
		style.set_border_width_all(2)
		style.set_corner_radius_all(maxi(8,roundi(rect.size.y*0.18)))
		draw_style_box(style,rect)
		var title:String="MUTED" if action=="mute" and muted else LABELS[action]
		var f:=maxi(12,roundi(rect.size.x*(0.27 if title.length()<3 else 0.17)))
		var width:=font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,f).x
		draw_string(font,rect.get_center()+Vector2(-width*0.5,font.get_ascent(f)*0.42),title,HORIZONTAL_ALIGNMENT_LEFT,-1,f,accent.lightened(0.12))
