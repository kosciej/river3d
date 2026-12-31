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


static func clear_all() -> void:
	for d in _live:
		if d.node != null and is_instance_valid(d.node):
			d.node.queue_free()
	_live.clear()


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