extends MeshInstance3D

const Run = preload("res://game/run.gd")
const Block = preload("res://game/block.gd")
const Pursuit = preload("res://ai/pursuit.gd")
const ROUTE := Color(0.04, 1.8, 2.4, 0.96)
const AMBER := Color(1.6, 0.8, 0.14, 0.7)
const FILL := Color(1.0, 0.55, 0.12, 0.085)
var lines := ImmediateMesh.new()


func _ready() -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	material_override = mat
	mesh = lines
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func tri(a: Vector2, b: Vector2, c: Vector2, tint: Color) -> void:
	lines.surface_set_color(tint)
	lines.surface_add_vertex(Vector3(a.x, 0.065, a.y))
	lines.surface_add_vertex(Vector3(b.x, 0.065, b.y))
	lines.surface_add_vertex(Vector3(c.x, 0.065, c.y))


func line(a: Vector2, b: Vector2, width: float, tint: Color) -> void:
	var offset := (b - a).orthogonal().normalized() * width * 0.5
	tri(a - offset, a + offset, b + offset, tint)
	tri(a - offset, b + offset, b - offset, tint)


func ring(center: Vector2, radius: float, tint: Color) -> void:
	var prev := center + Vector2.RIGHT * radius
	for i in range(1, 33):
		var point := center + Vector2.from_angle(i * TAU / 32.0) * radius
		line(prev, point, 0.16, tint)
		prev = point


func update_path(game: Run) -> void:
	lines.clear_surfaces()
	lines.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var origin := game.police.position
	var prev := origin
	# Sample the same visibility test as the chaser, including near awareness.
	for i in range(121):
		var angle := -PI + TAU * i / 120.0
		var ray := Vector2.from_angle(game.police.heading + angle)
		var reach := Pursuit.RANGE if absf(angle) <= Pursuit.HALF_ANGLE else Pursuit.NEAR
		var end := origin + ray * Block.view_distance(origin, ray, reach, game.police.district)
		if i > 0:
			tri(origin, prev, end, FILL)
			line(prev, end, 0.08, AMBER)
		prev = end
	prev = origin
	for point in game.driver.path:
		var length := point.distance_to(prev)
		var direction := (point - prev).normalized()
		var along := 0.0
		while along < length:
			var start := prev + direction * along
			line(start, start + direction * minf(1.05, length - along), 0.28, ROUTE)
			along += 1.6
		ring(point, 1.2, ROUTE)
		prev = point
	ring(game.driver.aim, 0.47, Color.WHITE)
	lines.surface_end()
