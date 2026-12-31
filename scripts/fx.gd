class_name Fx
extends RefCounted

# ---------------------------------------------------------------------------
# Tiny hand-rolled effects toolkit: debris chunks with gravity + shrink-fade
# and light flashes. Plain MeshInstance3D bodies integrated by hand — zero
# particle-node API surface area, identical behaviour everywhere.
# Main calls Fx.tick(delta) every frame.
# ---------------------------------------------------------------------------

static var _debris_mat_cache := {}
static var _live: Array[_Debris] = []
static var _unit_box: BoxMesh
static var _wake_mesh: PlaneMesh
static var _wake_mat: StandardMaterial3D
static var _wakes: Array = []  # dicts: {node, age, life, base}


static func explosion(parent: Node, pos: Vector3, scale: float, hot := true) -> void:
	if parent == null:
		return
	var count := int(clampf(10.0 + 14.0 * scale, 10.0, 34.0))
	spawn_debris(parent, pos, count, 9.0 + 6.0 * scale, 0.55 * scale,
			Color(1.0, 0.62, 0.15) if hot else Color(0.75, 0.75, 0.78))
	spawn_debris(parent, pos, count >> 1, 6.0 + 4.0 * scale, 0.4 * scale,
			Color(0.25, 0.23, 0.22))
	flash(parent, pos, Color(1.0, 0.75, 0.35), 0.3)


static func splash(parent: Node, pos: Vector3, scale: float) -> void:
	if parent == null:
		return
	spawn_debris(parent, pos, int(10.0 + 8.0 * scale), 8.0, 0.35 * scale,
			Color(0.75, 0.9, 0.95))


static func spawn_debris(parent: Node, pos: Vector3, count: int, speed: float,
		size: float, color: Color) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	if size <= 0.05 or count <= 0:
		return
	var mat := _mat(color)
	var base_size := maxf(size, 0.12)
	for i in count:
		var m := MeshInstance3D.new()
		m.mesh = _unit_box_mesh()
		m.scale = Vector3.ONE * base_size
		m.material_override = mat
		parent.add_child(m)
		m.global_position = pos + Vector3(
				randf_range(-0.5, 0.5), randf_range(0.0, 0.6), randf_range(-0.5, 0.5)) * size
		var d := _Debris.new()
		d.node = m
		d.base_size = base_size
		d.vel = Vector3(randf_range(-1.0, 1.0), randf_range(0.35, 1.4), randf_range(-1.0, 1.0)) \
				.normalized() * speed * randf_range(0.5, 1.1)
		d.spin = Vector3(randf_range(-6.0, 6.0), randf_range(-6.0, 6.0), randf_range(-6.0, 6.0))
		d.life = randf_range(0.7, 1.25)
		_live.append(d)


## Expanding foam wake patch, laid flat on the waterline behind a mover.
static func wake(parent: Node, pos: Vector3, scale: float = 1.0) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	if _wake_mesh == null:
		_wake_mesh = PlaneMesh.new()
		_wake_mesh.size = Vector2(7.0, 9.0)
		_wake_mat = StandardMaterial3D.new()
		_wake_mat.albedo_color = Color(0.85, 0.93, 0.94, 0.35)
		_wake_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_wake_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_wake_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var m := MeshInstance3D.new()
	m.mesh = _wake_mesh
	m.material_override = _wake_mat
	parent.add_child(m)
	m.global_position = Vector3(pos.x, 0.12, pos.z)
	m.scale = Vector3.ONE * (0.6 * scale)
	_wakes.append({"node": m, "age": 0.0, "life": 1.4, "base": 0.6 * scale})


static func flash(parent: Node, pos: Vector3, color: Color, duration: float) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var l := OmniLight3D.new()
	l.light_color = color
	l.omni_range = 30.0
	l.light_energy = 6.0
	parent.add_child(l)
	l.global_position = pos
	var tw := parent.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	tw.tween_property(l, "light_energy", 0.0, duration).set_ease(Tween.EASE_OUT)
	tw.tween_callback(l.queue_free)


static func tick(delta: float) -> void:
	_tick_wakes(delta)
	for i in range(_live.size() - 1, -1, -1):
		var d := _live[i]
		if d.age >= d.life or d.node == null or not is_instance_valid(d.node) \
				or not d.node.is_inside_tree():
			if d.node != null and is_instance_valid(d.node):
				d.node.queue_free()
			_live.remove_at(i)
			continue
		d.age += delta
		d.vel.y -= 22.0 * delta
		d.node.global_position += d.vel * delta
		d.node.rotation += d.spin * delta
		var k := clampf(1.0 - d.age / d.life, 0.05, 1.0)
		d.node.scale = Vector3.ONE * (k * d.base_size)


static func _tick_wakes(delta: float) -> void:
	for i in range(_wakes.size() - 1, -1, -1):
		var w: Dictionary = _wakes[i]
		w["age"] = float(w["age"]) + delta
		var m: MeshInstance3D = w["node"]
		if float(w["age"]) >= float(w["life"]) or m == null or not is_instance_valid(m):
			if m != null and is_instance_valid(m):
				m.queue_free()
			_wakes.remove_at(i)
			continue
		var k := float(w["age"]) / float(w["life"])
		m.scale = Vector3.ONE * (float(w["base"]) * (1.0 + 1.6 * k))


static func clear_all() -> void:
	for d in _live:
		if d.node != null and is_instance_valid(d.node):
			d.node.queue_free()
	_live.clear()
	for w in _wakes:
		var m: MeshInstance3D = w["node"]
		if m != null and is_instance_valid(m):
			m.queue_free()
	_wakes.clear()


static func _unit_box_mesh() -> BoxMesh:
	if _unit_box == null:
		_unit_box = BoxMesh.new()
		_unit_box.size = Vector3.ONE
	return _unit_box


static func _mat(color: Color) -> StandardMaterial3D:
	if not _debris_mat_cache.has(color):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 1.0
		if "shading_mode" in m:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_debris_mat_cache[color] = m
	return _debris_mat_cache[color]


class _Debris:
	var node: MeshInstance3D
	var base_size := 1.0
	var vel := Vector3.ZERO
	var spin := Vector3.ZERO
	var life := 1.0
	var age := 0.0