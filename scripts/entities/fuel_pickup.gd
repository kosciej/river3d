class_name FuelPickup
extends EntityBase

signal collected(pickup)

# Floating fuel drum drifting mid-channel. Collect it for fuel and points.
# Cannot be shot (bullets ignore it by layer design).


func _configure() -> void:
	kind = "fuel"
	points = Tune.PTS_PICKUP
	radius = 2.4
	fx_scale = 0.4
	_phase = rng.randf_range(0.0, TAU)
	var hw := RiverShape.half_width(spawn_z)
	var cx := RiverShape.center_x(spawn_z)
	var x: float
	if is_finite(spawn_x):
		x = spawn_x
	else:
		x = cx + rng.randf_range(-(hw - 6.0), hw - 6.0)
	# keep the drum in open water, clear of any island mound
	var ih := RiverShape.island_hw(spawn_z)
	if ih > 0.0 and absf(x - cx) < ih + 3.5:
		x = cx + (ih + 3.5) * (1.0 if x >= cx else -1.0)
	x = clampf(x, cx - hw + 4.0, cx + hw - 4.0)
	global_position = Vector3(x, 0.6, spawn_z)


func _build_visual() -> void:
	_cyl(self, 1.15, 1.9, Vector3.ZERO, Color("d8b13a"), 0.65, 0.35)
	_cyl(self, 1.2, 0.45, Vector3(0.0, 0.4, 0.0), Color("b03a2e"), 0.4, 0.4)
	# tall marker pole with a pennant — the "grab line" that makes the
	# mid-air catch readable (and justifies the tall hitbox)
	_box(self, Vector3(0.14, 6.5, 0.14), Vector3(0.0, 4.2, 0.0), Color("8f8a80"), 0.8, 0.3)
	_box(self, Vector3(0.1, 0.9, 1.6), Vector3(0.0, 6.6, 0.8), Color("e05545"), 0.05, 0.9)


func layer_bits() -> int:
	return Tune.L_PICKUP


func make_shape() -> Shape3D:
	var b := BoxShape3D.new()
	# generous grab volume: brushing past a drum should count
	b.size = Vector3(6.0, 12.0, 6.0)
	return b


func shape_offset() -> Vector3:
	return Vector3(0.0, 5.0, 0.0)


func _build_area() -> void:
	super()
	area.collision_mask = Tune.L_PLAYER


func _step(delta: float) -> void:
	global_position.y = 0.6 + 0.18 * sin(_t * 2.4 + _phase)
	rotation.y += 0.8 * delta


func _on_area_entered(other: Area3D) -> void:
	if dead:
		return
	if other == null:
		return
	# belt and braces: group membership OR the player collision layer
	if other.is_in_group("player") or (other.collision_layer & Tune.L_PLAYER) != 0:
		collect()


func collect() -> void:
	if dead:
		return
	dead = true
	collected.emit(self)
	died.emit(self)
	queue_free.call_deferred()


var _phase := 0.0