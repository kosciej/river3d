class_name Barge
extends EntityBase

# Fat static cargo hull hugging one bank; leaves a corridor on the other side.


func _configure() -> void:
	kind = "barge"
	points = Tune.PTS_BARGE
	radius = 6.0
	fx_scale = 1.4
	var hw := RiverShape.half_width(spawn_z)
	_bw = clampf(rng.randf_range(8.0, 16.0), 6.0, 2.0 * hw - 13.0)
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	var cx := RiverShape.center_x(spawn_z)
	var barge_x := cx + side * (hw - _bw * 0.5 - 2.0)
	global_position = Vector3(barge_x, 0.0, spawn_z)
	if side > 0.0:
		_corridor = ((cx - hw) + (barge_x - _bw * 0.5)) * 0.5
	else:
		_corridor = ((barge_x + _bw * 0.5) + (cx + hw)) * 0.5


func _build_visual() -> void:
	_box(self, Vector3(_bw, 1.8, 26.0), Vector3(0.0, 0.9, 0.0), Color("6e3b2c"))
	_box(self, Vector3(_bw * 0.9, 0.5, 24.0), Vector3(0.0, 2.0, 0.0), Color("8a5a3f"))
	_box(self, Vector3(_bw * 0.55, 2.4, 4.5), Vector3(0.0, 3.2, 9.0), Color("d8d3c4"))
	_box(self, Vector3(_bw * 0.5, 1.6, 6.0), Vector3(0.0, 2.9, -4.0), Color("3f6f8f"))
	_box(self, Vector3(_bw * 0.5, 1.6, 5.0), Vector3(0.0, 2.9, -12.0), Color("8f5f3f"))


func make_shape() -> Shape3D:
	var b := BoxShape3D.new()
	b.size = Vector3(_bw + 1.0, 12.0, 27.0)
	return b


func shape_offset() -> Vector3:
	return Vector3(0.0, 4.5, 0.0)


func passage_x() -> float:
	return _corridor


var _bw := 12.0
var _corridor := 0.0