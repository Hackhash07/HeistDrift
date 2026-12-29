extends SceneTree
const Sound=preload("res://game/sound.gd")
const Run=preload("res://game/run.gd")
const Pursuit=preload("res://ai/pursuit.gd")
var checks:=0
var failed:=0

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failed+=1
		printerr("FAIL ",label)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var sound:=Sound.new()
	root.add_child(sound)
	sound.build_spatial_sirens()
	check(sound.siren_voices.size()==Sound.SIREN_VOICES,"fixed four-source pool")
	check(sound.listener.is_current(),"dedicated listener current")
	var classic:=Run.new()
	classic.started=true
	classic.player.position=Vector2.ZERO
	classic.police.position=Vector2(4,0)
	var close:=sound.siren_sources(classic)
	check(close.size()==1 and close[0].unit==0 and is_equal_approx(close[0].gain,Sound.SIREN_MAX_GAIN),"single classic source at 4 m")
	check(close[0].position==Vector3(4,Sound.SIREN_HEIGHT,0),"actual police world X/Z")
	var gains:=PackedFloat32Array()
	for distance: float in [4.,20.,40.,60.,80.,90.]:
		classic.police.position=Vector2(distance,0)
		var src:=sound.siren_sources(classic)
		gains.append(src[0].gain if not src.is_empty() else 0.0)
	check(gains[0]>gains[1] and gains[1]>gains[2] and gains[2]>gains[3] and gains[3]>gains[4] and gains[4]>gains[5],"strict distance attenuation until silence")
	print("Distance 4/20/40/60/80/90 m linear gains ",gains)
	classic.police.position=Vector2(30,0)
	classic.player.velocity=Vector2(20,0)
	classic.police.velocity=Vector2(-20,0)
	var approach: float=sound.siren_sources(classic)[0].pitch
	classic.player.velocity=Vector2(-20,0)
	classic.police.velocity=Vector2(20,0)
	var recede: float=sound.siren_sources(classic)[0].pitch
	check(approach>1.0 and recede<1.0 and is_equal_approx(approach,363.0/323.0) and is_equal_approx(recede,323.0/363.0),"calculated radial Doppler")
	print("40 m/s closure / separation pitch ",approach," / ",recede)
	classic.police.velocity=classic.player.velocity
	check(is_equal_approx(sound.siren_sources(classic)[0].pitch,1.0),"co-moving vehicles no Doppler")
	classic.police.position=Vector2.ZERO
	check(is_equal_approx(sound.siren_sources(classic)[0].pitch,1.0),"zero-distance Doppler finite")
	classic.police.position=Vector2(30,0)
	var tracked: float=sound.siren_sources(classic)[0].gain
	classic.pursuit.unseen_time=1.0
	check(is_equal_approx(sound.siren_sources(classic)[0].gain,tracked*0.64),"searching quiets siren")
	classic.stage=Run.RETURN
	check(sound.siren_sources(classic).is_empty() and sound.mix_levels(classic)[2]==0.0,"post-escape no siren target")
	classic.stage=Run.PICKUP
	check(sound.siren_sources(classic).is_empty(),"prepickup silent")
	classic.stage=Run.HUNT
	classic.pursuit.state=Pursuit.CAUGHT
	check(sound.siren_sources(classic).is_empty(),"caught no siren target")
	var metro:=Run.new(true,false,true,true)
	metro.started=true
	metro.player.position=Vector2.ZERO
	for i in metro.squad.cars.size():
		metro.squad.active[i]=true
		metro.squad.cars[i].position=Vector2(10.0+i,0)
	metro.squad.active[0]=false
	var nearby:=sound.siren_sources(metro)
	check(nearby.size()==4 and nearby[0].unit==1 and nearby[3].unit==4,"four nearest active out of 22")
	var total:=0.0
	for source in nearby: total+=float(source.gain)
	check(total<=Sound.SIREN_TOTAL_GAIN+0.00001 and total>0.11,"crowd gain cap")
	check(absf(sound.mix_levels(metro)[2]-total)<0.001 and sound.mix_levels(metro).size()==8,"compatibility mix includes spatial gain budget")
	print("22-unit theoretical near-source aggregate ",total," (~",linear_to_db(total)," dB)")
	for i in 60: sound.sync_spatial_sirens(metro,1.0/60.0,true,total)
	check(sound.siren_unit==[1,2,3,4],"stable assignments after fade-in")
	var gain_sum:=0.0
	for voice in sound.siren_voices:
		gain_sum+=voice.volume_linear
		check(voice.attenuation_model==AudioStreamPlayer3D.ATTENUATION_DISABLED and voice.doppler_tracking==AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED,"native spatial panner; no duplicate attenuation/Doppler")
	check(gain_sum<=Sound.SIREN_TOTAL_GAIN+0.00001 and gain_sum>0.11,"smoothed steady-state budget")
	var first:=sound.siren_unit.find(1)
	metro.squad.cars[1].position=Vector2(-7,8)
	sound.sync_spatial_sirens(metro,1.0/60.0,true,total)
	check(sound.siren_voices[first].global_position==Vector3(-7,Sound.SIREN_HEIGHT,8),"source follows moving car")
	metro.player.position=Vector2(1,2)
	sound.sync_spatial_sirens(metro,1.0/60.0,true,total)
	check(sound.listener.global_position==Vector3(1,1.25,2),"listener follows cabin")
	metro.squad.cars[1].position=Vector2(140,0)
	metro.squad.cars[5].position=Vector2(-6,12)
	for i in 70:
		sound.sync_spatial_sirens(metro,1.0/60.0,true,total)
		var sum_gain:=0.0
		for voice in sound.siren_voices: sum_gain+=voice.volume_linear
		if sum_gain>Sound.SIREN_TOTAL_GAIN+0.00001:
			check(false,"crossfade obeys cap")
	check(not sound.siren_unit.has(1) and sound.siren_unit.has(5),"faded distant source recycled for actual nearby unit")
	sound.sync_spatial_sirens(metro,1.0/60.0,false,0.0)
	var silent:=true
	for voice in sound.siren_voices: silent = silent and not voice.playing and voice.volume_linear==0.0
	check(sound.siren_unit==[-1,-1,-1,-1] and silent,"focus/mute disables all sirens immediately")
	sound.sync_spatial_sirens(metro,1.0/60.0,true,total)
	var new_game:=Run.new(true,true,true,true)
	sound.sync_spatial_sirens(new_game,1.0/60.0,true,0.0)
	check(sound.siren_unit==[-1,-1,-1,-1],"new run no stale voices")
	sound.shutdown()
	check(sound.siren_voices.is_empty(),"cleanup releases audio pool")
	await process_frame
	sound.queue_free()
	await process_frame
	print(checks," spatial audio checks, ",failed," failures")
	quit(1 if failed else 0)
