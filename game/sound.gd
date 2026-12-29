extends Node

const Run = preload("res://game/run.gd")
const RATE := 22050
const SIREN_VOICES := 4
const SIREN_RANGE := 90.0
const SIREN_MAX_GAIN := 0.082
const SIREN_TOTAL_GAIN := 0.115
const SOUND_SPEED := 343.0
const SIREN_HEIGHT := 1.45
var previous_hit := 0.0
var gear := 0
var shift_left:=0.0
var siren_tones:Array[AudioStreamWAV]=[]
const Profile=preload("res://game/road_profile.gd")
var muted := false
var voices: Array[AudioStreamPlayer] = []
var siren_voices: Array[AudioStreamPlayer3D] = []
var siren_unit: Array[int] = []
var listener: AudioListener3D
var previous_game: Run


func _ready() -> void:
	if DisplayServer.get_name()=="headless":
		return
	for index in range(8):
		var voice := AudioStreamPlayer.new()
		# Keep the eight-layer API, but never play the siren as a centered 2D loop.
		if index != 2: voice.stream = waveform(index)
		voice.volume_db = -70.0
		add_child(voice)
		voices.append(voice)
	build_spatial_sirens()


func build_spatial_sirens() -> void:
	if not siren_voices.is_empty(): return
	listener = AudioListener3D.new()
	listener.top_level = true
	add_child(listener)
	listener.make_current()
	siren_tones=[waveform(2),waveform(8),waveform(9)]
	for i in range(SIREN_VOICES):
		var source := AudioStreamPlayer3D.new()
		source.top_level = true
		source.stream = siren_tones[i%3]
		# Distance gain and Doppler are calculated from the actual vehicles;
		# Godot handles stereo panning only, not a second attenuation curve.
		source.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		source.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		source.max_distance = 0.0
		source.panning_strength = 1.0
		source.volume_linear = 0.0
		add_child(source)
		siren_voices.append(source)
		siren_unit.append(-1)


# Deterministic nearest active units. Hard/Metro uses the squad, classic uses
# only its real primary chaser. No inactive/finished/post-escape sources.
func siren_sources(game: Run) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	if game.stage != Run.HUNT or game.finished(): return results
	var count := game.squad.cars.size() if game.hard_mode else 1
	for i in range(count):
		if game.hard_mode and not game.squad.active[i]: continue
		var car := game.squad.cars[i] if game.hard_mode else game.police
		var delta := car.position-game.player.position
		var distance := delta.length()
		if distance >= SIREN_RANGE: continue
		var gain := SIREN_MAX_GAIN*(1.0-smoothstep(4.0,SIREN_RANGE,distance))
		if game.pursuit.unseen_time>0.0: gain *= 0.64
		# Radial source and listener velocities; clamp extreme near-contact
		# numerical fluctuations and never divide by zero.
		var direction := delta.normalized()
		var listener_toward := clampf(game.player.velocity.dot(direction),-42.0,42.0)
		var source_away := clampf(car.velocity.dot(direction),-42.0,42.0)
		var pitch := clampf((SOUND_SPEED+listener_toward)/(SOUND_SPEED+source_away),0.86,1.14)
		var altitude:=Profile.height(car.position) if game.plain_asphalt else 0.0
		results.append({"unit":i,"position":Vector3(car.position.x,SIREN_HEIGHT+altitude,car.position.y),"distance":distance,"gain":gain,"pitch":pitch})
	results.sort_custom(func(a,b): return a.distance < b.distance or (is_equal_approx(a.distance,b.distance) and a.unit < b.unit))
	if results.size()>SIREN_VOICES: results.resize(SIREN_VOICES)
	var gain_sum := 0.0
	for source in results: gain_sum += float(source.gain)
	if gain_sum>SIREN_TOTAL_GAIN:
		for source in results: source.gain *= SIREN_TOTAL_GAIN/gain_sum
	return results


func clear_spatial_sirens() -> void:
	for i in siren_voices.size():
		siren_voices[i].stop()
		siren_voices[i].volume_linear=0.0
		siren_unit[i]=-1


func sync_spatial_sirens(game: Run, dt: float, enabled: bool, target_budget: float) -> void:
	if siren_voices.is_empty(): return
	if previous_game != game:
		clear_spatial_sirens()
		previous_game=game
	# Listener is at the runner's cabin, with horizontal view orientation.
	# This avoids a close pursuer being centered just behind the chase camera.
	var forward := game.player.forward()
	var camera := get_viewport().get_camera_3d()
	if is_instance_valid(camera):
		var view_forward := -camera.global_basis.z
		var planar := Vector2(view_forward.x,view_forward.z)
		if planar.length_squared()>0.04: forward=planar.normalized()
	var position := Vector3(game.player.position.x,1.25,game.player.position.y)
	if game.plain_asphalt:position.y+=Profile.height(game.player.position)
	listener.global_transform = Transform3D(Basis.looking_at(Vector3(forward.x,0,forward.y)),position)
	if not enabled:
		clear_spatial_sirens()
		return
	var candidates := siren_sources(game)
	var by_unit := {}
	var raw_total := 0.0
	for entry in candidates:
		by_unit[entry.unit]=entry
		raw_total+=float(entry.gain)
	var scale := minf(1.0,target_budget/maxf(raw_total,0.0001))
	var rise := 1.0-exp(-dt*9.0)
	var fall := 1.0-exp(-dt*12.0)
	# Existing nearby slots keep their phase and position. Outgoing sources
	# follow their old cruiser while fading; reuse only when effectively silent.
	for i in siren_voices.size():
		var voice := siren_voices[i]
		var unit := siren_unit[i]
		if unit<0: continue
		if by_unit.has(unit):
			var entry: Dictionary = by_unit[unit]
			voice.global_position=entry.position
			voice.pitch_scale=lerpf(voice.pitch_scale,entry.pitch,rise)
			voice.volume_linear=lerpf(voice.volume_linear,float(entry.gain)*scale,rise)
		else:
			var car := game.squad.cars[unit] if game.hard_mode else game.police
			voice.global_position=Vector3(car.position.x,SIREN_HEIGHT,car.position.y)
			voice.volume_linear=lerpf(voice.volume_linear,0.0,fall)
			if voice.volume_linear<0.001:
				voice.stop()
				voice.volume_linear=0.0
				siren_unit[i]=-1
	for entry in candidates:
		var unit: int=entry.unit
		if siren_unit.has(unit): continue
		var slot := siren_unit.find(-1)
		if slot<0: break
		var voice := siren_voices[slot]
		siren_unit[slot]=unit
		voice.stream=siren_tones[unit%3]
		voice.global_position=entry.position
		voice.pitch_scale=entry.pitch
		voice.volume_linear=0.0
		# Offset loop phase to avoid all nearby units sounding identical.
		voice.play(fposmod(float(unit)*0.371,2.0))
	var aggregate := 0.0
	for voice in siren_voices: aggregate+=voice.volume_linear
	if aggregate>SIREN_TOTAL_GAIN:
		for voice in siren_voices: voice.volume_linear *= SIREN_TOTAL_GAIN/aggregate



# Original PCM layers. Impact is triggered once, all other sources loop.
func waveform(index: int) -> AudioStreamWAV:
	var count := RATE * 2 if index != 5 else 11025
	var pcm := PackedByteArray()
	pcm.resize(count*2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 94
	var low := 0.0
	var high := 0.0
	var drop := 0.0
	for i in range(count):
		var t := i/float(RATE)
		var phase := TAU*48.0*t + 0.24*sin(TAU*2.0*t) + 0.042*sin(TAU*11.5*t)
		var sample := 0.0
		match index:
			0:
				sample = 0.37*sin(phase)+0.31*sin(2*phase)+0.17*sin(4*phase)+0.07*sin(7*phase)
			1:
				var noise := rng.randf_range(-1.0,1.0)
				low += (noise-low)*0.075
				high += (noise-high)*0.57
				sample = 0.8*(high-low)+0.09*sin(TAU*753*t+6*sin(29*TAU*t))
			2:
				var sweep := TAU*724*t + 272*sin(PI*t)
				sample = 0.59*sin(sweep)+0.13*sin(2*sweep)
			8,9:
				# Short yelp and slower alternating sweep. Whole cycles
				# per two-second loop keep the transitions continuous.
				var fast:=index==8
				var sweep:=TAU*(846.0 if fast else 632.0)*t
				sweep+=(54.0 if fast else 119.0)*sin(TAU*(3.5 if fast else 1.0)*t)
				sample=0.49*sin(sweep)+0.088*sin(2.0*sweep)+0.045*sin(3.0*sweep)
			3:
				# Broad road hiss without the resonant skidding tone.
				var noise := rng.randf_range(-1.0,1.0)
				low += (noise-low)*0.12
				drop*=0.74
				if noise>0.996:drop=0.53
				sample = 0.42*(noise-low)+0.36*low+drop*noise
			4:
				# Exhaust pulses with uneven harmonics under throttle.
				var pulse := sin(phase)+0.52*sin(phase*1.5)+0.32*sin(phase*3)
				sample = tanh(1.4*pulse)*0.75+0.12*rng.randf_range(-1.0,1.0)
			6:
				var noise := rng.randf_range(-1.0,1.0)
				low += (noise-low)*0.09
				sample = low*0.8+sin(TAU*87*t+3.0*sin(PI*t))*0.19+noise*0.14
			7:
				# Quiet rain on glass/road: filtered hiss and sparse decaying ticks.
				var noise := rng.randf_range(-1.0,1.0)
				low += (noise-low)*0.11
				high += (noise-high)*0.57
				if rng.randf()<0.012: drop=0.5*rng.randf()
				drop *= 0.965
				sample=0.48*(high-low)+drop*sin(TAU*1370.0*t)+low*0.24
			5:
				var noise := rng.randf_range(-1.0,1.0)
				low += (noise-low)*0.24
				sample = 0.5*sin(TAU*(89*t-61*t*t))*exp(-13*t)+low*0.74*exp(-22*t)
				sample += 0.14*sin(TAU*413*t)*exp(-17*t)
		pcm.encode_s16(i*2,roundi(clampf(sample,-1,1)*32760))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = pcm
	stream.loop_mode = AudioStreamWAV.LOOP_DISABLED if index==5 else AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = count
	return stream


func mix_levels(game: Run) -> PackedFloat32Array:
	var car := game.player
	var speed := car.velocity.length()
	var pace := clampf(speed/car.speed_limit(),0,1)
	var slip := absf(car.forward().cross(car.velocity))
	var skid := smoothstep(1.5,9.0,slip)*smoothstep(2.0,9.0,speed)
	if car.rolling_dry:
		skid=clampf(maxf(car.rear_slip_energy,skid*0.31)+0.30*car.brake_scrub,0.0,1.0)
	var siren := 0.0
	for source in siren_sources(game): siren += float(source.gain)
	var levels:=PackedFloat32Array([0.088+pace*0.055,skid*0.15,siren,
		pace*(0.093 if car.wet_road else 0.044),0.125*car.engine_load,0.24*car.impact,0.016+pace*pace*0.049+(game.traffic.nearby*0.045 if game.metro and not game.road_only else 0.0),0.0 if game.road_only else 0.04+pace*0.025])
	var total:=0.0
	for amount in levels: total+=amount
	if total>0.87:
		for i in levels.size(): levels[i]*=0.87/total
	return levels


func sync(game: Run, dt: float) -> void:
	if voices.is_empty(): return
	var ambience := not muted and DisplayServer.window_is_focused()
	var active := game.started and not game.finished() and ambience
	var speed := game.player.velocity.length()
	var shift_spacing:=9.2 if game.player.sport else 10.5
	if game!=previous_game:
		gear=0
		shift_left=0.0
		previous_hit=0.0
	var last_gear:=gear
	var max_gear:=3 if game.player.sport else 2
	if speed>float(gear+1)*shift_spacing and gear<max_gear: gear += 1
	if speed<gear*shift_spacing-1.4 and gear>0: gear -= 1
	shift_left=0.14 if gear>last_gear else maxf(0.0,shift_left-dt)
	var rpm := 0.84+speed*0.117-gear*0.56+game.player.engine_load*0.17
	if game.plain_asphalt:
		rpm+=0.33*game.player.rear_slip_energy*game.player.engine_load
		rpm-=0.11*sin(PI*shift_left/0.14)
	var blend := 1.0-exp(-dt*8.0)
	voices[0].pitch_scale = lerpf(voices[0].pitch_scale,rpm,blend)
	voices[4].pitch_scale = voices[0].pitch_scale*0.997
	voices[1].pitch_scale = 0.72+speed*0.019
	voices[3].pitch_scale = 0.76+speed*0.015
	var levels := mix_levels(game)
	if game.plain_asphalt:
		levels[4]*=1.0-0.65*sin(PI*shift_left/0.14)
		levels[6]*=0.75
	voices[6].pitch_scale=0.8+speed*0.014
	voices[7].pitch_scale=1.0+speed*0.003
	for i in [0,1,3,4,6,7]:
		var playing:=ambience if i>=6 else active
		var target: float = levels[i] if playing else 0.0
		if playing and not voices[i].playing: voices[i].play()
		voices[i].volume_linear = lerpf(voices[i].volume_linear,target,1.0-exp(-dt*16))
	sync_spatial_sirens(game,dt,active,levels[2])
	if not active:
		voices[5].stop()
	elif game.player.impact>previous_hit+0.12:
		voices[5].pitch_scale=1.19-0.36*game.player.impact
		voices[5].volume_linear = levels[5]
		voices[5].play()
	previous_hit = game.player.impact


func shutdown() -> void:
	for voice in voices:
		voice.stop()
		voice.stream = null
	voices.clear()
	clear_spatial_sirens()
	for voice in siren_voices:
		voice.stream=null
	siren_voices.clear()
	siren_tones.clear()
	siren_unit.clear()
	if is_instance_valid(listener): listener.clear_current()
	previous_game=null
