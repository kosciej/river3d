extends SceneTree

# Diagnostic: dump the 1982 river profile around a Z range.
#   Godot --headless --path . --script res://tools/probe_river.gd -- -560 -720

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var z0 := -700.0
	var z1 := -540.0
	if args.size() >= 2:
		z0 = float(args[0])
		z1 = float(args[1])
	River1982.reset()
	print("z      blk lvl pat isl brg obj        hw     ih     th(0)   th(2.5) th(4)")
	var z := z0
	while z <= z1:
		z += 8.0
		var b: Dictionary = River1982.block_at_z(z)
		var hw := RiverShape.half_width(z)
		var ih := RiverShape.island_hw(z)
		print("%7.0f %3d %2d  %2d  %s  %s  %-8s %6.1f %6.1f %7.2f %7.2f %6.2f" % [
			z, int(floor(-z / 32.0)), b.level, b.pattern,
			"Y" if b.island else "-", "B" if b.bridge else "-", String(b.obj),
			hw, ih,
			RiverShape.terrain_height(0.0, z),
			RiverShape.terrain_height(2.5, z),
			RiverShape.terrain_height(4.0, z)])
	quit(0)