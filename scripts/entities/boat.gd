class_name Boat
extends EntityBase

# Gunboat — the ROM's ship behaviour: constant-speed patrol that REVERSES
# when it touches the bank (hardware playfield collision in the original),
# nose leading like the reflected sprite. No sine sweeps.


func _configure() -> void:
	kind = "boat"
	points = Tune.PTS_BOAT
	radius = 3.2
	fx_scale = 0.9
	_dir = 1.0 if spawn_dir >= 0.0 else -1.0
	var x := spawn_x if is_finite(spawn_x) else RiverShape.center_x(spawn_z)
	var hw := RiverShape.half_width(spawn_z)
	_base_x = clampf(x, -(hw - Tune.ENEMY_BANK_MARGIN), hw - Tune.ENEMY_BANK_MARGIN)
	global_position = Vector3(_base_x, 0.65, spawn_z)
	rotation.y = -PI * 0.5 * (1.0 if _dir >= 0.0 else -1.0)


func _build_visual() -> void:
	var hull_col := Color("46523f")
	_box(self, Vector3(3.2, 1.3, 8.5), Vector3(0.0, 0.65, 0.0), hull_col, 0.55, 0.45)
	# white deck stripe for contrast against the water
	_box(self, Vector3(3.3, 0.35, 8.6), Vector3(0.0, 1.15, 0.0), Color("d8d3c4"), 0.1, 0.7)
	_box(self, Vector3(2.4, 1.0, 3.4), Vector3(0.0, 1.8, -0.7), Color("5a6650"), 0.4, 0.55)
	_box(self, Vector3(0.35, 1.9, 0.35), Vector3(0.0, 3.0, 1.9), Color("222822"), 0.7, 0.3)
	_box(self, Vector3(1.7, 0.6, 1.4), Vector3(0.0, 1.4, 2.9), Color("c23b2e"), 0.3, 0.5)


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
	var lo := cx - hw + Tune.ENEMY_BANK_MARGIN
	var hi := cx + hw - Tune.ENEMY_BANK_MARGIN
	if _movers_run():
		global_position.x += _dir * Tune.ENEMY_PATROL_SPEED * delta
		_wake_t -= delta
		if _wake_t <= 0.0:
			_wake_t = Quality.wake_interval()
			Fx.wake(get_parent(), global_position + Vector3(0.0, 0.0, 4.2), 1.0)
	# islands: the patrol may not cross the mound — reverse before touching it
	var ih := RiverShape.island_hw(z)
	if ih > 0.0 and absf(global_position.x - cx) < ih + Tune.ENEMY_BANK_MARGIN:
		global_position.x = cx + (ih + Tune.ENEMY_BANK_MARGIN) * (1.0 if global_position.x >= cx else -1.0)
		_dir = -_dir
	if global_position.x <= lo:
		global_position.x = lo
		_dir = 1.0
	elif global_position.x >= hi:
		global_position.x = hi
		_dir = -1.0
	var turn := _face_heading(_dir, delta)
	global_position.y = 0.65 + 0.12 * sin(_t * 2.1)
	rotation.z = clampf(turn * 0.10, -0.12, 0.12)  # heel into the swing


var _dir := 1.0
var _base_x := NAN
var _wake_t := 0.0