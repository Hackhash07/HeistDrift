extends Node3D

# A short, local tire mist trail that stays in world space after release.
var sprays: Array[CPUParticles3D] = []


func _ready() -> void:
	var tint := StandardMaterial3D.new()
	tint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tint.vertex_color_use_as_albedo = true
	tint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tint.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	tint.billboard_keep_scale = true
	tint.albedo_color = Color(0.72,0.86,1.0,0.17)
	var fade := GradientTexture2D.new()
	fade.fill = GradientTexture2D.FILL_RADIAL
	fade.fill_from = Vector2(0.5,0.5)
	fade.fill_to = Vector2(1,0.5)
	fade.gradient = Gradient.new()
	fade.gradient.colors = PackedColorArray([Color.WHITE,Color(1,1,1,0)])
	tint.albedo_texture = fade
	var puff := QuadMesh.new()
	puff.material = tint
	for side in [-1.0,1.0]:
		var emitter := CPUParticles3D.new()
		emitter.emitting = false
		emitter.amount = 28
		emitter.lifetime = 0.28
		emitter.mesh = puff
		emitter.position = Vector3(-1.6,0.13,side*0.99)
		emitter.direction = Vector3(-1,0.34,side*0.39)
		emitter.spread = 32
		emitter.gravity = Vector3(0,1.8,0)
		emitter.initial_velocity_min = 1.2
		emitter.initial_velocity_max = 4.0
		emitter.scale_amount_min = 0.36
		emitter.scale_amount_max = 0.78
		emitter.color_ramp = Gradient.new()
		emitter.color_ramp.colors = PackedColorArray([Color.WHITE,Color(1,1,1,0)])
		add_child(emitter)
		sprays.append(emitter)


func emit_slip(sliding: bool, speed := 0.0, wet := false, grip := 1.0) -> void:
	for emitter in sprays:
		emitter.emitting = sliding or (wet and speed>15.0)
		emitter.scale_amount_min = 0.27 if sliding else 0.12
		emitter.scale_amount_max = (0.69 if sliding else 0.36)+(1.0-grip)*0.58
