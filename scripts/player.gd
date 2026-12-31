class_name PlayerCraft
extends Node3D

# ---------------------------------------------------------------------------
# The player's jet: arcade flight model, fuel economy, terrain/enemy
# collisions, a small pooled missile system and the chase camera with shake.
# All motion is integrated analytically (no rigid bodies) — the river is a
# pure function, so collision is a function evaluation too.
# ---------------------------------------------------------------------------

signal player_died(cause)

const CAM_OFFSET := Vector3(0.0, 6.6, 17.5)
const CAM_LOOKAHEAD := Vector3(0.0, -2.0, -46.0)

var fuel := Tune.FUEL_MAX
var alive := true
var engine_on := true
var speed_now := 0.0

var game: Node = null
var bullet_parent: Node3D = null

var _throttle := 0.0          # smoothed -1..1
var _vx := 0.0
var _vy := 0.0
var _roll := 0.0
var _pitch := 0.0
var _invuln := 0.0
var _fire_cd := 0.0
var _muzzle_side := 1.0
var _trauma := 0.0
var _blink_t := 0.0
var _cam_pos := Vector3.ZERO
var _t := 0.0
var _demo := false
static var smoke_debug := false
static var _shared_bullet_mesh: BoxMesh
static var _shared_bullet_mat: StandardMaterial3D

var model: Node3D
var _area: Area3D
var cam: Camera3D
var _bullets: Array = []      # dicts: {node, dist, active}


func setup(g: Node, bparent: Node3D) -> void:
	game = g
	bullet_parent = bparent


func _ready() -> void:
	add_to_group("player")
	_build_model()
	_build_area()
	cam = Camera3D.new()
	cam.current = true
	cam.fov = 68.0
	cam.near = 0.1
	cam.far = 2000.0
	add_child(cam)
	_cam_pos = global_position + CAM_OFFSET


func place_at_start(z: float) -> void:
	global_position = Vector3(_safe_spawn_x(z), Tune.ALTITUDE, z)
	fuel = Tune.FUEL_MAX
	alive = true
	engine_on = true
	_demo = false
	_throttle = 0.0
	_vx = 0.0
	_vy = 0.0
	_invuln = 1.5
	_blink_t = 0.0
	_trauma = 0.0
	_clear_bullets()
	if model != null:
		model.visible = true
	_cam_pos = global_position + CAM_OFFSET


func begin_demo() -> void:
	place_at_start(0.0)
	_demo = true
	_invuln = 0.0


## Spawn X clear of any island mound: the 1982 river can put an island right
## under the respawn point, and terrain collisions ignore invulnerability.
func _safe_spawn_x(z: float) -> float:
	var cx := RiverShape.center_x(z)
	var ih := RiverShape.island_hw(z)
	if ih <= 0.0:
		return cx
	var side := 1.0 if global_position.x >= cx else -1.0
	var hw := RiverShape.half_width(z)
	return cx + side * minf(ih + 5.0, hw - 4.0)


func respawn() -> void:
	var z := global_position.z
	global_position = Vector3(_safe_spawn_x(z), Tune.ALTITUDE, z)
	fuel = Tune.FUEL_MAX
	alive = true
	engine_on = true
	_throttle = 0.0
	_vx = 0.0
	_vy = 0.0
	_invuln = Tune.RESPAWN_INVULN
	_blink_t = 0.0
	_trauma = 0.0
	_clear_bullets()
	if model != null:
		model.visible = true


func add_fuel(amount: float) -> void:
	fuel = minf(Tune.FUEL_MAX, fuel + amount)


func engine_active() -> bool:
	return alive and engine_on


func throttle_norm() -> float:
	return (_throttle + 1.0) * 0.5


func speed_norm() -> float:
	return clampf((speed_now - Tune.BASE_SPEED) / maxf(Tune.MAX_SPEED - Tune.BASE_SPEED, 1.0), 0.0, 1.0)


## forced: optional dict {active:=false, strafe:=0, thr:=0, fire:=false}
func step(delta: float, forced := {}) -> void:
	_t += delta
	var strafe := 0.0
	var thr_in := 0.0
	var fire := false
	if forced.get("active", false):
		strafe = float(forced.get("strafe", 0.0))
		thr_in = float(forced.get("thr", 0.0))
		fire = bool(forced.get("fire", false))
	elif alive:
		strafe = Input.get_axis("move_left", "move_right")
		thr_in = Input.get_axis("throttle_down", "throttle_up")
		fire = Input.is_action_pressed("fire")

	if _fire_cd > 0.0:
		_fire_cd -= delta
	if _invuln > 0.0:
		_invuln -= delta
		_blink_t += delta
		if model != null:
			model.visible = (int(_blink_t / 0.09) % 2) == 0
	elif model != null and not model.visible:
		# invulnerability ended mid-blink-off: always restore visibility once
		model.visible = true

	if alive:
		_step_alive(delta, strafe, thr_in, fire)
	_update_visuals(delta)
	_update_camera(delta)
	_step_bullets(delta)


func _step_alive(delta: float, strafe: float, thr_in: float, fire: bool) -> void:
	# throttle smoothing
	_throttle = lerpf(_throttle, clampf(thr_in, -1.0, 1.0), 1.0 - exp(-4.0 * delta))

	var zone := 1
	if game != null and "zone" in game:
		zone = int(game.zone)
	var base_speed := minf(Tune.MAX_SPEED, Tune.BASE_SPEED + float(zone - 1) * Tune.SPEED_PER_ZONE)
	var mult := lerpf(Tune.THROTTLE_MIN, Tune.THROTTLE_MAX, (_throttle + 1.0) * 0.5)
	if not engine_on:
		mult = -0.6  # gliding down

	speed_now = base_speed * (1.0 + mult)

	# lateral movement
	var target_vx := strafe * Tune.STRAFE_MAX
	_vx = lerpf(_vx, target_vx, 1.0 - exp(-(Tune.STRAFE_ACCEL / maxf(Tune.STRAFE_MAX, 1.0)) * delta))
	global_position.x += _vx * delta

	# forward + altitude
	global_position.z -= speed_now * delta
	if engine_on:
		global_position.y = Tune.ALTITUDE + 0.25 * sin(_t * 1.8)
		_vy = 0.0
	else:
		# out of fuel: settle into the river
		_vy -= 6.0 * delta
		_vy = maxf(_vy, -9.0)
		global_position.y += _vy * delta
		if global_position.y <= 1.0:
			Fx.splash(get_parent(), global_position, 1.0)
			_crash("fuel")
			return

	# fuel burn
	if engine_on and not _demo:
		var burn := speed_now * delta * Tune.FUEL_BURN_PER_M * (0.7 + 0.6 * (_throttle + 1.0) * 0.5)
		fuel -= burn
		if fuel <= 0.0:
			fuel = 0.0
			engine_on = false
			Synth.sfx("click")

	# terrain collision: touching anything above the waterline is fatal —
	# except during respawn mercy blink (same rule as enemy area collisions),
	# so a respawn beside an island never becomes an instant re-death loop
	if _invuln <= 0.0:
		var h := RiverShape.terrain_height(global_position.x, global_position.z)
		if h > 0.55:
			_crash("terrain")
			return

	if fire and _fire_cd <= 0.0 and _bullets.size() < 6:
		_fire()


static func _bullet_mesh() -> BoxMesh:
	if _shared_bullet_mesh == null:
		_shared_bullet_mesh = BoxMesh.new()
		_shared_bullet_mesh.size = Vector3(0.22, 0.22, 2.6)
	return _shared_bullet_mesh


static func _bullet_mat() -> StandardMaterial3D:
	if _shared_bullet_mat == null:
		_shared_bullet_mat = StandardMaterial3D.new()
		_shared_bullet_mat.albedo_color = Color(1.0, 0.78, 0.3)
		_shared_bullet_mat.roughness = 1.0
		if "shading_mode" in _shared_bullet_mat:
			_shared_bullet_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return _shared_bullet_mat


func _fire() -> void:
	_fire_cd = Tune.FIRE_COOLDOWN
	_muzzle_side = -_muzzle_side
	# roll is tiny; ignoring it for the muzzle offset keeps bullets clean
	var muzzle := global_position + Vector3(_muzzle_side * 2.2, -0.25, -1.2)
	if smoke_debug:
		print("[DBG] fire at z=%.0f" % global_position.z)

	var a := Area3D.new()
	a.collision_layer = Tune.L_BULLET
	a.collision_mask = Tune.L_ENEMY | Tune.L_OBSTACLE
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 1.0
	cs.shape = sh
	a.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = _bullet_mesh()
	mi.material_override = _bullet_mat()
	a.add_child(mi)
	if bullet_parent != null:
		bullet_parent.add_child(a)
	else:
		add_child(a)
	a.global_position = muzzle
	var rec := {"node": a, "dist": 0.0, "active": true}
	a.area_entered.connect(_on_bullet_hit.bind(rec))
	_bullets.append(rec)
	Fx.flash(get_parent(), muzzle, Color(1.0, 0.8, 0.4), 0.07)
	Synth.sfx("shoot")


func _on_bullet_hit(other: Area3D, rec: Dictionary) -> void:
	if not rec.active or not is_instance_valid(other):
		return
	rec.active = false
	var ent := other.get_parent() as EntityBase
	if ent != null:
		if smoke_debug:
			print("[DBG] bullet hit %s at z=%.0f" % [ent.kind, ent.global_position.z])
		ent.take_hit()
	elif smoke_debug:
		print("[DBG] bullet hit non-entity: %s" % other.get_class())


func _step_bullets(delta: float) -> void:
	for i in range(_bullets.size() - 1, -1, -1):
		var rec: Dictionary = _bullets[i]
		var n: Node3D = rec.node
		if not rec.active or n == null or not is_instance_valid(n):
			_bullets.remove_at(i)
			continue
		# Sub-step so no single advance exceeds 2 m: at 230 m/s a 30 fps
		# frame is ~7.7 m, which could tunnel through a 6.5 m bridge
		# between physics-ticked Area3D detections. Checking range /
		# behind-player between chunks preserves the expiry semantics.
		var remaining := Tune.BULLET_SPEED * delta
		var expired := false
		while remaining > 0.0 and rec.active:
			var chunk := minf(2.0, remaining)
			rec.dist += chunk
			n.global_position += Vector3(0.0, 0.0, -chunk)
			remaining -= chunk
			if rec.dist > Tune.BULLET_RANGE or n.global_position.z > global_position.z + 40.0:
				expired = true
				break
		if expired:
			rec.active = false
			_bullets.remove_at(i)
			if is_instance_valid(n):
				n.queue_free()


func _clear_bullets() -> void:
	for rec in _bullets:
		if rec.node != null and is_instance_valid(rec.node):
			rec.node.queue_free()
	_bullets.clear()


func _crash(cause: String) -> void:
	if not alive:
		return
	alive = false
	engine_on = false
	_trauma = 1.0
	if cause == "fuel":
		Fx.splash(get_parent(), global_position, 1.2)
	else:
		Fx.explosion(get_parent(), global_position, 1.6)
	Synth.sfx("crash")
	player_died.emit(cause)


func _build_area() -> void:
	_area = Area3D.new()
	add_child(_area)
	# entities' sensors check THIS node — groups are not inherited by
	# children, so the area must join the group itself (this was the
	# "fuel drums never pick up" bug)
	_area.add_to_group("player")
	_area.collision_layer = Tune.L_PLAYER
	_area.collision_mask = Tune.L_OBSTACLE | Tune.L_ENEMY | Tune.L_PICKUP
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 2.0
	cs.shape = sh
	_area.add_child(cs)
	_area.area_entered.connect(_on_player_area)


func _on_player_area(other: Area3D) -> void:
	if not alive or _invuln > 0.0:
		return
	var ent := other.get_parent() as EntityBase
	if ent == null or ent.kind == "fuel":
		return
	if ent.layer_bits() == Tune.L_ENEMY:
		_crash("enemy")
	else:
		_crash("obstacle")


func _build_model() -> void:
	model = Node3D.new()
	add_child(model)
	var body_col := Color("7d8a99")
	var dark_col := Color("4a5560")
	# Rounded fuselage (ArrayMesh profile) instead of a box hull.
	var fus := MeshInstance3D.new()
	fus.mesh = EntityBase._fuselage_mesh()
	var fus_mat := StandardMaterial3D.new()
	fus_mat.albedo_color = body_col
	fus_mat.metallic = 0.55
	fus_mat.roughness = 0.4
	fus_mat.normal_texture = EntityBase._panel_normal_texture()
	fus_mat.normal_scale = 0.35
	fus_mat.uv1_scale = Vector3(2.0, 2.0, 2.0)
	fus.material_override = fus_mat
	fus.rotation_degrees.x = -90.0
	fus.scale = Vector3(1.3, 0.95, 1.0)
	model.add_child(fus)
	# canopy — transparent glass
	var canopy := _box(model, Vector3(0.6, 0.35, 1.3), Vector3(0.0, 0.42, -0.9), Color("9fd7e8"), 0.2, 0.1)
	var gm := canopy.material_override as StandardMaterial3D
	if gm != null:
		gm.albedo_color.a = 0.55
		gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gm.roughness = 0.05
		gm.metallic = 0.1
		gm.specular = 1.0
	# swept wings
	for s in [-1.0, 1.0]:
		var wing := _box(model, Vector3(3.4, 0.14, 1.5), Vector3(s * 2.1, -0.05, 0.7), dark_col, 0.65, 0.35)
		wing.rotation.y = s * 0.45
		var tip := _box(model, Vector3(0.5, 0.16, 0.9), Vector3(s * 3.4, -0.05, 1.35), Color("c23b2e"), 0.3, 0.5)
		tip.rotation.y = s * 0.45
	# tail
	_box(model, Vector3(0.16, 1.3, 1.1), Vector3(0.0, 0.75, 2.1), dark_col, 0.65, 0.35)
	_box(model, Vector3(2.2, 0.12, 0.9), Vector3(0.0, 0.25, 2.2), dark_col, 0.65, 0.35)
	# engines (glow blocks)
	for s in [-1.0, 1.0]:
		var eng := _box(model, Vector3(0.42, 0.42, 0.5), Vector3(s * 0.55, -0.05, 2.45), Color(1.0, 0.55, 0.15))
		if "shading_mode" in eng.material_override:
			eng.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_build_contrail()


func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color,
		metallic := 0.0, roughness := 0.85) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return mi


var _contrail: GPUParticles3D

## Faint exhaust contrail trailing from the tail while the engine runs.
func _build_contrail() -> void:
	_contrail = GPUParticles3D.new()
	_contrail.position = Vector3(0.0, 0.0, 2.6)
	_contrail.amount = Quality.contrail_amount()
	_contrail.lifetime = 0.9
	_contrail.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0.0, 0.0, 1.0)
	pm.spread = 14.0
	pm.initial_velocity_min = 5.0
	pm.initial_velocity_max = 8.0
	pm.gravity = Vector3.ZERO
	pm.damping_min = 1.0
	pm.damping_max = 2.0
	pm.scale_min = 0.25
	pm.scale_max = 0.5
	var grad := Gradient.new()
	grad.set_color(0, Color(0.9, 0.9, 0.95, 0.35))
	grad.set_color(1, Color(0.9, 0.9, 0.95, 0.0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = grad
	pm.color_ramp = ramp
	_contrail.process_material = pm
	var sm := SphereMesh.new()
	sm.radius = 0.35
	sm.height = 0.7
	sm.radial_segments = 8
	sm.rings = 4
	var pmat := StandardMaterial3D.new()
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pmat.albedo_color = Color(1, 1, 1, 0.5)
	sm.material = pmat
	_contrail.draw_pass_1 = sm
	_contrail.emitting = false
	model.add_child(_contrail)


func _update_visuals(delta: float) -> void:
	if _contrail != null:
		_contrail.emitting = alive and engine_on
	if model == null:
		return
	var roll_target := -clampf(_vx / Tune.STRAFE_MAX, -1.0, 1.0) * 0.5
	_roll = lerpf(_roll, roll_target, 1.0 - exp(-6.0 * delta))
	model.rotation.z = _roll
	var pitch_target := -0.03
	if not engine_on and alive:
		pitch_target = -0.3
	_pitch = lerpf(_pitch, pitch_target, 1.0 - exp(-3.0 * delta))
	model.rotation.x = _pitch
	model.position.y = 0.12 * sin(_t * 2.3)


func _update_camera(delta: float) -> void:
	if cam == null:
		return
	var desired := global_position + CAM_OFFSET
	_cam_pos = _cam_pos.lerp(desired, 1.0 - exp(-7.0 * delta))
	var off := Vector3.ZERO
	if _trauma > 0.0:
		_trauma = maxf(0.0, _trauma - 1.7 * delta)
		var k := _trauma * _trauma
		off = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-0.4, 0.4)) * k * 1.1
	cam.global_position = _cam_pos + off
	cam.look_at(global_position + CAM_LOOKAHEAD, Vector3.UP)
	cam.rotate_z(-_roll * 0.35)
	var fov_target := 66.0 + 14.0 * speed_norm()
	cam.fov = lerpf(cam.fov, fov_target, 1.0 - exp(-3.0 * delta))