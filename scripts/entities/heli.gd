class_name Heli
extends EntityBase

# Helicopter — the ROM's chopper: constant-speed patrol that REVERSES when it
# touches a bank (playfield collision), idling until level 3. The nose stays
# turned toward the jet (the 2D sprite only ever showed a profile; in 3D the
# equivalent of the REFP1 flip is "face what you're engaging"), so you never
# see its tail from behind.


func _configure() -> void:
	kind = "heli"
	points = Tune.PTS_HELI
	radius = 4.0
	fx_scale = 1.0
	_dir = 1.0 if spawn_dir >= 0.0 else -1.0
	var x := spawn_x if is_finite(spawn_x) else RiverShape.center_x(spawn_z)
	var hw := RiverShape.half_width(spawn_z)
	_base_x = clampf(x, -(hw - Tune.ENEMY_BANK_MARGIN), hw - Tune.ENEMY_BANK_MARGIN)
	global_position = Vector3(_base_x, 8.0, spawn_z)


func _build_visual() -> void:
	var body_col := Color("5f6b46")
	var m := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.9
	sm.height = 3.8
	m.mesh = sm
	m.scale = Vector3(1.0, 0.8, 1.3)
	m.material_override = _mat(body_col, false, 0.5, 0.45)
	add_child(m)
	# cockpit glass — glossy, so the sun catches it
	_make_glass(_box(self, Vector3(1.2, 0.9, 1.1), Vector3(0.0, 0.2, -1.6), Color("9fd7e8"), 0.2, 0.12))
	_box(self, Vector3(0.6, 0.6, 5.0), Vector3(0.0, 0.4, 3.6), body_col.darkened(0.25), 0.5, 0.45)
	_box(self, Vector3(0.25, 1.7, 1.1), Vector3(0.0, 1.1, 5.9), body_col.darkened(0.25), 0.5, 0.45)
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
	var lo := cx - hw + Tune.ENEMY_BANK_MARGIN
	var hi := cx + hw - Tune.ENEMY_BANK_MARGIN
	if _movers_run():
		global_position.x += _dir * Tune.ENEMY_PATROL_SPEED * delta
	# islands: bounce off the mound instead of sweeping through it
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
	global_position.y = 8.0 + 0.5 * sin(_t * 1.7)
	# nose tracks the jet — the ROM's sprite-flip equivalent, so the heli
	# always presents its face to whoever is engaging it
	if player != null and is_instance_valid(player):
		var to_p := player.global_position - global_position
		to_p.y = 0.0
		if to_p.length_squared() > 1.0:
			var target := atan2(-to_p.x, -to_p.z)
			rotation.y = lerp_angle(rotation.y, target, clampf(6.0 * delta, 0.0, 1.0))
	# bank into the patrol swing
	rotation.z = lerp(rotation.z, -_dir * 0.14, clampf(4.0 * delta, 0.0, 1.0))


var _base_x := NAN
var _dir := 1.0
var _rotor: Node3D