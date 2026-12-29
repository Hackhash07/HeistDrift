extends MultiMeshInstance3D

const Car = preload("res://game/car.gd")
const CAPACITY := 320

var previous: Array[Vector2] = []
var cursor := 0


func _ready() -> void:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.012, 0.017, 0.03, 0.56)
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var strip := PlaneMesh.new()
	strip.size = Vector2.ONE
	strip.material = paint
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = strip
	multimesh.instance_count = CAPACITY
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	reset()


func reset() -> void:
	multimesh.visible_instance_count = 0
	cursor = 0
	previous.clear()


func record(car: Car) -> void:
	if not car.sliding:
		previous.clear()
		return
	var rear := car.position - car.forward()*1.43
	var side := car.forward().orthogonal()*1.04
	var tires: Array[Vector2] = [rear + side, rear - side]
	if not previous.is_empty():
		for i in range(2):
			var diff := tires[i] - previous[i]
			if diff.length() < 0.01:
				continue
			var mid := previous[i].lerp(tires[i], 0.5)
			var size := Vector3(diff.length()+0.055, 1.0, 0.25)
			var axes := Basis(Vector3.UP, -diff.angle()) * Basis.from_scale(size)
			multimesh.set_instance_transform(cursor, Transform3D(axes, Vector3(mid.x, 0.03, mid.y)))
			cursor = (cursor + 1) % CAPACITY
			multimesh.visible_instance_count = mini(CAPACITY, multimesh.visible_instance_count+1)
	previous = tires
