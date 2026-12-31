class_name JetEnemy
extends EntityBase

# Attack plane — the ROM's premium target and the enemy we were missing.
# Behaviour straight from the disassembly: it flies STRAIGHT across at double
# the patrol speed and NEVER turns; at the screen edge it wraps around to the
# far side ("move shape (plane) to the very left"). It idles until level 2.

const ALT := 8.0


func _configure() -> void:
	kind = "plane"
	points = Tune.PTS_PLANE
	radius = 3.2
	fx_scale = 0.8
	_dir = 1.0 if spawn_dir >= 0.0 else -1.0
	var x := spawn_x if is_finite(spawn_x) else RiverShape.center_x(spawn_z)
	global_position = Vector3(x, ALT, spawn_z)
	# nose leads the way it flies (3D stand-in for the reflected sprite)
	rotation.y = -PI * 0.5 * (1.0 if _dir >= 0.0 else -1.0)


func _build_visual() -> void:
	var body := Color("4a505a")
	var dark := Color("343a44")
	# fuselage + nose
	_box(self, Vector3(0.75, 0.65, 5.2), Vector3.ZERO, body, 0.6, 0.38)
	_box(self, Vector3(0.5, 0.45, 1.3), Vector3(0.0, 0.03, -3.0), body.darkened(0.12), 0.6, 0.38)
	# canopy — glossy glass
	_box(self, Vector3(0.52, 0.34, 1.1), Vector3(0.0, 0.36, -1.3), Color("9fd7e8"), 0.2, 0.1)
	# swept wings
	var wl := _box(self, Vector3(3.4, 0.13, 1.35), Vector3(-1.9, -0.06, 0.5), dark, 0.65, 0.35)
	wl.rotation.y = 0.55
	var wr := _box(self, Vector3(3.4, 0.13, 1.35), Vector3(1.9, -0.06, 0.5), dark, 0.65, 0.35)
	wr.rotation.y = -0.55
	# red wing tips — reads as hostile at a glance, distinct from the player jet
	_box(self, Vector3(0.5, 0.15, 0.9), Vector3(-3.3, -0.06, 1.1), Color("c23b2e"), 0.3, 0.5)
	_box(self, Vector3(0.5, 0.15, 0.9), Vector3(3.3, -0.06, 1.1), Color("c23b2e"), 0.3, 0.5)
	# tail fin + stabilisers
	_box(self, Vector3(0.15, 1.15, 1.05), Vector3(0.0, 0.62, 2.3), dark, 0.65, 0.35)
	_box(self, Vector3(2.1, 0.11, 0.75), Vector3(0.0, 0.16, 2.4), dark, 0.65, 0.35)
	# twin engine glow
	for s in [-1.0, 1.0]:
		var eng := _box(self, Vector3(0.42, 0.42, 0.55), Vector3(s * 0.5, -0.04, 2.6), Color(1.0, 0.55, 0.15))
		if "shading_mode" in eng.material_override:
			eng.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED


func make_shape() -> Shape3D:
	var s := SphereShape3D.new()
	s.radius = radius
	return s


func _step(delta: float) -> void:
	if not _movers_run():
		return
	var cx := RiverShape.center_x(global_position.z)
	var hw := RiverShape.half_width(global_position.z)
	global_position.x += _dir * Tune.ENEMY_PLANE_SPEED * delta
	# ROM: the plane never reverses — at the screen edge it wraps to the far side
	var wrap_half := hw + 20.0
	if global_position.x > cx + wrap_half:
		global_position.x = cx - wrap_half
	elif global_position.x < cx - wrap_half:
		global_position.x = cx + wrap_half
	rotation.z = -_dir * 0.08  # subtle bank so it reads as flight, not a sliding box


var _dir := 1.0