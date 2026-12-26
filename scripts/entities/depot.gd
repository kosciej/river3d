class_name Depot
extends EntityBase

# Fuel depot on the bank: big points and a full refuel when destroyed.


func _configure() -> void:
	kind = "depot"
	points = Tune.PTS_DEPOT
	radius = 6.0
	fx_scale = 1.3
	var hw := RiverShape.half_width(spawn_z)
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	var x := RiverShape.center_x(spawn_z) + side * (hw + rng.randf_range(7.0, 11.0))
	var gh := RiverShape.terrain_height(x, spawn_z)
	global_position = Vector3(x, maxf(gh, 0.4), spawn_z)


func _build_visual() -> void:
	_box(self, Vector3(11.0, 0.6, 8.0), Vector3(0.0, 0.3, 0.0), Color("77716a"))
	for i in [-1, 0, 1]:
		_cyl(self, 1.7, 3.6, Vector3(float(i) * 3.4, 2.4, -1.0), Color("c9c2b2"))
		_cyl(self, 1.75, 0.5, Vector3(float(i) * 3.4, 3.4, -1.0), Color("c23b2e"))
	_box(self, Vector3(2.2, 4.4, 2.2), Vector3(3.6, 2.5, 2.6), Color("8f8a80"))
	_box(self, Vector3(0.4, 3.0, 0.4), Vector3(-4.5, 2.0, 2.8), Color("55504a"))


func make_shape() -> Shape3D:
	var b := BoxShape3D.new()
	b.size = Vector3(12.0, 12.0, 9.0)
	return b


func shape_offset() -> Vector3:
	return Vector3(0.0, 4.0, 0.0)


func _death_sfx() -> String:
	return "boom_big"