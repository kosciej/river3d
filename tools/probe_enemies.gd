extends SceneTree

# Probe: confirm the ROM object table yields all three enemy kinds and that
# JetEnemy builds + steps without error across a range of levels/directions.

const R := preload("res://scripts/river_1982.gd")

func _init() -> void:
	R.reset()
	var kinds := {}
	var plane_blocks := 0
	for i in 16 * 24:
		var b: Dictionary = R.block(i)
		var o := String(b.obj)
		kinds[o] = int(kinds.get(o, 0)) + 1
		if o == "plane":
			plane_blocks += 1
	print("object mix over 24 sections: %s" % kinds)
	print("plane blocks found: %d" % plane_blocks)

	# exercise the mover gate + facing math directly
	var e := JetEnemy.new()
	e.setup(null, RandomNumberGenerator.new(), -1000.0)
	e.spawn_dir = -1
	e.enemy_level = 3
	e._configure()
	print("JetEnemy kind=%s points=%.0f dir_init_ok=%s" % [e.kind, e.points, e.global_position.z == -1000.0])
	e._step(0.016)
	e._step(0.016)
	print("JetEnemy stepped, x=%.1f (should have moved left/negative)" % e.global_position.x)

	var h := Heli.new()
	h.setup(null, RandomNumberGenerator.new(), -1000.0)
	h.spawn_dir = 1
	h.enemy_level = 1
	h._configure()
	h._step(0.5)  # level 1 => idle, must NOT move
	print("Heli level1 idle x=%.1f (base %.1f, should be equal)" % [h.global_position.x, h._base_x])
	h.enemy_level = 3
	var x0 := h.global_position.x
	h._step(0.5)
	print("Heli level3 patrol moved: %s (dx=%.2f)" % [absf(h.global_position.x - x0) > 0.1, h.global_position.x - x0])
	quit(0)