extends SceneTree
const FX=preload("res://art/arena_weapon_fx.gd")
const Audio=preload("res://art/arena_audio.gd")
const Arena=preload("res://game/arena_view.gd")
var failures:=0
var checks:=0
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",label)
func _initialize()->void:
	run.call_deferred()
func run()->void:
	var types=["pulse","rapid","spread","orb","arc","burst","snare","freeze","mine","orbit","invulnerability","decoy","beam","shield","turbo"]
	var names:Dictionary={}
	for k in types:
		var item:=FX.info(k)
		check(item.size()==3 and not names.has(item[0]) and not str(item[1]).is_empty(),"distinct HUD label "+k)
		names[item[0]]=true
		var object:=FX.mount(k)
		root.add_child(object)
		check(object.get_child_count()>=3,"visible equipped module "+k)
		object.free()
		var shot:=FX.projectile(k)
		root.add_child(shot)
		check(shot.get_child_count()>=2,"visible effect geometry "+k)
		shot.free()
		var effect:=FX.effect(k,3.0,Vector3(5,0,4))
		root.add_child(effect)
		check(effect.get_child_count()>=1,"effect indicator "+k)
		effect.free()
	var audio:=Audio.new();root.add_child(audio)
	for cue in ["pickup","fire","hit","empty"]:
		var clip:AudioStreamWAV=audio.clips[cue]
		check(clip.data.size()>1000 and clip.mix_rate==16000,"synthesized cue "+cue)
	audio.free()
	var arena:=Arena.new()
	arena.setup("A");root.add_child(arena)
	arena.set_process(false);arena.set_physics_process(false)
	var player:Dictionary={"id":"A","name":"Driver","x":0.0,"z":0.0,"heading":0.0,"vx":0.0,"vz":0.0,"health":100,"score":0,"alive":true,"weapon":"pulse","ammo":3}
	var snap:Dictionary={"players":[player],"crates":[{"id":"box","x":10.0,"z":0.0,"kind":"mystery","available":true}],"projectiles":[],"effects":[],"started":true,"round_over":false,"time_left":180.0}
	arena.apply_snapshot(snap)
	check(arena.actors["A"].module.get_child_count()>=3 and arena.weapon_label.text=="PULSE VOLLEY","equipped starter weapon visible in real view")
	for k in types:
		if k in ["shield","turbo","invulnerability"]:continue
		player.weapon=k;player.ammo=5
		arena.apply_snapshot(snap)
		check(arena.actors["A"].equip==k and arena.actors["A"].module.get_child_count()>=3 and arena.weapon_label.text==str(FX.info(k)[0]),"actual network snapshot equips and labels "+k)
		check(arena.touch_overlay.equipped==k and arena.touch_overlay.ammo==5,"fire control displays actual remaining charges "+k)
	player.ammo=4
	arena.apply_snapshot(snap)
	check(arena.weapon_audio.last_cue=="fire","firing cue follows authoritative ammo decrement")
	snap.projectiles=[{"id":9,"kind":"arc","x":8.0,"z":0.0,"height":3.0,"heading":0.0}]
	snap.effects=[{"id":8,"kind":"burst","x":10.0,"z":0.0,"radius":12.0,"remaining":0.3}]
	arena.apply_snapshot(snap)
	check(is_equal_approx(arena.projectiles["9"].target.y,3.76) and arena.arena_effects.has("8"),"height and blast ring use server effect data")
	snap.projectiles=[];snap.effects=[]
	arena.apply_snapshot(snap)
	check(arena.projectiles.is_empty() and arena.arena_effects.is_empty(),"expired weapon effects removed")
	arena.queue_free()
	await process_frame
	print(checks," arena equipment art checks, ",failures," failures")
	quit(1 if failures else 0)
