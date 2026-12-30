extends Control
# Standalone solo-chase touchscreen input/visuals. No lobby, network,
# pickups or arena dependency. Finger indices hold independent actions.
signal restart_requested
signal mode_changed
const LABELS:={"left":"LEFT","right":"RIGHT","throttle":"GAS","brake":"BRAKE"}
var touch_mode:=false
var restart_area:=Rect2()
var round_finished:=false
var zones:Dictionary={}
var fingers:Dictionary={}
var actions:Dictionary={}
var last_view:=Vector2.ZERO
var force_touch:=false

static func layout(view:Vector2)->Dictionary:
	# Steering sits under the left thumb. Pedals stack under the right thumb.
	var short:=minf(view.x,view.y)
	var margin:=maxf(8.0,short*0.035)
	var gap:=maxf(8.0,short*0.025)
	var side:=maxf(48.0,minf(short*0.22,minf((view.x-2.0*margin-gap)/2.0,(view.y-2.0*margin-gap)/2.0)))
	var y:=view.y-margin-side
	var right:=view.x-margin-side
	return {"left":Rect2(margin,y,side,side),
		"right":Rect2(margin+side+gap,y,side,side),
		"throttle":Rect2(right,y-side-gap,side,side),
		"brake":Rect2(right,y,side,side)}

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

func set_round_finished(value:bool,area:Rect2=Rect2())->void:
	restart_area=area if value else Rect2()
	if round_finished==value:return
	round_finished=value
	clear_holds()

func action_at(p:Vector2)->String:
	if round_finished:return ""
	for action in zones:
		var rect:Rect2=zones[action]
		if rect.has_point(p):return str(action)
	return ""

func press(index:int,p:Vector2,pressed:bool)->bool:
	if pressed:
		if restart_area.has_point(p) and restart_area.has_area():
			restart_requested.emit()
			return true
		var action:=action_at(p)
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
	var action:=action_at(p)
	if action.is_empty():actions.erase(index)
	else:actions[index]=action
	queue_redraw()
	return true

func state()->Dictionary:
	var flags:Dictionary={}
	for action in actions.values():flags[action]=true
	return {"throttle":float(flags.has("throttle"))-float(flags.has("brake")),
		"turn":float(flags.has("right"))-float(flags.has("left"))}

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
	if not touch_mode or round_finished:return
	var font:=ThemeDB.fallback_font
	for action in zones:
		var rect:Rect2=zones[action]
		var pressed:=actions.values().has(action)
		var accent:Color={"throttle":Color("6ce0bb"),"brake":Color("ffab87")}.get(action,Color("aee8f6"))
		var style:=StyleBoxFlat.new()
		style.bg_color=Color(accent.r*0.23,accent.g*0.23,accent.b*0.23,0.9) if pressed else Color(0.022,0.038,0.055,0.78)
		style.border_color=accent if pressed else Color(accent.r,accent.g,accent.b,0.78)
		style.set_border_width_all(2)
		style.set_corner_radius_all(maxi(8,roundi(rect.size.y*0.18)))
		draw_style_box(style,rect)
		var title:String=LABELS[action]
		var f:=maxi(11,roundi(rect.size.x*0.15))
		var center:=rect.get_center()
		var direction:Vector2={"left":Vector2.LEFT,"right":Vector2.RIGHT,"throttle":Vector2.UP,"brake":Vector2.DOWN}[action]
		var across:=direction.orthogonal()
		var tip:=center+Vector2(0,-rect.size.y*0.10)
		var radius:=rect.size.x*0.15
		draw_line(tip-direction*radius*0.65,tip+direction*radius,accent,2.5,true)
		draw_line(tip+direction*radius,tip+across*radius*0.65,accent,2.5,true)
		draw_line(tip+direction*radius,tip-across*radius*0.65,accent,2.5,true)
		var width:=font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,f).x
		draw_string(font,Vector2(center.x-width*0.5,center.y+rect.size.y*0.29),title,HORIZONTAL_ALIGNMENT_LEFT,-1,f,accent.lightened(0.12))
