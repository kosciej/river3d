class_name Bridge
extends EntityBase

# Spans the whole channel. Shoot it before you reach it, or crash.


func _configure() -> void:
	kind = "bridge"
	points = Tune.PTS_BRIDGE
	radius = 6.0
	fx_scale = 1.6
	var hw := RiverShape.half_width(spawn_z)
	_span = 2.0 * hw + 26.0
	global_position = Vector3(RiverShape.center_x(spawn_z), 0.0, spawn_z)


func _build_visual() -> void:
	var concrete := Color("9a958a")
	_box(self, Vector3(_span, 1.4, 6.0), Vector3(0.0, 5.6, 0.0), concrete, 0.0, 0.95)
	_box(self, Vector3(_span, 0.5, 0.6), Vector3(0.0, 6.6, -2.7), Color("c23b2e"), 0.3, 0.5)
	_box(self, Vector3(_span, 0.5, 0.6), Vector3(0.0, 6.6, 2.7), Color("c23b2e"), 0.3, 0.5)
	var hw := RiverShape.half_width(spawn_z)
	for s in [-1.0, 1.0]:
		_box(self, Vector3(3.0, 7.0, 4.0), Vector3(s * (hw + 7.0), 3.0, 0.0), concrete.darkened(0.15), 0.0, 0.95)
		_box(self, Vector3(2.0, 1.0, 5.0), Vector3(s * (hw + 7.0), 6.8, 0.0), concrete.darkened(0.3), 0.0, 0.95)


func layer_bits() -> int:
	return Tune.L_OBSTACLE


func make_shape() -> Shape3D:
	var b := BoxShape3D.new()
	b.size = Vector3(_span, 14.0, 6.5)
	return b


func shape_offset() -> Vector3:
	return Vector3(0.0, 5.5, 0.0)


var _span := 40.0