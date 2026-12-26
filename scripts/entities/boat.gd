class_name Boat
extends EntityBase

# Gunboat patrolling side to side on the water.


func _configure() -> void:
	kind = "boat"
	points = Tune.PTS_BOAT
	radius = 3.2
	fx_scale = 0.9
	_phase = rng.randf_range(0.0, TAU)
	_amp = rng.randf_range(7.0, 12.0)
	var x := spawn_x if is_finite(spawn_x) else RiverShape.center_x(spawn_z)
	_base_x = clampf(x, -(RiverShape.half_width(spawn_z) - 5.0), RiverShape.half_width(spawn_z) - 5.0)
	global_position = Vector3(_base_x, 0.65, spawn_z)


func _build_visual() -> void:
	var hull_col := Color("46523f")
	_box(self, Vector3(3.2, 1.3, 8.5), Vector3(0.0, 0.65, 0.0), hull_col)
	# white deck stripe for contrast against the water
	_box(self, Vector3(3.3, 0.35, 8.6), Vector3(0.0, 1.15, 0.0), Color("d8d3c4"))
	_box(self, Vector3(2.4, 1.0, 3.4), Vector3(0.0, 1.8, -0.7), Color("5a6650"))
	_box(self, Vector3(0.35, 1.9, 0.35), Vector3(0.0, 3.0, 1.9), Color("222822"))
	_box(self, Vector3(1.7, 0.6, 1.4), Vector3(0.0, 1.4, 2.9), Color("c23b2e"))


func make_shape() -> Shape3D:
	var b := BoxShape3D.new()
	b.size = Vector3(5.0, 9.0, 9.5)
	return b


func shape_offset() -> Vector3:
	return Vector3(0.0, 3.5, 0.0)


func _step(delta: float) -> void:
	var z := global_position.z
	var cx := RiverShape.center_x(z)
	var hw := RiverShape.half_width(z)
	var amp := minf(_amp, hw - 4.5)
	var base_x := _base_x if is_finite(_base_x) else cx
	var x := clampf(base_x + amp * sin(_t * 0.7 + _phase), cx - hw + 3.0, cx + hw - 3.0)
	# islands: keep the patrol on one side instead of sweeping through the mound
	var ih := RiverShape.island_hw(z)
	if ih > 0.0 and absf(x) < ih + 3.0:
		x = (ih + 3.0) * (1.0 if x >= 0.0 else -1.0)
	global_position.x = x
	global_position.y = 0.65 + 0.12 * sin(_t * 2.1 + _phase)
	rotation.z = -0.06 * cos(_t * 0.7 + _phase)


var _phase := 0.0
var _amp := 10.0
var _base_x := NAN