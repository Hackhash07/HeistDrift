extends Node
## Short original synthesized arcade UI / energy sound effects. No tracks,
## external recordings, or real weapon sound samples.
const RATE:=16000
var clips:Dictionary={}
var voice:AudioStreamPlayer
var last_cue:=""
func _ready()->void:
	voice=AudioStreamPlayer.new()
	voice.volume_db=-18.0
	add_child(voice)
	for key in ["pickup","fire","hit","empty"]:
		clips[key]=create_clip(key)
func create_clip(kind:String)->AudioStreamWAV:
	var duration:=0.19 if kind=="pickup" else 0.11 if kind=="fire" else 0.22 if kind=="hit" else 0.09
	var frames:=roundi(duration*float(RATE))
	var bytes:=PackedByteArray()
	bytes.resize(frames*2)
	for i in frames:
		var t:=float(i)/float(RATE)
		var u:=t/duration
		var freq:=370.0+800.0*u if kind=="pickup" else 720.0-540.0*u if kind=="fire" else 185.0-90.0*u if kind=="hit" else 180.0
		var envelope:=sin(PI*u)*exp(-u*(1.1 if kind=="pickup" else 2.0))
		var sample:=sin(TAU*freq*t)*0.63+sin(TAU*freq*1.51*t)*0.15
		if kind=="hit":sample+=sin(TAU*freq*2.71*t)*0.08
		bytes.encode_s16(i*2,roundi(clampf(sample*envelope,-1.0,1.0)*23000))
	var wav:=AudioStreamWAV.new()
	wav.format=AudioStreamWAV.FORMAT_16_BITS;wav.mix_rate=RATE;wav.stereo=false;wav.data=bytes
	return wav
func play_cue(kind:String)->void:
	if not is_instance_valid(voice) or not clips.has(kind):return
	last_cue=kind
	if DisplayServer.get_name()=="headless":return
	voice.stream=clips[kind]
	voice.play()
