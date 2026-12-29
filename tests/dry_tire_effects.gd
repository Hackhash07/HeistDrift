extends SceneTree
const FX=preload("res://art/dry_tire_effects.gd")
const Coupe=preload("res://art/coupe.gd")
const Car=preload("res://game/car.gd")
var checks:=0
var failures:=0

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",label)

func _initialize()->void:go.call_deferred()

func go()->void:
	var fx:=FX.new()
	root.add_child(fx)
	var model:=Coupe.new()
	root.add_child(model);model.build(false)
	fx.configure_from_wheels(model.wheels)
	check(fx.rear_contacts.size()==2 and absf(fx.rear_contacts[0].x+1.6107)<0.01 and absf(fx.rear_contacts[1].x+1.6107)<0.01 and fx.rear_contacts[0].y<0 and fx.rear_contacts[1].y>0,"actual imported rear wheel positions")
	check(fx.tire_widths[0]>0.17 and fx.tire_widths[0]<0.46 and fx.tire_widths[1]>0.17 and fx.tire_widths[1]<0.46,"source tire widths")
	print("Rear contact source coordinates ",fx.rear_contacts," widths ",fx.tire_widths)
	var pose:=fx.contacts(Vector2(12,36),PI/2.0)
	check(pose[0].distance_to(Vector2(12.9544,34.3893))<0.01 and pose[1].distance_to(Vector2(11.0557,34.3893))<0.01,"contact rotation transforms with car")
	var smoke_material:ShaderMaterial=fx.smoke_node.multimesh.mesh.material
	var atlas:Texture2D=smoke_material.get_shader_parameter("puff_atlas")
	var atlas_data:=atlas.get_image()
	var max_alpha:=0.0
	var min_alpha:=1.0
	for i in range(96):
		var q:=atlas_data.get_pixel(i,48).a
		max_alpha=maxf(max_alpha,q);min_alpha=minf(min_alpha,q)
	check(atlas.get_width()==192 and atlas.get_height()==192 and min_alpha<0.02 and max_alpha>0.45,"four generated irregular soft density sprites")
	check(fx.smoke_node.multimesh.instance_count==FX.SMOKE_CAP and fx.debris_node.multimesh.instance_count==FX.DEBRIS_CAP and fx.marks.multimesh.instance_count==FX.MARK_CAP,"bounded three-pool renderer")
	var pos:=Vector2.ZERO
	for i in 60:
		pos+=Vector2(20,0)/60.0
		fx.tick_sample(pos,0,Vector2(20,0),0.0,1.0/60.0)
	check(fx.smoke.is_empty() and fx.debris.is_empty() and fx.mark_count==0,"ordinary fast rolling produces no smoke or marks")
	for i in 60:fx.tick_sample(pos,0,Vector2.ZERO,1.0,1.0/60.0)
	check(fx.smoke.is_empty() and fx.debris.is_empty() and fx.mark_count==0,"no smoke for stationary car")
	var max_smoke:=0
	var max_debris:=0
	var oldest_height:=0.0
	var origin_ok:=true
	var all_mark_spacing:=true
	for i in 180:
		pos+=Vector2(17,7)/60.0
		fx.tick_sample(pos,0,Vector2(17,7),0.94,1.0/60.0)
		max_smoke=maxi(max_smoke,fx.smoke.size())
		max_debris=maxi(max_debris,fx.debris.size())
		for p in fx.smoke:
			if p.age<0.0001:
				var rear:=fx.contacts(pos,0)
				origin_ok=origin_ok and absf(p.position.y-FX.CONTACT_HEIGHT)<0.001 and minf(Vector2(p.position.x,p.position.z).distance_to(rear[0]),Vector2(p.position.x,p.position.z).distance_to(rear[1]))<0.5
			oldest_height=maxf(oldest_height,p.position.y)
	check(max_smoke>=30 and max_smoke<=FX.SMOKE_CAP and max_debris>0 and max_debris<=FX.DEBRIS_CAP,"strong actual slip produces bounded rolling smoke and rubber debris")
	check(origin_ok and oldest_height>0.55 and oldest_height<1.6,"new puffs originate at tire contact, old puffs rise gradually")
	for data in fx.mark_records:
		var start_at:Vector2=data.start
		var end_at:Vector2=data.end
		all_mark_spacing=all_mark_spacing and start_at.distance_to(end_at)<=FX.MARK_MAX_SEGMENT+0.001 and start_at.distance_to(end_at)>0.01 and absf(data.pose.origin.y-0.012)<0.001 and data.width>0.17 and data.width<0.50
	check(fx.mark_count>100 and all_mark_spacing,"persistent marks use short true contact strokes and tiny visual offset")
	var mark_count:=fx.mark_count
	var p:=fx.smoke[0]
	var world_before:=p.position
	var car_before:=pos
	pos+=Vector2(15,0)
	fx.tick_sample(pos,0,Vector2(17,7),0.0,1.0/60.0,false)
	check(p.position.distance_to(world_before)<0.25 and pos.distance_to(car_before)>14.0,"smoke remains in world after car moves away")
	for i in 130:fx.tick_sample(pos,0,Vector2.ZERO,0.0,1.0/60.0,false)
	check(fx.smoke.is_empty() and fx.debris.is_empty() and fx.mark_count==mark_count,"smoke/debris dissipate after release; rubber marks persist")
	fx.tick_sample(pos,0,Vector2(20,0),1.0,1.0/60.0)
	pos+=Vector2(20,0)
	fx.tick_sample(pos,0,Vector2(20,0),1.0,1.0/60.0)
	check(fx.mark_count==mark_count,"teleport never paints a long diagonal line")
	for i in FX.MARK_CAP+50:fx.write_mark(Vector2(i*0.35,0),Vector2(i*0.35+0.35,0),0.3,0.8)
	check(fx.mark_count==FX.MARK_CAP and fx.mark_records.size()==FX.MARK_CAP and fx.mark_total>FX.MARK_CAP,"bounded ring reuses oldest rubber segments")
	print("Peak smoke ",max_smoke," debris ",max_debris," measured puff height ",oldest_height," persistent marks after 3s drift ",mark_count)
	fx.reset()
	check(fx.mark_count==0 and fx.mark_records.is_empty() and fx.smoke.is_empty() and fx.debris.is_empty(),"restart clears all effect state")
	# Live Car-to-effect API uses physical rear energy, not a manual
	# slipping flag. The actual dry dynamics property is now available.
	var car:=Car.new()
	car.velocity=Vector2(20,7)
	car.rear_slip_energy=0.9
	car.realistic_dry=false
	for i in 30:
		car.position+=car.velocity/60.0
		fx.tick(car,1.0/60.0,true)
	check(fx.smoke.is_empty() and fx.mark_count==0,"non-dry physics mode does not trigger dry effect")
	car.realistic_dry=true
	car.wet_road=true
	for i in 30:
		car.position+=car.velocity/60.0
		fx.tick(car,1.0/60.0,true)
	check(fx.smoke.is_empty() and fx.mark_count==0,"wet mode does not trigger dry effect")
	car.wet_road=false
	for i in 30:
		car.position+=car.velocity/60.0
		fx.tick(car,1.0/60.0,true)
	check(fx.smoke.size()>10 and fx.mark_count>10,"live Car energy activates actual dry effects")
	fx.reset()
	print(checks," dry contact visual checks, ",failures," failures")
	quit(1 if failures else 0)
