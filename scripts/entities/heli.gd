class_name Heli
extends EntityBase

# Helicopter sweeping laterally across the river at jet altitude —
# dodge it or shoot it. Reads like the Atari original's crossing copters
# instead of an unfair homing missile.


func _configure() -> void:
	kind = "heli"
	points = Tune.PTS_HELI
	radius = 4.0
	fx_scale = 1.0
	_phase = rng.randf_range(0.0, TAU)
	_speed_w = rng.randf_range(0.5, 0.9)
	var x := spawn_x if is_finite(spawn_x) else RiverShape.center_x(spawn_z)
	_base_x = clampf(x, -(RiverShape.half_width(spawn_z) - 5.0), RiverShape.half_width(spawn_z) - 5.0)
	global_position = Vector3(_base_x, 8.0, spawn_z)


func _build_visual() -> void:
	var body_col := Color("5f6b46")
	var m := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.9
	sm.height = 3.8
	m.mesh = sm
	m.scale = Vector3(1.0, 0.8, 1.3)
	m.material_override = _mat(body_col)
	add_child(m)
	# cockpit glass
	_box(self, Vector3(1.2, 0.9, 1.1), Vector3(0.0, 0.2, -1.6), Color("9fd7e8"))
	_box(self, Vector3(0.6, 0.6, 5.0), Vector3(0.0, 0.4, 3.6), body_col.darkened(0.25))
	_box(self, Vector3(0.25, 1.7, 1.1), Vector3(0.0, 1.1, 5.9), body_col.darkened(0.25))
	_rotor = Node3D.new()
	_rotor.position = Vector3(0.0, 2.0, 0.0)
	add_child(_rotor)
	_box(_rotor, Vector3(11.0, 0.1, 0.6), Vector3.ZERO, Color("1c1c1c"))
	_box(_rotor, Vector3(0.6, 0.1, 11.0), Vector3.ZERO, Color("1c1c1c"))
	# skids
	_box(self, Vector3(0.18, 0.18, 3.2), Vector3(-1.4, -1.6, 0.0), Color("222222"))
	_box(self, Vector3(0.18, 0.18, 3.2), Vector3(1.4, -1.6, 0.0), Color("222222"))
	# orange beacon so it reads against the valley
	var beacon := _box(self, Vector3(0.5, 0.35, 0.5), Vector3(0.0, 2.5, 0.6), Color(1.0, 0.45, 0.1))
	if "shading_mode" in beacon.material_override:
		beacon.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED


func _step(delta: float) -> void:
	if _rotor != null:
		_rotor.rotation.y += 38.0 * delta
	var z := global_position.z
	var cx := RiverShape.center_x(z)
	var hw := RiverShape.half_width(z)
	var amp := minf(_amp, hw - 4.0)
	var base_x := _base_x if is_finite(_base_x) else cx
	global_position.x = clampf(base_x + amp * sin(_t * _speed_w + _phase), cx - hw + 3.0, cx + hw - 3.0)
	global_position.y = 8.0 + 1.0 * sin(_t * 1.7 + _phase)
	rotation.z = -0.10 * cos(_t * _speed_w + _phase)


var _base_x := NAN
var _phase := 0.0
var _amp := 12.0
var _speed_w := 0.7
var _rotor: Node3D