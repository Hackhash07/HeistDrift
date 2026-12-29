extends Node3D

const Run = preload("res://game/run.gd")
var glow := StandardMaterial3D.new()
var signboard := Label3D.new()


func _ready() -> void:
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.emission_enabled = true
	glow.emission_energy_multiplier = 1.5
	var ring := TorusMesh.new()
	ring.inner_radius = 0.956
	ring.outer_radius = 1.0
	ring.material = glow
	var part := MeshInstance3D.new()
	part.mesh = ring
	add_child(part)
	signboard.pixel_size = 0.009
	signboard.font_size = 48
	signboard.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	signboard.outline_size = 5
	signboard.top_level = true
	add_child(signboard)
	for i in range(10):
		var fin := MeshInstance3D.new()
		var post := BoxMesh.new()
		post.material = glow
		post.size = Vector3(0.015,0.79,0.015)
		fin.mesh = post
		fin.position = Vector3(sin(i*TAU/10)*0.979,0.396,cos(i*TAU/10)*0.979)
		add_child(fin)


func sync(game: Run) -> void:
	visible = game.mission and not game.finished()
	var target := game.objective()
	position = Vector3(target.x,0.05,target.y)
	var pickup := game.stage == Run.PICKUP
	var radius := Run.PICKUP_RADIUS if pickup else Run.DROP_RADIUS
	scale = Vector3(radius,1,radius)
	signboard.global_position = global_position + Vector3.UP*2.45
	signboard.scale = Vector3.ONE
	var tint := Color("ffac38") if pickup else Color("41ffce")
	signboard.text = "CARGO" if pickup else "SAFEHOUSE"
	signboard.modulate = tint
	glow.albedo_color = tint
	glow.emission = tint


# Keep a marker readable at a distance without a nearby billboard filling the
# camera. Its world transform is independent of the stretched ring; inside
# the destination outskirts, let the HUD and ground ring carry the cue.
func update_label(game: Run,camera: Camera3D,overview: bool) -> void:
	var radius := Run.PICKUP_RADIUS if game.stage==Run.PICKUP else Run.DROP_RADIUS
	var distance := camera.global_position.distance_to(signboard.global_position)
	var runner_gap := game.player.position.distance_to(game.objective())
	signboard.visible = visible and not overview and runner_gap>radius+2.0 and distance>3.0
	# Approximate angular label height, capped at all viewing distances.
	signboard.pixel_size = minf(0.038,distance*0.00068)
